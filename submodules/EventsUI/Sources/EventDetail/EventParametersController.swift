import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import DivoCore
import SwiftSignalKit
import TelegramPresentationData
import PresentationDataUtils
import AccountContext
import TelegramBaseController
import DivoUIKit

/// Полноэкранный список «Параметры для заявки» — паритет с Android EventParametersScreen:
/// открывается кнопкой «Показать ещё» в карточке события и показывает все заполненные
/// пункты одним столбцом (подпись слева, значение справа) + блок NDA.
public final class EventParametersController: TelegramBaseController {
    private var controllerNode: EventParametersNode {
        return self.displayNode as! EventParametersNode
    }

    private let context: AccountContext
    private let appearance: [AppearanceAttribute]
    private let ndaRequired: Bool?

    // AppearanceAttribute — internal-тип модуля, поэтому init не может быть public.
    init(context: AccountContext, appearance: [AppearanceAttribute], ndaRequired: Bool?) {
        self.context = context
        self.appearance = appearance
        self.ndaRequired = ndaRequired

        super.init(context: context, navigationBarPresentationData: nil)
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        // DIVO свёрстан под светлую палитру — форсим .light
        overrideUserInterfaceStyle = .light
    }

    override public func loadDisplayNode() {
        self.displayNode = EventParametersNode(appearance: self.appearance, ndaRequired: self.ndaRequired)

        self.controllerNode.onBackTapped = { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }

        self.displayNodeDidLoad()
    }
}

final class EventParametersNode: ASDisplayNode {
    var onBackTapped: (() -> Void)?

    private let appearance: [AppearanceAttribute]
    private let ndaRequired: Bool?

    private let navigationBar = DivoNavigationBar()

    private let scrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        return scrollView
    }()

    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    init(appearance: [AppearanceAttribute], ndaRequired: Bool?) {
        self.appearance = appearance
        self.ndaRequired = ndaRequired

        super.init()

        self.backgroundColor = DivoColorPalette.screenBackground
    }

    override func didLoad() {
        super.didLoad()

        navigationBar.makeNavigationBar(
            title: DivoStrings.parametersForApplying.uppercased(),
            backButtonConfiguration: .circle(DivoImage.searchChevronLeft),
            onBackTapped: { [weak self] in
                self?.onBackTapped?()
            }
        )

        view.addSubview(navigationBar)
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            navigationBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            navigationBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            navigationBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: navigationBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: DivoDesignTokens.Spacing.m),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -DivoDesignTokens.Spacing.m),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -2 * DivoDesignTokens.Spacing.m),
        ])

        contentStack.addArrangedSubview(self.makeParametersCard())
        if let ndaRequired = self.ndaRequired {
            contentStack.addArrangedSubview(self.makeNdaCard(isRequired: ndaRequired))
        }
    }

    // MARK: - Cards

    private func makeCard() -> (card: UIView, stack: UIStackView) {
        let card = UIView()
        card.backgroundColor = DivoColorPalette.cardBackground
        card.layer.cornerRadius = 20
        card.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: DivoDesignTokens.Spacing.m),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -DivoDesignTokens.Spacing.m),
        ])

        return (card, stack)
    }

    private func makeParametersCard() -> UIView {
        let (card, stack) = self.makeCard()

        for (index, attribute) in self.appearance.enumerated() {
            stack.addArrangedSubview(self.makeParameterRow(
                label: attribute.title,
                value: attribute.value,
                showDivider: index < self.appearance.count - 1
            ))
        }

        return card
    }

    private func makeNdaCard(isRequired: Bool) -> UIView {
        let (card, stack) = self.makeCard()

        stack.addArrangedSubview(self.makeParameterRow(
            label: DivoStrings.ndaRequiredCreateEvent,
            value: isRequired ? DivoStrings.eventRequired : DivoStrings.eventNotRequired,
            showDivider: false
        ))

        return card
    }

    private func makeParameterRow(label: String, value: String, showDivider: Bool) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let labelLabel = UILabel()
        labelLabel.font = Font.regular(12)
        labelLabel.textColor = DivoColorPalette.primaryText.withAlphaComponent(0.6)
        labelLabel.text = label
        labelLabel.numberOfLines = 0
        labelLabel.translatesAutoresizingMaskIntoConstraints = false
        labelLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let valueLabel = UILabel()
        valueLabel.font = Font.regular(12)
        valueLabel.textColor = DivoColorPalette.primaryText
        valueLabel.text = value
        valueLabel.textAlignment = .right
        valueLabel.numberOfLines = 0
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        let line = UIView()
        line.backgroundColor = DivoColorPalette.primaryText.withAlphaComponent(0.1)
        line.isHidden = !showDivider
        line.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(labelLabel)
        container.addSubview(valueLabel)
        container.addSubview(line)

        NSLayoutConstraint.activate([
            labelLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            labelLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            labelLabel.widthAnchor.constraint(equalTo: container.widthAnchor, multiplier: 0.35),

            valueLabel.topAnchor.constraint(equalTo: labelLabel.topAnchor),
            valueLabel.leadingAnchor.constraint(equalTo: labelLabel.trailingAnchor, constant: DivoDesignTokens.Spacing.xs),
            valueLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor),

            // Высоту строки задаёт более высокий из двух лейблов (+ отступ до разделителя).
            container.bottomAnchor.constraint(greaterThanOrEqualTo: labelLabel.bottomAnchor, constant: 12),
            container.bottomAnchor.constraint(greaterThanOrEqualTo: valueLabel.bottomAnchor, constant: 12),

            line.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            line.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            line.heightAnchor.constraint(equalToConstant: 1),
        ])

        return container
    }
}