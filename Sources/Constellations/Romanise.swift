import Foundation

/// Spells other scripts in English letters, offline. Tamil and Hindi follow the way people type them,
/// not the textbook transliteration.
enum Romanise {
    static func add(_ lines: [Line]) -> [Line] {
        // Kanji read as Chinese unless the song is known to be Japanese.
        let japanese = lines.contains { $0.words.contains { has($0.text, 0x3040...0x30FF) } }
        return lines.map { line in
            var line = line
            line.words = line.words.map { word in
                var word = word
                word.latin = latin(word.text, japanese: japanese)
                return word
            }
            return line
        }
    }

    /// Nil when the word is already in Latin letters.
    static func latin(_ word: String, japanese: Bool = false) -> String? {
        guard word.unicodeScalars.contains(where: { $0.value >= 0x250 && $0.properties.isAlphabetic }) else { return nil }
        if japanese, has(word, 0x3040...0x30FF) || has(word, 0x3400...0x9FFF) { return plain(kana(word)) }
        guard let spelled = word.applyingTransform(.toLatin, reverse: false)?.precomposedStringWithCanonicalMapping else { return nil }
        if has(word, 0x0B80...0x0BFF) { return plain(tamil(spelled)) }
        if has(word, 0x0900...0x097F) { return plain(hindi(spelled, word)) }
        return plain(spelled)
    }

    private static func has(_ word: String, _ range: ClosedRange<UInt32>) -> Bool {
        word.unicodeScalars.contains { range.contains($0.value) }
    }

    private static func plain(_ text: String) -> String {
        text.applyingTransform(.stripDiacritics, reverse: false) ?? text
    }

    private static func kana(_ word: String) -> String {
        let text = word as NSString
        let tokens = CFStringTokenizerCreate(nil, text, CFRangeMake(0, text.length), kCFStringTokenizerUnitWordBoundary,
                                             Locale(identifier: "ja") as CFLocale)!
        var out = ""
        while !CFStringTokenizerAdvanceToNextToken(tokens).isEmpty {
            if let latin = CFStringTokenizerCopyCurrentTokenAttribute(tokens, kCFStringTokenizerAttributeLatinTranscription) as? String {
                out += latin
            } else {
                let range = CFStringTokenizerGetCurrentTokenRange(tokens)
                out += text.substring(with: NSRange(location: range.location, length: range.length))
            }
        }
        return out.isEmpty ? word : out
    }

    private static func tamil(_ spelled: String) -> String {
        let vowels = Set("aāiīuūeēoō")
        let pairs = ["ṉṟ": "ndr", "ṟṟ": "tr", "cc": "ch", "ñc": "nj", "tt": "th", "ṭṭ": "tt", "kk": "k", "pp": "p",
                     "ṅk": "ng", "ṇṭ": "nd", "nt": "ndh", "ṉp": "nb", "mp": "mb"]
        let singles: [Character: String] = ["c": "s", "ṟ": "r", "ḻ": "zh", "ḷ": "l", "ṇ": "n", "ṉ": "n", "ṅ": "n", "ñ": "n",
                                            "ṭ": "t", "t": "th", "ā": "aa", "ī": "ee", "ū": "oo", "ē": "e", "ō": "o"]
        let between: [Character: String] = ["k": "g", "t": "dh", "ṭ": "d"]  // these soften between two vowels
        let c = Array(spelled)
        var out = "", i = 0
        while i < c.count {
            if i + 1 < c.count, let pair = pairs[String(c[i...i + 1])] {
                out += pair
                i += 2
                continue
            }
            let soft = i > 0 && i + 1 < c.count && vowels.contains(c[i - 1]) && vowels.contains(c[i + 1])
            out += (soft ? between[c[i]] : nil) ?? singles[c[i]] ?? String(c[i])
            i += 1
        }
        return out
    }

    private static func hindi(_ spelled: String, _ word: String) -> String {
        var out = spelled.replacingOccurrences(of: "ṁ", with: "n")
        // A final consonant carries a silent "a" in writing: दिल is "dil", not "dila".
        if let last = word.unicodeScalars.last(where: { $0.properties.isAlphabetic || $0.value == 0x093C }),
           (0x0915...0x0939).contains(last.value) || last.value == 0x093C || (0x0958...0x095F).contains(last.value),
           out.count > 2, out.hasSuffix("a") {
            out.removeLast()
        }
        let final = out.hasSuffix("ā")
        out = out.replacingOccurrences(of: "ā", with: "aa")
        if final { out.removeLast() }  // "kya", not "kyaa"
        return out
    }

    static func selftest() {
        let tamil = ["தமிழ்": "thamizh", "காதல்": "kaadhal", "பச்சை": "pachai", "என்றும்": "endrum", "வெற்றி": "vetri",
                     "பத்து": "pathu", "நெஞ்சில்": "nenjil", "பாடு": "paadu", "மகன்": "magan", "அன்பே": "anbe", "எங்கே": "enge"]
        let other = ["तुम": "tum", "प्यार": "pyaar", "दिल": "dil", "मैं": "main", "Привет": "Privet"]
        for (word, want) in tamil.merging(other, uniquingKeysWith: { a, _ in a }) {
            precondition(latin(word) == want, "\(word) gave \(latin(word) ?? "nil"), wanted \(want)")
        }
        precondition(latin("hello") == nil && latin("café") == nil && latin("123,") == nil)
        precondition(latin("東京", japanese: true) == "toukyou")
    }
}
