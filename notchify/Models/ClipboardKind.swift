import Foundation

/// A coarse category for a copied string, used to filter the clipboard list.
enum ClipKind: String, CaseIterable, Identifiable {
    case link = "Links"
    case color = "Colors"
    case code = "Code"
    case number = "Numbers"
    case text = "Text"

    var id: String { rawValue }

    /// Best-effort classification of a clipboard string.
    static func of(_ raw: String) -> ClipKind {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if isLink(s) { return .link }
        if isColor(s) { return .color }
        if isNumber(s) { return .number }
        if isCode(s) { return .code }
        return .text
    }

    private static func isLink(_ s: String) -> Bool {
        let lower = s.lowercased()
        guard !s.contains(" ") else { return false }
        return lower.hasPrefix("http://") || lower.hasPrefix("https://")
            || lower.hasPrefix("www.") || lower.hasPrefix("ftp://")
    }

    private static func isColor(_ s: String) -> Bool {
        if s.range(of: "^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$",
                   options: .regularExpression) != nil { return true }
        let lower = s.lowercased()
        return lower.hasPrefix("rgb(") || lower.hasPrefix("rgba(") || lower.hasPrefix("hsl(")
    }

    private static func isNumber(_ s: String) -> Bool {
        guard !s.isEmpty else { return false }
        return Double(s) != nil
    }

    private static func isCode(_ s: String) -> Bool {
        let markers = ["{", "}", ";", "=>", "()", "func ", "def ", "const ",
                       "let ", "var ", "import ", "class ", "function ", "</", "/>"]
        let hits = markers.filter { s.contains($0) }.count
        return hits >= 2 || (hits >= 1 && s.contains("\n"))
    }
}
