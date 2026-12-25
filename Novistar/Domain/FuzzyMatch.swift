import Foundation

/// Сравнение «на слух»: опечатки, пропущенные буквы, разные написания одного звука и русские буквы вместо латиницы.
enum FuzzyMatch {
    /// С какой похожести (0…1) вариант считается подходящим.
    static let threshold = 0.72
    /// С какой похожести обычный ответ каталога уже хорош и додумывать ничего не нужно.
    static let good = 0.86

    private static let cyrillic: [Character: String] = [
        "а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "io", "ж": "j", "з": "z", "и": "i",
        "й": "i", "к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t",
        "у": "u", "ф": "f", "х": "h", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "sh", "ъ": "", "ы": "i", "ь": "",
        "э": "e", "ю": "iu", "я": "ia",
    ]

    /// Строчные латинские буквы и цифры, слова через пробел.
    static func latin(_ text: String) -> String {
        // «дж» — один звук; «ё» и «й» заменяются до снятия диакритики.
        let lowered = text.lowercased().replacingOccurrences(of: "дж", with: "j")
        var out = ""
        for character in lowered {
            if let mapped = cyrillic[character] {
                out += mapped
            } else {
                out += String(character).folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US"))
            }
        }
        return out.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
            .split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    /// Звучание: одинаково звучащие сочетания сводятся к одному написанию.
    static func sound(_ text: String) -> [String] {
        let words = latin(text).split(separator: " ").map(String.init)
        let meaningful = words.count > 1 && words.first == "the" ? Array(words.dropFirst()) : words
        return meaningful.map(soundWord)
    }

    private static func soundWord(_ word: String) -> String {
        var w = word
        for (from, to) in [
            ("tch", "ch"), ("sch", "sh"), ("dzh", "j"), ("zh", "j"), ("ph", "f"), ("ck", "k"), ("kh", "h"),
            ("ce", "se"), ("ci", "si"), ("cy", "si"), ("ch", "C"), ("c", "k"), ("C", "ch"), ("q", "k"), ("x", "ks"),
            ("w", "v"), ("tz", "ts"), ("ts", "s"), ("z", "s"), ("ee", "i"), ("ea", "i"), ("oo", "u"), ("ou", "u"),
            ("y", "i"),
        ] {
            w = w.replacingOccurrences(of: from, with: to)
        }
        // Двойные буквы на слух не отличаются.
        var out = ""
        for character in w where character != out.last || character.isNumber { out.append(character) }
        return out
    }

    private static let vowels: Set<Character> = ["a", "e", "i", "o", "u"]

    /// Расстояние Дамерау–Левенштейна; перепутать гласные или «j» с «i» — полошибки.
    private static func distance(_ a: [Character], _ b: [Character]) -> Double {
        if a.isEmpty { return Double(b.count) }
        if b.isEmpty { return Double(a.count) }
        var rows = Array(repeating: Array(repeating: 0.0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { rows[i][0] = Double(i) }
        for j in 0...b.count { rows[0][j] = Double(j) }
        for i in 1...a.count {
            for j in 1...b.count {
                let x = a[i - 1], y = b[j - 1]
                let close = (vowels.contains(x) && vowels.contains(y)) || (x == "j" && y == "i") || (x == "i" && y == "j")
                var best = min(rows[i - 1][j] + 1, rows[i][j - 1] + 1, rows[i - 1][j - 1] + (x == y ? 0 : close ? 0.5 : 1))
                if i > 1, j > 1, x == b[j - 2], a[i - 2] == y, x != y { best = min(best, rows[i - 2][j - 2] + 1) }
                rows[i][j] = best
            }
        }
        return rows[a.count][b.count]
    }

    private static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(a), y = Array(b)
        let length = max(x.count, y.count)
        return length == 0 ? 0 : max(0, 1 - distance(x, y) / Double(length))
    }

    /// Насколько название или имя похоже на запрос, 0…1.
    static func score(_ query: String, _ name: String) -> Double {
        let q = sound(query), n = sound(name)
        guard !q.isEmpty, !n.isEmpty else { return 0 }
        // Слитно и раздельно: «ди каприо» и «DiCaprio».
        let whole = similarity(q.joined(), n.joined())
        // По словам: можно назвать только фамилию или не дописать конец.
        var total = 0.0, length = 0
        for word in q {
            let best = n.map { candidate in
                let full = similarity(word, candidate)
                guard word.count >= 4, candidate.count > word.count else { return full }
                return max(full, similarity(word, String(candidate.prefix(word.count))) * 0.95)
            }.max() ?? 0
            total += best * Double(word.count)
            length += word.count
        }
        return max(whole, total / Double(max(1, length)) * 0.98)
    }

    /// Что ещё спросить у каталога, когда по запросу как есть ничего похожего нет.
    /// Каталог сам опечаток не прощает, поэтому пробуем отдельные слова, другие написания и начала слов.
    static func variants(of query: String, limit: Int = 14) -> [String] {
        let base = latin(query)
        let words = base.split(separator: " ").map(String.init)
        var spellings: [String] = [base]
        // Написания на слух: сначала немецкое «Шварц» целиком, потом по одной замене.
        let german = [("sh", "sch"), ("v", "w"), ("ts", "z")].reduce(base) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
        spellings.append(german)
        for (from, to) in [
            ("k", "c"), ("c", "k"), ("k", "ck"), ("f", "ph"), ("j", "g"), ("v", "w"), ("sh", "sch"), ("ts", "z"),
            ("ks", "x"), ("i", "ee"), ("i", "y"), ("u", "oo"), ("e", "a"), ("s", "ss"), ("l", "ll"), ("n", "nn"),
            ("t", "tt"), ("r", "rr"), ("m", "mm"),
        ] where base.contains(from) {
            // Только первое вхождение: заменить все разом обычно портит слово.
            if let range = base.range(of: from) { spellings.append(base.replacingCharacters(in: range, with: to)) }
        }

        var result: [String] = []
        var seen: Set<String> = [query.lowercased()]
        func add(_ text: String) {
            if result.count < limit, text.count >= 3, seen.insert(text).inserted { result.append(text) }
        }
        add(base)
        add(german)
        if words.count > 1 { words.filter { $0.count >= 3 }.forEach(add) }
        // Начало самого длинного слова: ошибка чаще в середине или конце.
        for text in [german, base] {
            if let longest = text.split(separator: " ").max(by: { $0.count < $1.count }), longest.count > 5 {
                add(String(longest.prefix(5)))
            }
        }
        spellings.forEach(add)
        return result
    }
}
