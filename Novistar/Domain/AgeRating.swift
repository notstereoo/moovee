import Foundation

/// Возрастной рейтинг цифрами («12+») вместо буквенных кодов разных стран.
enum AgeRating {
    private static let codes: [String: Int] = [
        "G": 0, "TV-G": 0, "TV-Y": 0, "U": 0,
        "PG": 6, "TV-PG": 6, "TV-Y7": 6,
        "PG-13": 12, "12A": 12,
        "TV-14": 14,
        "R": 16, "M": 16,
        "NC-17": 18, "TV-MA": 18, "X": 18,
    ]

    /// `nil` — рейтинга нет или код незнаком: тогда не показываем ничего.
    static func label(_ certification: String?) -> String? {
        guard let raw = certification?.trimmingCharacters(in: .whitespaces).uppercased(), !raw.isEmpty else { return nil }
        if let age = codes[raw] { return "\(age)+" }
        // «16», «16+», «FSK 12»: берём число.
        guard let age = Int(raw.filter(\.isNumber)), (0...21).contains(age) else { return nil }
        return "\(age)+"
    }
}
