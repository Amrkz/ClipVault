import Foundation

/// Arabic-aware (and general Latin/diacritic) normalization used by search.
///
/// Goals:
/// - A query typed without tashkeet matches text that has tashkeet.
/// - Alef forms (أ إ آ ٱ), taa marbuta (ة / ه), and alef maqsura (ى / ي)
///   compare equal after folding. Persian/Urdu ی and ک fold to ي / ك.
/// - Arabic-Indic and Eastern Arabic-Indic digits fold to ASCII 0–9.
/// - Tatweel (kashida) is ignored. Latin diacritics are folded too
///   (café matches cafe).
///
/// The original text is never modified on disk; this is search-only.
enum SearchNormalizer {

    /// Combining marks typically used as Arabic tashkeet, plus tatweel.
    private static let arabicMarks: CharacterSet = {
        var set = CharacterSet()
        set.insert(charactersIn: "\u{0640}") // tatweel
        set.insert(charactersIn: UnicodeScalar(0x0610)!...UnicodeScalar(0x061A)!)
        set.insert(charactersIn: UnicodeScalar(0x064B)!...UnicodeScalar(0x065F)!)
        set.insert(charactersIn: "\u{0670}")
        set.insert(charactersIn: UnicodeScalar(0x06D6)!...UnicodeScalar(0x06ED)!)
        set.insert(charactersIn: UnicodeScalar(0x08D3)!...UnicodeScalar(0x08E1)!)
        set.insert(charactersIn: UnicodeScalar(0x08E3)!...UnicodeScalar(0x08FF)!)
        set.insert(charactersIn: UnicodeScalar(0x0300)!...UnicodeScalar(0x036F)!) // Latin combining
        return set
    }()

    private static let alefForms = CharacterSet(charactersIn: "أإآٱٲٳٵ")
    private static let arabicIndic = Array("٠١٢٣٤٥٦٧٨٩")
    private static let easternIndic = Array("۰۱۲۳۴۵۶۷۸۹")

    /// Fold a string for comparison. Empty input stays empty.
    static func normalize(_ raw: String) -> String {
        let decomposed = raw.decomposedStringWithCanonicalMapping
        var scalars: [UnicodeScalar] = []
        scalars.reserveCapacity(decomposed.unicodeScalars.count)
        for scalar in decomposed.unicodeScalars {
            if arabicMarks.contains(scalar) { continue }
            let mapped = mapScalar(scalar)
            if mapped != " " && mapped != "\t" && mapped != "\n" && mapped != "\r" {
                scalars.append(contentsOf: mapped.lowercased().unicodeScalars)
            } else if let last = scalars.last, last != " " {
                scalars.append(" ")
            }
        }
        var out = String(String.UnicodeScalarView(scalars))
        out = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return out
    }

    private static func mapScalar(_ scalar: UnicodeScalar) -> String {
        if alefForms.contains(scalar) { return "ا" }
        switch scalar {
        case "ة": return "ه"
        case "ى": return "ي"
        case "ی", "ۍ", "ێ": return "ي"
        case "ک", "ڪ": return "ك"
        default:
            break
        }
        if let i = arabicIndic.firstIndex(of: Character(scalar)) {
            return String(i)
        }
        if let i = easternIndic.firstIndex(of: Character(scalar)) {
            return String(i)
        }
        return String(Character(scalar))
    }

    /// True when the first strong directional character is RTL (Arabic, Hebrew, etc.).
    static func hasStrongRTL(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            if let bidi = bidiClass(scalar) {
                return bidi == .rtl
            }
        }
        return false
    }

    private enum Strong { case ltr, rtl }

    /// Minimal strong-direction check using well-known ranges (no ICU tables).
    private static func bidiClass(_ scalar: UnicodeScalar) -> Strong? {
        let v = scalar.value
        // Arabic, Arabic Supplement, Arabic Extended-A/B, Presentation Forms, Hebrew
        switch v {
        case 0x0590...0x05FF, // Hebrew
             0x0600...0x06FF, // Arabic
             0x0700...0x074F, // Syriac
             0x0750...0x077F, // Arabic Supplement
             0x08A0...0x08FF, // Arabic Extended-A
             0xFB1D...0xFDFF, // Hebrew/Arabic presentation
             0xFE70...0xFEFF, // Arabic presentation forms-B
             0x0870...0x089F: // Arabic Extended-B
            return .rtl
        default:
            break
        }
        if CharacterSet.letters.contains(scalar) { return .ltr }
        return nil
    }
}
