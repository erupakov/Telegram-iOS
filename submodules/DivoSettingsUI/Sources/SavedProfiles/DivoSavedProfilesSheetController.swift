import UIKit
import Display
import DivoCore
import DivoUIKit

/// Шторка «Сохраненные»: две вкладки — подписки (following) и сохранённые кастинги (favourite events).
/// Профили — `POST /follower/following`, кастинги — `POST /event/list` с `favourite: true`.
/// Пагинация у каждой вкладки своя, состояния загрузки/пустоты/ошибки независимы.
final class DivoSavedProfilesSheetController: UIViewController {

    var onProfileSelected: ((FollowingUser) -> Void)?
    var onEventSelected: ((Int) -> Void)?

    private enum Tab: Int {
        case profiles = 0
        case castings = 1
    }

    private enum Phase: Equatable {
        case loading
        case content
        case empty
        case failed(networkError: Bool)
    }

    private struct ProfilesState {
        var items: [FollowingUser] = []
        var offset = 0
        var canLoadMore = true
        var isLoadingPage = false
        var isLoaded = false
        var phase: Phase = .loading
    }

    private struct CastingsState {
        var items: [EventListItem] = []
        var offset = 0
        var canLoadMore = true
        var isLoadingPage = false
        var isLoaded = false
        var phase: Phase = .loading
    }

    private let profilesPageLimit = 30
    // Бэкенд ограничивает /event/list двадцатью элементами на страницу.
    private let castingsPageLimit = 20

    private var activeTab: Tab = .profiles
    private var profiles = ProfilesState()
    private var castings = CastingsState()
    private var profilesTask: Task<Void, Never>?
    private var castingsTask: Task<Void, Never>?

    private var activePhase: Phase {
        switch activeTab {
        case .profiles: return profiles.phase
        case .castings: return castings.phase
        }
    }

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.font = Font.helveticaNeue(20)
        label.textColor = DivoColorPalette.primaryText
        label.text = DivoStrings.savedProfiles.uppercased()
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let segmentedControl = DivoSegmentedControl(titles: [
        DivoStrings.savedTabProfiles,
        DivoStrings.savedTabCastings
    ])

    private let tableView: UITableView = {
        let tv = UITableView()
        tv.separatorStyle = .none
        tv.backgroundColor = .clear
        tv.showsVerticalScrollIndicator = false
        tv.translatesAutoresizingMaskIntoConstraints = false
        return tv
    }()

    private let loader: UIActivityIndicatorView = {
        let loader = UIActivityIndicatorView(style: .medium)
        loader.color = DivoColorPalette.accent
        loader.hidesWhenStopped = true
        loader.translatesAutoresizingMaskIntoConstraints = false
        return loader
    }()

    private let statusLabel: UILabel = {
        let label = UILabel()
        label.font = Font.regular(15)
        label.textColor = DivoColorPalette.secondaryText
        label.textAlignment = .center
        label.numberOfLines = 0
        label.isHidden = true
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let snackbar = DivoSnackbar()

    init() {
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
        if #available(iOS 15.0, *), let sheet = sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = DivoDesignTokens.Radius.sheet
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    deinit {
        profilesTask?.cancel()
        castingsTask?.cancel()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // DIVO свёрстан под светлую палитру — форсим .light
        overrideUserInterfaceStyle = .light
        view.backgroundColor = DivoColorPalette.screenBackground
        setupUI()

        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(DivoSavedProfileCell.self, forCellReuseIdentifier: DivoSavedProfileCell.reuseId)
        tableView.register(DivoSavedEventCell.self, forCellReuseIdentifier: DivoSavedEventCell.reuseId)

        segmentedControl.onTabSelected = { [weak self] index in
            self?.switchTab(index)
        }

        applyState()
        loadProfilesFirstPage()
    }

    private func setupUI() {
        view.addSubview(titleLabel)
        view.addSubview(segmentedControl)
        view.addSubview(tableView)
        view.addSubview(loader)
        view.addSubview(statusLabel)

        segmentedControl.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: DivoDesignTokens.Spacing.l),
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: DivoDesignTokens.Spacing.m),
            titleLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 30),

