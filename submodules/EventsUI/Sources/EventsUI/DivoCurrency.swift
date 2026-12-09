import Foundation
import DivoCore

/// Валюта ставки за работу. Код — ISO 4217, уходит на бэк в поле `currency`.
enum DivoCurrency: String, CaseIterable {
    case usd = "USD"
    case eur = "EUR"
    case jpy = "JPY"
    case gbp = "GBP"
    case mxn = "MXN"
    case brl = "BRL"

    var code: String { rawValue }

    var title: String {
        switch self {
        case .usd: return DivoStrings.currencyUSD
        case .eur: return DivoStrings.currencyEUR
        case .jpy: return DivoStrings.currencyJPY
        case .gbp: return DivoStrings.currencyGBP
        case .mxn: return DivoStrings.currencyMXN
        case .brl: return DivoStrings.currencyBRL
        }
    }

    var symbol: String {
        switch self {
        case .usd: return "$"
        case .eur: return "€"
        case .jpy: return "¥"
        case .gbp: return "£"
        case .mxn: return "MX$"
        case .brl: return "R$"
        }
    }

    /// nil-код (события, созданные до появления валюты) трактуем как USD — исторически так и показывали.
    init(code: String?) {
        self = DivoCurrency(rawValue: (code ?? "").uppercased()) ?? .usd
    }

    /// Сумма с валютой: «$ 1 000», «€ 250».
    static func amount(_ amount: String?, code: String?) -> String? {
        guard let amount, !amount.isEmpty else { return nil }
        return "\(DivoCurrency(code: code).symbol) \(amount)"
    }
}