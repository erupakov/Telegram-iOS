import Foundation
import DivoCore

/// Валюта ставки за работу. Код — ISO 4217, уходит на бэк в поле `currency`.
/// Сам список валют приходит с сервера (`/dictionary/currencies`), здесь — только
/// нормализация кода и символ для отображения суммы (для неизвестных валют — код).
struct DivoCurrency {
    static let defaultCode = "USD"

    let code: String

    private static let symbols: [String: String] = [
        "USD": "$",
        "EUR": "€",
        "JPY": "¥",
        "GBP": "£",
        "MXN": "MX$",
        "BRL": "R$",
        "RUB": "₽",
        "CNY": "¥",
        "INR": "₹",
        "KRW": "₩",
        "TRY": "₺",
        "PLN": "zł",
        "CHF": "CHF",
        "CAD": "CA$",
        "AUD": "A$",
    ]

    var symbol: String {
        Self.symbols[code] ?? code
    }

    /// nil/пустой код (события, созданные до появления валюты) трактуем как USD — исторически так и показывали.
    init(code: String?) {
        let normalized = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.code = normalized.isEmpty ? Self.defaultCode : normalized
    }

    /// Сумма с валютой: «$ 1 000», «€ 250».
    static func amount(_ amount: String?, code: String?) -> String? {
        guard let amount, !amount.isEmpty else { return nil }
        return "\(DivoCurrency(code: code).symbol) \(amount)"
    }
}