            segmentedControl.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: DivoDesignTokens.Spacing.m),
            segmentedControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: DivoDesignTokens.Spacing.m),
            segmentedControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -DivoDesignTokens.Spacing.m),
            segmentedControl.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: segmentedControl.bottomAnchor, constant: DivoDesignTokens.Spacing.m),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            loader.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loader.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),

            statusLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: DivoDesignTokens.Spacing.xl),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -DivoDesignTokens.Spacing.xl),
        ])
    }

    // MARK: - Tabs

    private func switchTab(_ index: Int) {
        guard let tab = Tab(rawValue: index), tab != activeTab else { return }
        activeTab = tab
        tableView.reloadData()

        if tab == .castings && !castings.isLoaded {
            loadCastingsFirstPage()
        } else {
            applyState()
        }
    }

    // MARK: - State

    private func applyState() {
        switch activePhase {
        case .loading:
            loader.startAnimating()
            tableView.isHidden = true
            statusLabel.isHidden = true
        case .content:
            loader.stopAnimating()
            tableView.isHidden = false
            statusLabel.isHidden = true
        case .empty:
            loader.stopAnimating()
            tableView.isHidden = true
            statusLabel.isHidden = false
            statusLabel.text = activeTab == .profiles ? DivoStrings.savedProfilesEmpty : DivoStrings.savedCastingsEmpty
        case let .failed(networkError):
            loader.stopAnimating()
            tableView.isHidden = true
            statusLabel.isHidden = false
            statusLabel.text = networkError ? DivoStrings.noInternetConnection : DivoStrings.savedProfilesLoadFailed
        }
    }

    // MARK: - Profiles loading

    private func loadProfilesFirstPage() {
        profilesTask?.cancel()
        profiles = ProfilesState()
        if activeTab == .profiles {
            tableView.reloadData()
        }
        applyState()
        fetchProfilesNextPage(isFirstPage: true)
    }

    private func fetchProfilesNextPage(isFirstPage: Bool) {
        guard !profiles.isLoadingPage, profiles.canLoadMore else { return }
        profiles.isLoadingPage = true

        profilesTask = Task { @MainActor in
            do {
                let request = FollowingListRequest(offset: profiles.offset, limit: profilesPageLimit)
                let response: FollowingResponse = try await DivoAPIClient.shared.request(
                    path: "/follower/following",
                    method: "POST",
                    body: request
                )
                guard !Task.isCancelled else {
                    profiles.isLoadingPage = false
                    return
                }
                profiles.isLoadingPage = false

                let newItems = response.data.items
                profiles.items.append(contentsOf: newItems)
                profiles.offset += newItems.count
                profiles.canLoadMore = newItems.count == profilesPageLimit
                profiles.isLoaded = true
                profiles.phase = profiles.items.isEmpty ? .empty : .content

                if activeTab == .profiles {
                    tableView.reloadData()
                    applyState()
                }
            } catch {
                if Task.isCancelled {
                    profiles.isLoadingPage = false
                    return
                }
                profiles.isLoadingPage = false
                profiles.isLoaded = true
                handleLoadError(error, isFirstPage: isFirstPage, tab: .profiles)
            }
        }
    }

    // MARK: - Castings loading

    private func loadCastingsFirstPage() {
        castingsTask?.cancel()
        castings = CastingsState()
        if activeTab == .castings {
            tableView.reloadData()
        }
        applyState()
        fetchCastingsNextPage(isFirstPage: true)
    }

    private func fetchCastingsNextPage(isFirstPage: Bool) {
        guard !castings.isLoadingPage, castings.canLoadMore else { return }
        castings.isLoadingPage = true

        castingsTask = Task { @MainActor in
            do {
                let request = EventListRequest(
                    offset: castings.offset,
                    limit: castingsPageLimit,
                    creatorId: nil,
                    favourite: true
                )
                let response: EventListResponse = try await DivoAPIClient.shared.request(
                    path: "/event/list",
                    method: "POST",
                    body: request
                )
                guard !Task.isCancelled else {
                    castings.isLoadingPage = false
                    return
                }
                castings.isLoadingPage = false

                let newItems = response.data.items
                castings.items.append(contentsOf: newItems)
                castings.offset += newItems.count
                castings.canLoadMore = newItems.count == castingsPageLimit
                castings.isLoaded = true
                castings.phase = castings.items.isEmpty ? .empty : .content

                if activeTab == .castings {
                    tableView.reloadData()
                    applyState()
                }
            } catch {
                if Task.isCancelled {
                    castings.isLoadingPage = false
                    return
                }
                castings.isLoadingPage = false
                castings.isLoaded = true
                handleLoadError(error, isFirstPage: isFirstPage, tab: .castings)
            }
        }
    }

    // MARK: - Errors

    private func handleLoadError(_ error: Error, isFirstPage: Bool, tab: Tab) {
        let userMsg = (error as? DivoAPIError)?.userFacingMessage ?? DivoStrings.savedProfilesLoadFailed
        // Ошибка первой страницы — целиком failed-состояние с persistent-снекбаром; ошибка
        // догрузки не прячет уже показанный список (CODE_REVIEW §6) — транзиентный снекбар.
        if isFirstPage {
            switch tab {
            case .profiles:
                profiles.phase = .failed(networkError: isNetworkError(error))
            case .castings:
                castings.phase = .failed(networkError: isNetworkError(error))
            }
            if activeTab == tab {
                applyState()
            }
        }
        snackbar.show(
            in: view,
            message: userMsg,
            style: .error,
            bottomInset: DivoDesignTokens.Spacing.m,
            bottomAnchor: view.safeAreaLayoutGuide.bottomAnchor,
            retryTitle: DivoStrings.retry,
            retryAction: { [weak self] in
                guard let self else { return }
                switch (tab, isFirstPage) {
                case (.profiles, true):
                    self.loadProfilesFirstPage()
                case (.profiles, false):
                    self.fetchProfilesNextPage(isFirstPage: false)
                case (.castings, true):
                    self.loadCastingsFirstPage()
                case (.castings, false):
                    self.fetchCastingsNextPage(isFirstPage: false)
                }
            },
            persistent: isFirstPage
        )
    }

    private func isNetworkError(_ error: Error) -> Bool {
        if let apiError = error as? DivoAPIError, case .noInternetConnection = apiError {
            return true
        }
        return false
    }

    // MARK: - Selection

    private func handleSelection(_ user: FollowingUser) {
        profilesTask?.cancel()
        dismiss(animated: true) { [weak self] in
            self?.onProfileSelected?(user)
        }
    }

    private func handleEventSelection(_ event: EventListItem) {
        castingsTask?.cancel()
        dismiss(animated: true) { [weak self] in
            self?.onEventSelected?(event.id)
        }
    }
}

