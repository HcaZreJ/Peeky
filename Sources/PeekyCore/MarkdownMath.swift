import Foundation

// MARK: - 公式识别（预处理的一步，规则写在 `MarkdownExtensions` 的说明里）

extension MarkdownExtensions {
    /// 把各行里的公式换成记号；跨行的独立公式记号放在第一行，其余行只留前缀。
    static func tokenizeMath(_ lines: inout [String], isCode: [Bool]) {
        var index = 0
        while index < lines.count {
            guard !isCode[index] else {
                index += 1
                continue
            }
            if let line = wholeLineDisplay(lines[index]) {
                lines[index] = line
                index += 1
                continue
            }
            if let block = displayBlock(lines, from: index, isCode: isCode) {
                lines[index] = block.prefix + mathToken(block.tex, display: true)
                for consumed in (index + 1)...block.end {
                    lines[consumed] = linePrefix(withoutCarriageReturn(lines[consumed]), allowingListMarker: false).prefix
                }
                index = block.end + 1
                continue
            }
            lines[index] = MathScanner.tokenize(lines[index])
            index += 1
        }
    }

    // MARK: 独占一行的独立公式

    /// 去掉前缀后整行就是 `$$…$$` 或 `\[…\]` 时，换成前缀加记号；分隔符里面可以有空白。
    /// `\[…\]` 里还得像公式（`looksLikeTeX`），`\[SEP\]` 这种是转义的方括号。
    private static func wholeLineDisplay(_ line: String) -> String? {
        let (prefix, content) = linePrefix(withoutCarriageReturn(line), allowingListMarker: true)
        let trimmed = content.trimmingCharacters(in: .whitespaces)
        for (open, close) in [("$$", "$$"), ("\\[", "\\]")] where trimmed.hasPrefix(open) && trimmed.hasSuffix(close) {
            guard trimmed.count >= open.count + close.count else { continue }
            let inner = trimmed.dropFirst(open.count).dropLast(close.count)
            let tex = inner.trimmingCharacters(in: .whitespaces)
            guard !tex.isEmpty, !inner.contains(close), open == "$$" || looksLikeTeX(tex) else { continue }
            return prefix + mathToken(tex, display: true)
        }
        return nil
    }

    /// 有 LaTeX 命令（`\` 后跟字母）或 `^ _ = + < > { } |` 之一。
    private static func looksLikeTeX(_ tex: String) -> Bool {
        let characters = Array(tex)
        for (index, character) in characters.enumerated() {
            if "^_=+<>{}|".contains(character) { return true }
            if character == "\\", index + 1 < characters.count, characters[index + 1].isLetter { return true }
        }
        return false
    }

    // MARK: 跨行的独立公式

    private struct DisplayBlock {
        var end: Int
        var tex: String
        var prefix: String
    }

    /// 从 `start` 行开始的跨行独立公式：这一行去掉前缀后以 `$$` 或 `\[` 开头、这一行里没有结尾分隔符，
    /// 往下找以结尾分隔符收尾的行；中间遇到空行、代码块或结尾分隔符后面还有字时不算。
    private static func displayBlock(_ lines: [String], from start: Int, isCode: [Bool]) -> DisplayBlock? {
        let (prefix, content) = linePrefix(withoutCarriageReturn(lines[start]), allowingListMarker: true)
        let delimiters: (open: String, close: String)
        if content.hasPrefix("$$") {
            delimiters = ("$$", "$$")
        } else if content.hasPrefix("\\[") {
            delimiters = ("\\[", "\\]")
        } else {
            return nil
        }
        let rest = content.dropFirst(delimiters.open.count)
        guard !rest.contains(delimiters.close) else { return nil }
        var texLines = [String(rest)]
        var end = start + 1
        while end < lines.count, !isCode[end] {
            let body = linePrefix(withoutCarriageReturn(lines[end]), allowingListMarker: false).content
            guard !body.allSatisfy(\.isWhitespace) else { return nil }
            if let close = body.range(of: delimiters.close) {
                guard body[close.upperBound...].allSatisfy(\.isWhitespace) else { return nil }
                texLines.append(String(body[..<close.lowerBound]))
                let tex = texLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !tex.isEmpty else { return nil }
                return DisplayBlock(end: end, tex: tex, prefix: prefix)
            }
            texLines.append(body)
            end += 1
        }
        return nil
    }

