import Foundation

/// GitHub 给标题生成锚点的规则（github-slugger）：先转小写，只留字母、数字、组合附加符、连接标点（`_`）、
/// `-` 与半角空格，再把每个半角空格换成 `-`。app 预览的标题 `id` 与终端版的标题锚点都用它，
/// 文档里手写的 `[见第二节](#第二节)` 因此两边都跳得到。
package enum GitHubSlug {
    package static func slug(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.lowercased().unicodeScalars {
            if scalar == " " {
                result.append("-")
            } else if isKept(scalar) {
                result.append(scalar)
            }
        }
        return String(result)
    }

    private static func isKept(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == "-" { return true }
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .nonspacingMark, .spacingMark, .enclosingMark,
             .decimalNumber, .letterNumber, .otherNumber,
             .connectorPunctuation:
            return true
        default:
            return false
        }
    }

    /// 链接里 `#` 后面的部分对到哪个标题锚点：先解百分号编码，再按原样、转小写、按本规则转换依次去找；
    /// 都找不到（或是空的）时 nil。文档里手写的 `#Setup`、`#Getting%20Started` 因此也跳得到。
    package static func resolve(_ fragment: String, among anchors: Set<String>) -> String? {
        let decoded = fragment.removingPercentEncoding ?? fragment
        for candidate in [decoded, decoded.lowercased(), slug(decoded)] where !candidate.isEmpty && anchors.contains(candidate) {
            return candidate
        }
        return nil
    }

    /// 同一文档里给标题逐个取锚点：重名的从第二个起加 `-1`、`-2`；加了后缀仍撞上已有锚点时
    /// 在撞上的那个后面继续加（与 github-slugger 相同，`a`、`a`、`a-1` 得到 `a`、`a-1`、`a-1-1`）。
    package struct Generator: Equatable, Sendable {
        private var occurrences: [String: Int] = [:]

        package init() {}

        package mutating func next(for text: String) -> String {
            let original = GitHubSlug.slug(text)
            var result = original
            while occurrences[result] != nil {
                occurrences[original, default: 0] += 1
                result = "\(original)-\(occurrences[original, default: 0])"
            }
            occurrences[result] = 0
            return result
        }
    }
}