// MARK: - UITableView

extension DivoSavedProfilesSheetController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch activeTab {
        case .profiles:
            return profiles.items.count
        case .castings:
            return castings.items.count
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch activeTab {
        case .profiles:
            let cell = tableView.dequeueReusableCell(withIdentifier: DivoSavedProfileCell.reuseId, for: indexPath) as! DivoSavedProfileCell
            cell.configure(with: profiles.items[indexPath.row])
            return cell
        case .castings:
            let cell = tableView.dequeueReusableCell(withIdentifier: DivoSavedEventCell.reuseId, for: indexPath) as! DivoSavedEventCell
            cell.configure(with: castings.items[indexPath.row])
            return cell
        }
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return 72
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        switch activeTab {
        case .profiles:
            handleSelection(profiles.items[indexPath.row])
        case .castings:
            handleEventSelection(castings.items[indexPath.row])
        }
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        switch activeTab {
        case .profiles:
            if indexPath.row >= profiles.items.count - 3 {
                fetchProfilesNextPage(isFirstPage: false)
            }
        case .castings:
            if indexPath.row >= castings.items.count - 4 {
                fetchCastingsNextPage(isFirstPage: false)
            }
        }
    }
}

// MARK: - Profile cell

private final class DivoSavedProfileCell: UITableViewCell {

    static let reuseId = "DivoSavedProfileCell"

    private static let avatarSize: CGFloat = 48

