import Foundation

/// A place in the app's source that breaks a privacy rule.
struct Violation: Equatable, CustomStringConvertible {
    let path: String
    let line: Int
    let text: String
    let purpose: String

    var description: String { "\(path), line \(line): \(text) is for \(purpose)" }
}

/// Looks for forbidden APIs in source text.
enum SourceScan {

    /// The modules that Swift code imports, such as `AppKit` or `Carbon.HIToolbox`.
    static func imports(in source: String) throws -> [String] {
        let code = try withoutComments(source)
        return try matches(of: #"^[ \t]*((@\w+|public|package|internal|fileprivate|private)[ \t]+)*import[ \t]+[\w. \t]+"#, in: code)
            .compactMap { code[$0].split(whereSeparator: \.isWhitespace).last }
            .map(String.init)
    }

    /// `path` is relative to the app's source folder and decides which exemptions apply.
    static func violations(in source: String, path: String) throws -> [Violation] {
        let code = try withoutComments(source)
        let exempt = PrivacyRules.exemptions[path] ?? []
        return try PrivacyRules.forbidden.flatMap { api in
            try matches(of: api.pattern, in: code)
                .filter { !exempt.contains(String(code[$0])) }
                .map { range in
                    Violation(
                        path: path,
                        line: 1 + code[..<range.lowerBound].filter(\.isNewline).count,
                        text: String(code[range]),
                        purpose: api.purpose
                    )
                }
        }
    }

    /// Removes comments, because a comment may well name an API to explain why the app does not use it. Line breaks
    /// stay, so that line numbers are still right. Strings stay too: an API can also be reached by its name.
    ///
    /// A comment mark could also be part of a string or a web address. If there is a quote after it on the same line,
    /// or a colon right before it, it is not taken for a comment. That may cause a false alarm but cannot hide code.
    static func withoutComments(_ source: String) throws -> String {
        var code = ""
        var position = source.startIndex
        for range in try matches(of: comment, in: source) where !source[range].hasPrefix("\"\"\"") {
            code += source[position..<range.lowerBound] + " "
            code += source[range].filter(\.isNewline)
            position = range.upperBound
        }
        return code + source[position...]
    }

    /// Also finds multi-line strings, so that lines in them that look like comments are left alone.
    private static let comment = [
        #""{3}[\s\S]*?"{3}"#,
        #"^[ \t]*//.*"#,
        #"(?<!:)//[^"\n]*$"#,
        #"/\*[^"\n]*?(\*/|\n[\s\S]*?\*/)"#
    ].joined(separator: "|")

    private static func matches(of pattern: String, in text: String) throws -> [Range<String.Index>] {
        let expression = try NSRegularExpression(pattern: pattern, options: .anchorsMatchLines)
        let everything = NSRange(text.startIndex..., in: text)
        return expression.matches(in: text, range: everything).compactMap { Range($0.range, in: text) }
    }
}
