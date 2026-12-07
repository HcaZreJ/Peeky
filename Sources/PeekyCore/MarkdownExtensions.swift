import Foundation

/// Markdown 解析前的预处理，app 与终端版共用；行数不变，渲染出的每一行仍对得上源文件的行号。
///
/// - 脚注：`[^标签]: 内容` 定义从正文里抽出（原来的行变空行；缩进四格的行、紧跟的不缩进行接着算），
///   正文里有定义的 `[^标签]` 引用换成记号（`footnoteToken`），编号按第一次被引用的先后，标签不分大小写。
///   没被引用的定义丢掉，没有定义的引用原样。不抽出的话，swift-markdown 会把定义当成链接定义吃掉。
/// - `:::tip 标题` … `:::` 容器改写成 `> [!TIP] 标题` 提示框（冒号更多的外层可以套住里层）；
///   类型认不出（`MarkdownAlert.kind(forName:)` 为 nil）的不改写。
/// - 公式换成记号（`mathToken`，公式原文编码在记号里，swift-markdown 不会动里面的 `*`、`_`、`\`）：
///   行内的 `$…$`、`` $`…`$ ``、`\(…\)`，独立的 `$$…$$`、`\[…\]`。`\[…\]` 只在独占一行或跨行时算公式
///   （夹在文字里的是转义的方括号）；独立公式跨行时行首是分隔符、中间没有空行，记号放在第一行，其余行只留
///   引用块与缩进前缀。美元符号按 Pandoc 规则认：开头 `$` 后面不是空白，结尾 `$` 是开头之后第一个没转义的
///   `$`，前面不是空白、后面不紧跟数字；另外公式不以 `)` `.` `,` `:` 等开头、不以 `(` `,` `:` 等结尾、
///   里面没有反引号（挡住 `($)` 表头、`$B:$E` 引用、shell 变量）。` ```math ` 代码块不改写，由渲染器当公式画。
///
/// 围栏代码块（``` 与 ~~~）、行内代码、反斜杠转义里的写法不动；公式还跳过链接地址、HTML 标签与尖括号网址。
/// 记号漏进缩进代码块、HTML 块这类原样输出的地方时，渲染器用 `restoringTokens` 还原。
package enum MarkdownExtensions {
    package struct Footnote: Equatable, Sendable {
        /// 编号（1 起算，按第一次被引用的先后）
        package var number: Int
        /// 定义里写的标签
        package var label: String
        /// 定义的内容（去掉缩进；里面引用别的脚注的也已换成记号）
        package var markdown: String
        /// 定义从输入的第几行开始（0 起算）
        package var sourceLine: Int
        /// 被引用了几次（每处引用各有一个返回链接）
        package var referenceCount: Int

        package init(number: Int, label: String, markdown: String, sourceLine: Int, referenceCount: Int) {
            self.number = number
            self.label = label
            self.markdown = markdown
            self.sourceLine = sourceLine
            self.referenceCount = referenceCount
        }
    }

    package struct Result: Equatable, Sendable {
        /// 改写后的正文，行数与输入相同
        package var body: String
        /// 被引用到的脚注，按编号排
        package var footnotes: [Footnote]
    }

    /// 记号用私用区字符包起来：swift-markdown 把它当普通文字，不会拆开。
    static let tokenStart: Character = "\u{E000}"
    static let tokenEnd: Character = "\u{E001}"

    /// 第 `number` 个脚注的第 `occurrence` 处引用。
    package static func footnoteToken(number: Int, occurrence: Int) -> String {
        "\(tokenStart)f\(number).\(occurrence)\(tokenEnd)"
    }

    /// 公式记号：`m`（行内）或 `M`（独立成块）后面跟公式原文 UTF-8 的十六进制。
    package static func mathToken(_ tex: String, display: Bool) -> String {
        var token = String(tokenStart)
        token.append(display ? "M" : "m")
        token.reserveCapacity(tex.utf8.count * 2 + 3)
        for byte in tex.utf8 {
            token.append(hexDigits[Int(byte >> 4)])
            token.append(hexDigits[Int(byte & 0x0F)])
        }
        token.append(tokenEnd)
        return token
    }

    private static let hexDigits: [Character] = Array("0123456789abcdef")

    package enum Token: Equatable, Sendable {
        case footnote(number: Int, occurrence: Int)
        case math(tex: String, display: Bool)
    }

    /// `characters[start]` 是 `tokenStart` 时，读出这个记号与它之后的位置；不是合法记号时 nil。
    package static func token(in characters: [Character], at start: Int) -> (Token, end: Int)? {
        guard characters[start] == tokenStart,
              let close = characters[(start + 1)...].firstIndex(of: tokenEnd), close > start + 1
        else { return nil }
        let body = characters[(start + 1)..<close]
        switch body.first {
        case "f":
            let numbers = String(body.dropFirst()).split(separator: ".").compactMap { Int($0) }
            guard numbers.count == 2 else { return nil }
            return (.footnote(number: numbers[0], occurrence: numbers[1]), close + 1)
        case "m", "M":
            guard let tex = decodedHex(body.dropFirst()) else { return nil }
            return (.math(tex: tex, display: body.first == "M"), close + 1)
        default:
            return nil
        }
    }

    private static func decodedHex(_ digits: ArraySlice<Character>) -> String? {
        guard digits.count % 2 == 0 else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(digits.count / 2)
        var index = digits.startIndex
        while index < digits.endIndex {
            guard let high = digits[index].hexDigitValue, let low = digits[index + 1].hexDigitValue else { return nil }
            bytes.append(UInt8(high << 4 | low))
            index += 2
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// 记号还原成原文写法：脚注引用写回 `[^标签]`，公式写回 `$…$` / `$$…$$`。缩进代码块、HTML 块这类
    /// 原样输出的内容用它，免得私用区字符露出来。
    package static func restoringTokens(_ text: String, footnotes: [Footnote]) -> String {
        guard text.contains(tokenStart) else { return text }
        let labels = Dictionary(footnotes.map { ($0.number, $0.label) }, uniquingKeysWith: { first, _ in first })
        let characters = Array(text)
        var result = ""
        var index = 0
        while index < characters.count {
            guard let (token, end) = token(in: characters, at: index) else {
                result.append(characters[index])
                index += 1
                continue
            }
            switch token {
            case let .footnote(number, _):
                result += "[^\(labels[number] ?? String(number))]"
            case let .math(tex, display):
                result += display ? "$$\(tex)$$" : "$\(tex)$"
            }
            index = end
        }
        return result
    }

    package static func preprocess(_ markdown: String) -> Result {
        var lines = markdown.components(separatedBy: "\n")
        let isCode = fencedCodeFlags(lines)
        let definitions = extractDefinitions(&lines, isCode: isCode)
        lines = rewriteContainers(lines, isCode: isCode)
        tokenizeMath(&lines, isCode: isCode)

        var numbering = FootnoteNumbering(labels: Set(definitions.keys))
        for index in lines.indices where !isCode[index] {
            lines[index] = numbering.tokenize(lines[index])
        }
        var contents: [String: String] = [:]
        var position = 0
        while position < numbering.order.count {
            let key = numbering.order[position]
            if let definition = definitions[key] {
                var contentLines = definition.markdown.components(separatedBy: "\n")
                let contentIsCode = fencedCodeFlags(contentLines)
                tokenizeMath(&contentLines, isCode: contentIsCode)
                for index in contentLines.indices where !contentIsCode[index] {
                    contentLines[index] = numbering.tokenize(contentLines[index])
                }
                contents[key] = contentLines.joined(separator: "\n")
            }
            position += 1
        }
        let footnotes = numbering.order.enumerated().compactMap { offset, key -> Footnote? in
            guard let definition = definitions[key] else { return nil }
            return Footnote(
                number: offset + 1,
                label: definition.label,
                markdown: contents[key] ?? definition.markdown,
                sourceLine: definition.sourceLine,
                referenceCount: numbering.counts[key, default: 0]
            )
        }
        return Result(body: lines.joined(separator: "\n"), footnotes: footnotes)
    }

    // MARK: - 围栏代码块

    /// 每行是否在围栏代码块里（围栏行本身也算）。行首的空白与引用块的 `>` 跳过再看。
    static func fencedCodeFlags(_ lines: [String]) -> [Bool] {
        var flags = [Bool](repeating: false, count: lines.count)
        var open: (marker: Character, length: Int)?
        for (index, line) in lines.enumerated() {
            let stripped = line.drop { $0 == " " || $0 == "\t" || $0 == ">" }
            if let fence = open {
                flags[index] = true
                if let run = fenceRun(stripped), run.marker == fence.marker, run.length >= fence.length,
                   stripped.dropFirst(run.length).allSatisfy(\.isWhitespace) {
                    open = nil
                }
            } else if let run = fenceRun(stripped), !(run.marker == "`" && stripped.dropFirst(run.length).contains("`")) {
                flags[index] = true
                open = run
            }
        }
        return flags
    }

    private static func fenceRun(_ text: Substring) -> (marker: Character, length: Int)? {
        guard let marker = text.first, marker == "`" || marker == "~" else { return nil }
        let length = text.prefix { $0 == marker }.count
        return length >= 3 ? (marker, length) : nil
    }

    // MARK: - 脚注定义

    private struct Definition {
        var label: String
        var markdown: String
        var sourceLine: Int
    }

    /// `[^标签]: 内容`（行首最多三个空格，标签里没有空白）。
    private static let definitionPattern = try! NSRegularExpression(pattern: #"^ {0,3}\[\^([^\]\s]+)\]:(.*)$"#)

    /// 抽出脚注定义（同一标签以第一个为准），被抽走的行变空行；按小写标签索引。
    private static func extractDefinitions(_ lines: inout [String], isCode: [Bool]) -> [String: Definition] {
        var definitions: [String: Definition] = [:]
        var index = 0
        while index < lines.count {
            let line = withoutCarriageReturn(lines[index])
            guard !isCode[index],
                  let match = definitionPattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let labelRange = Range(match.range(at: 1), in: line),
                  let firstRange = Range(match.range(at: 2), in: line)
            else {
                index += 1
                continue
            }
            let first = line[firstRange].trimmingCharacters(in: .whitespaces)
            var content = [first]
            var end = index + 1
            var inParagraph = !first.isEmpty
            while end < lines.count {
                let next = withoutCarriageReturn(lines[end])
                if isBlank(next) {
                    var lookahead = end + 1
                    while lookahead < lines.count, isBlank(lines[lookahead]) { lookahead += 1 }
                    guard lookahead < lines.count, isIndented(lines[lookahead]) else { break }
                    content.append(contentsOf: Array(repeating: "", count: lookahead - end))
                    end = lookahead
                    inParagraph = false
                } else if isIndented(next) {
                    content.append(dedented(next))
                    end += 1
                    inParagraph = true
                } else if inParagraph, !startsBlock(next) {
                    content.append(next.trimmingCharacters(in: .whitespaces))
                    end += 1
                } else {
                    break
                }
            }
            while content.first?.isEmpty == true { content.removeFirst() }
            while content.last?.isEmpty == true { content.removeLast() }
            let label = String(line[labelRange])
            if definitions[label.lowercased()] == nil {
                definitions[label.lowercased()] = Definition(label: label, markdown: content.joined(separator: "\n"), sourceLine: index)
            }
            for consumed in index..<end { lines[consumed] = "" }
            index = end
        }
        return definitions
    }

    static func withoutCarriageReturn(_ line: String) -> String {
        line.hasSuffix("\r") ? String(line.dropLast()) : line
    }

    private static func isBlank(_ line: String) -> Bool {
        line.allSatisfy(\.isWhitespace)
    }

    private static func isIndented(_ line: String) -> Bool {
        line.hasPrefix("    ") || line.hasPrefix("\t")
    }

    private static func dedented(_ line: String) -> String {
        if line.hasPrefix("\t") { return String(line.dropFirst()) }
        return String(line.dropFirst(min(4, line.prefix { $0 == " " }.count)))
    }

    /// 不缩进的行是不是开始了别的块（标题、引用、围栏、列表、分隔线、表格、HTML、容器、另一条脚注定义），
    /// 是的话不算定义的接续行。
    private static let blockStartPattern = try! NSRegularExpression(
        pattern: #"^\s*(#|>|```|~~~|[-*+]\s|\d+[.)]\s|([-*_])\s*\2\s*\2|\||<|:::|\[\^[^\]\s]+\]:)"#
    )

    private static func startsBlock(_ line: String) -> Bool {
        blockStartPattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil
    }

    // MARK: - 脚注引用

    private struct FootnoteNumbering {
        let labels: Set<String>
        /// 按第一次被引用的先后排的小写标签
        var order: [String] = []
        var counts: [String: Int] = [:]

        /// 一行里有定义的 `[^标签]` 换成记号；行内代码与反斜杠转义跳过。
        mutating func tokenize(_ line: String) -> String {
            guard line.contains("[^") else { return line }
            let characters = Array(line)
            var result = ""
            var index = 0
            while index < characters.count {
                let character = characters[index]
                if character == "\\", index + 1 < characters.count {
                    result.append(character)
                    result.append(characters[index + 1])
                    index += 2
                    continue
                }
                if character == "`" {
                    let end = MarkdownExtensions.codeSpanEnd(characters, at: index)
                    result += String(characters[index..<end])
                    index = end
                    continue
                }
                if character == "[", index + 1 < characters.count, characters[index + 1] == "^",
                   let close = characters[(index + 2)...].firstIndex(where: { $0 == "]" || $0 == "[" || $0.isWhitespace }),
                   characters[close] == "]", close > index + 2 {
                    let key = String(characters[(index + 2)..<close]).lowercased()
                    if labels.contains(key) {
                        result += reference(key)
                        index = close + 1
                        continue
                    }
                }
                result.append(character)
                index += 1
            }
            return result
        }

        private mutating func reference(_ key: String) -> String {
            if !order.contains(key) { order.append(key) }
            let occurrence = counts[key, default: 0] + 1
            counts[key] = occurrence
            let number = (order.firstIndex(of: key) ?? 0) + 1
            return MarkdownExtensions.footnoteToken(number: number, occurrence: occurrence)
        }
    }

    /// 从 `start`（一串反引号的开头）起的行内代码在哪里结束：找到同样长度的反引号串时在它之后，
    /// 找不到时只跳过开头这串反引号。
    static func codeSpanEnd(_ characters: [Character], at start: Int) -> Int {
        let length = characters[start...].prefix { $0 == "`" }.count
        var index = start + length
        while index < characters.count {
            guard characters[index] == "`" else {
                index += 1
                continue
            }
            let run = characters[index...].prefix { $0 == "`" }.count
            if run == length { return index + run }
            index += run
        }
        return start + length
    }

    // MARK: - ::: 容器

    private static let containerOpening = try! NSRegularExpression(pattern: #"^\s{0,3}(:{3,})\s*([A-Za-z][\w-]*)(.*)$"#)
    private static let containerClosing = try! NSRegularExpression(pattern: #"^\s{0,3}(:{3,})\s*$"#)

    /// `:::类型 标题` 改写成 `> [!类型] 标题`，容器里每行加 `> `（嵌套几层加几个），结束的 `:::` 改成
    /// 外层的前缀（最外层时是空行）。结束行的冒号不少于开头时才结束最里层的容器。
    private static func rewriteContainers(_ lines: [String], isCode: [Bool]) -> [String] {
        var fenceLengths: [Int] = []
        return lines.enumerated().map { index, rawLine in
            let prefix = String(repeating: "> ", count: fenceLengths.count)
            guard !isCode[index] else { return prefix + rawLine }
            let line = withoutCarriageReturn(rawLine)
            let range = NSRange(line.startIndex..., in: line)
            if let match = containerOpening.firstMatch(in: line, range: range),
               let fence = Range(match.range(at: 1), in: line),
               let name = Range(match.range(at: 2), in: line),
               let rest = Range(match.range(at: 3), in: line),
               MarkdownAlert.kind(forName: String(line[name])) != nil {
                fenceLengths.append(line[fence].count)
                let title = line[rest].trimmingCharacters(in: .whitespaces)
                return prefix + "> [!\(line[name].uppercased())]" + (title.isEmpty ? "" : " " + title)
            }
            if let match = containerClosing.firstMatch(in: line, range: range),
               let fence = Range(match.range(at: 1), in: line),
               let innermost = fenceLengths.last, line[fence].count >= innermost {
                fenceLengths.removeLast()
                return String(repeating: "> ", count: fenceLengths.count)
            }
            return prefix + rawLine
        }
    }
}