    private let avatarView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFill
        iv.clipsToBounds = true
        iv.layer.cornerRadius = DivoSavedProfileCell.avatarSize / 2
        iv.backgroundColor = DivoColorPalette.imagePlaceholderDark
        iv.translatesAutoresizingMaskIntoConstraints = false
        return iv
    }()

    private let nameLabel: UILabel = {
        let label = UILabel()
        label.font = Font.semibold(16)
        label.textColor = DivoColorPalette.primaryText
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let roleLabel: UILabel = {
        let label = UILabel()
        label.font = Font.regular(13)
        label.textColor = DivoColorPalette.secondaryText
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        selectionStyle = .none
        backgroundColor = .clear

        let textStack = UIStackView(arrangedSubviews: [nameLabel, roleLabel])
        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(avatarView)
        contentView.addSubview(textStack)

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: DivoDesignTokens.Spacing.m),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: Self.avatarSize),
            avatarView.heightAnchor.constraint(equalToConstant: Self.avatarSize),

            textStack.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: DivoDesignTokens.Spacing.s + 4),
            textStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -DivoDesignTokens.Spacing.m),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        avatarView.cancelImageLoad()
        avatarView.image = nil
        avatarView.layer.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    }

    func configure(with user: FollowingUser) {
        nameLabel.text = user.fullName ?? ""
        roleLabel.text = user.roleLabel

        let placeholder = DivoImage.emptyBackgroundAvatar
        if let url = CDNURLHelper.convertToCDNURL(user.avatarURLString) {
            avatarView.loadImage(from: url, placeholder: placeholder, cropAvatarIfNeeded: true)
        } else {
            avatarView.image = placeholder
        }
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        applyDivoListHighlight(highlighted)
    }
}

// MARK: - Saved casting cell

private final class DivoSavedEventCell: UITableViewCell {

    static let reuseId = "DivoSavedEventCell"

    private static let coverSize: CGFloat = 52

    private let coverView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFill
        iv.clipsToBounds = true
        iv.layer.cornerRadius = 8
        iv.backgroundColor = DivoColorPalette.imagePlaceholderDark
        iv.translatesAutoresizingMaskIntoConstraints = false
        return iv
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = Font.semibold(16)
        label.textColor = DivoColorPalette.primaryText
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = Font.regular(13)
        label.textColor = DivoColorPalette.secondaryText
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        selectionStyle = .none
        backgroundColor = .clear

        let textStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        textStack.axis = .vertical
        textStack.spacing = 4
        textStack.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(coverView)
        contentView.addSubview(textStack)

        NSLayoutConstraint.activate([
            coverView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: DivoDesignTokens.Spacing.m),
            coverView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            coverView.widthAnchor.constraint(equalToConstant: Self.coverSize),
            coverView.heightAnchor.constraint(equalToConstant: Self.coverSize),

            textStack.leadingAnchor.constraint(equalTo: coverView.trailingAnchor, constant: DivoDesignTokens.Spacing.s + 4),
            textStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -DivoDesignTokens.Spacing.m),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        coverView.cancelImageLoad()
        coverView.image = nil
        titleLabel.text = nil
        subtitleLabel.text = nil
    }

    func configure(with event: EventListItem) {
        titleLabel.text = event.title ?? ""

        let dateText = Self.displayDate(event.date)
        let cityText = event.address?.city?.name
        subtitleLabel.text = [dateText, cityText]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        let urlString = event.files?.first?.fullUrl
            ?? event.displayOrganizer?.avatar?.fullUrl
            ?? event.displayOrganizer?.photo?.fullUrl
        let placeholder = DivoImage.emptyBackgroundEventSmall
        if let url = CDNURLHelper.convertToCDNURL(urlString) {
            coverView.loadImage(from: url, placeholder: placeholder)
        } else {
            coverView.image = placeholder
        }
    }

    private static func displayDate(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let normalized = raw.replacingOccurrences(of: " ", with: "T")
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        var date = parser.date(from: normalized)
        if date == nil {
            parser.dateFormat = "yyyy-MM-dd'T'HH:mm"
            date = parser.date(from: normalized)
        }
        guard let date else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: DivoStrings.current.rawValue)
        formatter.setLocalizedDateFormatFromTemplate("d MMM")
        return formatter.string(from: date)
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        applyDivoListHighlight(highlighted)
    }
}