    private static let listMarkerPattern = try! NSRegularExpression(pattern: #"^([-*+]|\d{1,9}[.)])[ \t]+"#)

    /// 行首的缩进与引用块 `>`（第一行还可以带一个列表标记），和剩下的内容。
    private static func linePrefix(_ line: String, allowingListMarker: Bool) -> (prefix: String, content: String) {
        var prefix = String(line.prefix { $0 == " " || $0 == "\t" || $0 == ">" })
        var content = String(line.dropFirst(prefix.count))
        if allowingListMarker,
           let match = listMarkerPattern.firstMatch(in: content, range: NSRange(content.startIndex..., in: content)),
           let range = Range(match.range, in: content) {
            prefix += content[range]
            content = String(content[range.upperBound...])
        }
        return (prefix, content)
    }

    // MARK: 一行里的公式

    private struct MathScanner {
        let characters: [Character]
        var result = ""
        var index = 0

        /// 一行里的行内公式与夹在文字里的 `$$…$$` 换成记号。文字里的 `\[` 是转义的方括号，不当公式。
        static func tokenize(_ line: String) -> String {
            guard line.contains("$") || line.contains("\\(") else { return line }
            var scanner = MathScanner(characters: Array(line))
            scanner.run()
            return scanner.result
        }

        private mutating func run() {
            while index < characters.count {
                let character = characters[index]
                switch character {
                case "\\":
                    if let (token, end) = bracketMath(at: index) {
                        emit(token, end)
                    } else {
                        copy(to: min(index + 2, characters.count))
                    }
                case "`":
                    copy(to: MarkdownExtensions.codeSpanEnd(characters, at: index))
                case "$":
                    if let (token, end) = dollarMath(at: index) {
                        emit(token, end)
                    } else {
                        copy(to: index + (next(index) == "$" ? 2 : 1))
                    }
                case "<":
                    copy(to: angleSpanEnd(at: index) ?? index + 1)
                case "]" where next(index) == "(":
                    copy(to: destinationEnd(at: index + 1) ?? index + 1)
                default:
                    result.append(character)
                    index += 1
                }
            }
        }

        private func next(_ position: Int) -> Character? {
            position + 1 < characters.count ? characters[position + 1] : nil
        }

        private mutating func copy(to end: Int) {
            result += String(characters[index..<end])
            index = end
        }

        private mutating func emit(_ token: String, _ end: Int) {
            result += token
            index = end
        }

        private func text(_ start: Int, _ end: Int) -> String {
            String(characters[start..<end])
        }

        /// `\(…\)`（同一行里结束，内容要过 `isPlausibleTeX`，挡住正则里转义的括号）。行首的 `\(1\)`、`\(a\)`（一到三个字母数字）是转义括号
        /// 写的编号，不当公式。
        private func bracketMath(at start: Int) -> (String, Int)? {
            guard next(start) == "(" else { return nil }
            let atLineStart = characters[..<start].allSatisfy { $0 == " " || $0 == "\t" || $0 == ">" }
            var position = start + 2
            while position + 1 < characters.count {
                if characters[position] == "\\" {
                    if characters[position + 1] == ")" {
                        let tex = text(start + 2, position).trimmingCharacters(in: .whitespaces)
                        guard Self.isPlausibleTeX(Array(tex)) else { return nil }
                        let isEnumerator = tex.count <= 3 && tex.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
                        guard !(atLineStart && isEnumerator) else { return nil }
                        return (MarkdownExtensions.mathToken(tex, display: false), position + 2)
                    }
                    position += 2
                } else {
                    position += 1
                }
            }
            return nil
        }

        /// `` $`…`$ ``、`$$…$$`、`$…$`。
        private func dollarMath(at start: Int) -> (String, Int)? {
            switch next(start) {
            case "`":
                let codeStart = start + 1
                let run = characters[codeStart...].prefix { $0 == "`" }.count
                let end = MarkdownExtensions.codeSpanEnd(characters, at: codeStart)
                guard end > codeStart + run, end < characters.count, characters[end] == "$" else { return nil }
                let tex = text(codeStart + run, end - run).trimmingCharacters(in: .whitespaces)
                guard !tex.isEmpty else { return nil }
                return (MarkdownExtensions.mathToken(tex, display: false), end + 1)
            case "$":
                guard let close = closingDoubleDollar(from: start + 2), close > start + 2 else { return nil }
                let tex = Array(characters[(start + 2)..<close])
                guard !tex.contains("$"), Self.isPlausibleTeX(tex) else { return nil }
                return (MarkdownExtensions.mathToken(String(tex), display: true), close + 2)
            case .some:
                guard let close = closingDollar(from: start + 1), close > start + 1,
                      !(next(close)?.isNumber ?? false)
                else { return nil }
                let tex = Array(characters[(start + 1)..<close])
                guard Self.isPlausibleTeX(tex) else { return nil }
                return (MarkdownExtensions.mathToken(String(tex), display: false), close + 1)
            case nil:
                return nil
            }
        }

        private func closingDoubleDollar(from start: Int) -> Int? {
            var position = start
            while position + 1 < characters.count {
                if characters[position] == "\\" {
                    position += 2
                } else if characters[position] == "$", characters[position + 1] == "$" {
                    return position
                } else {
                    position += 1
                }
            }
            return nil
        }

        /// 开头之后第一个没转义的 `$`（公式里不会有没转义的 `$`，它不合格时开头的 `$` 就不算公式）。
        private func closingDollar(from start: Int) -> Int? {
            var position = start
            while position < characters.count {
                if characters[position] == "\\" {
                    position += 2
                    continue
                }
                if characters[position] == "$" { return position }
                position += 1
            }
            return nil
        }

        /// 美元符号之间的内容像不像公式。Pandoc 规则（开头不是空白、结尾不是空白）之外多加几条，挡住常见的误认：
        /// 不以 `)` `.` `,` `:` 等开头（`($)` 表头）；不以 `(` `,` `:` `/` 或中文标点结尾（`$B:$E` 引用、
        /// `$ink/$faint`、`$A、$B`）；`+` `-` `*` 结尾只在上下标里（`x^-`、`\theta^*`）或只有这一个字时可以
        /// （`$(uname)-$(arch)`）；`'` 结尾前面不能是空白（`'$A' 或 '$B'`）；里面没有反引号与双引号。
        private static func isPlausibleTeX(_ tex: [Character]) -> Bool {
            guard let first = tex.first, let last = tex.last,
                  !first.isWhitespace, !cannotStartMath.contains(first),
                  !last.isWhitespace, !cannotEndMath.contains(last), !isFullWidthPunctuation(last),
                  !tex.contains(where: { $0 == "`" || $0 == "\"" || $0 == "“" || $0 == "”" })
            else { return false }
            let beforeLast = tex.count > 1 ? tex[tex.count - 2] : nil
            switch last {
            case "+", "-", "*":
                return beforeLast == nil || beforeLast == "^" || beforeLast == "_"
            case "'":
                return !(beforeLast?.isWhitespace ?? false)
            default:
                return true
            }
        }

        private static let cannotStartMath: Set<Character> = [")", "]", "}", ".", ",", ";", ":", "!", "?"]
        private static let cannotEndMath: Set<Character> = ["(", "[", "{", ",", ":", ";", "/"]

        private static func isFullWidthPunctuation(_ character: Character) -> Bool {
            guard let scalar = character.unicodeScalars.first else { return false }
            switch scalar.value {
            case 0x3000...0x303F, 0xFF00...0xFF60, 0x2018...0x201F: return true
            default: return false
            }
        }

        /// `<…>` 是 HTML 标签、注释或尖括号网址时它的结束位置。
        private func angleSpanEnd(at start: Int) -> Int? {
            guard let close = characters[(start + 1)...].firstIndex(of: ">") else { return nil }
            let inner = text(start + 1, close)
            let range = NSRange(inner.startIndex..., in: inner)
            return Self.angleSpanPattern.firstMatch(in: inner, range: range) != nil ? close + 1 : nil
        }

        private static let angleSpanPattern = try! NSRegularExpression(
            pattern: #"^(/?[A-Za-z][A-Za-z0-9-]*(\s[^<>]*)?/?|[A-Za-z][A-Za-z0-9+.-]{1,31}:[^\s<>]*|[^\s<>@]+@[^\s<>]+|!--.*--)$"#
        )

        /// `](…)` 里链接地址的结束位置（括号成对）。
        private func destinationEnd(at open: Int) -> Int? {
            var depth = 0
            var position = open
            while position < characters.count {
                switch characters[position] {
                case "\\":
                    position += 1
                case "(":
                    depth += 1
                case ")":
                    depth -= 1
                    if depth == 0 { return position + 1 }
                default:
                    break
                }
                position += 1
            }
            return nil
        }
    }
}
