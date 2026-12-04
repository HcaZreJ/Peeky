import Foundation

/// 终端版把 Markdown 里的 HTML 转成文字。
///
/// 整块 HTML（`blockLines`）：注释、`<script>`、`<style>` 隐藏；`<details>` 的摘要单独一行；`<img>` 变成图片行，
/// 文字取 alt（没有 alt 时取地址）；`<h1>`–`<h6>` 是标题行；`<br>` 与块级标签换行，列表项前加 •，
/// 表格每行一行、单元格之间空两格；`<pre>` 里保留换行与空格，别处空白折叠成一个空格；实体解开。
/// 其余标签去掉、留下标签之间的文字。每行记着它的第一个字在这块 HTML 的第几行（0 起算）。
///
/// 行内 HTML（`inlineTag`，Markdown 解析器把每个标签单独交出来）：`<br>` 换行，`<img>` 是图片，
/// 注释与其他标签隐藏。
package enum HTMLText {
    package enum InlineTag: Equatable, Sendable {
        case lineBreak
        case image(source: String, alt: String)
        case hidden
    }

    package struct Line: Equatable, Sendable {
        package enum Kind: Equatable, Sendable {
            case text
            case heading
            case summary
            /// 图片：`text` 是 alt（没有时是地址）
            case image(source: String)
        }

        package var kind: Kind
        package var text: String
        /// 这一行的第一个字在这块 HTML 的第几行（0 起算）
        package var lineOffset: Int

        package init(kind: Kind, text: String, lineOffset: Int) {
            self.kind = kind
            self.text = text
            self.lineOffset = lineOffset
        }
    }

    package static func inlineTag(_ raw: String) -> InlineTag {
        let characters = Array(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let (tag, _) = parseTag(characters, at: 0) else { return .hidden }
        switch tag.name {
        case "br":
            return .lineBreak
        case "img" where !tag.isClosing:
            return .image(source: tag.attributes["src"] ?? "", alt: tag.attributes["alt"] ?? "")
        default:
            return .hidden
        }
    }

    package static func blockLines(_ raw: String) -> [Line] {
        var writer = LineWriter()
        for token in tokens(raw) {
            switch token {
            case let .text(text, line):
                writer.append(text, startingAt: line)
            case let .tag(tag, line):
                writer.apply(tag, at: line)
            }
        }
        writer.flush()
        return writer.lines
    }

    // MARK: - 切成文字与标签

    private struct Tag {
        var name: String
        var isClosing: Bool
        var attributes: [String: String]
    }

    private enum Token {
        case text(String, line: Int)
        case tag(Tag, line: Int)
    }

    /// 内容不显示、要整段跳过的标签。
    private static let rawTextTags: Set<String> = ["script", "style", "template", "title", "textarea"]

    private static func tokens(_ raw: String) -> [Token] {
        let characters = Array(raw)
        var tokens: [Token] = []
        var text = ""
        var textLine = 0
        var line = 0
        var index = 0

        func flushText() {
            if !text.isEmpty { tokens.append(.text(text, line: textLine)) }
            text = ""
        }
        func advance(to end: Int) {
            line += characters[index..<end].filter(\.isNewline).count
            index = end
        }

        while index < characters.count {
            if characters[index] == "<" {
                if let end = commentEnd(characters, at: index) {
                    flushText()
                    advance(to: end)
                    continue
                }
                if let (tag, end) = parseTag(characters, at: index) {
                    flushText()
                    tokens.append(.tag(tag, line: line))
                    advance(to: end)
                    if !tag.isClosing, rawTextTags.contains(tag.name) {
                        advance(to: closingTagStart(characters, name: tag.name, from: index))
                    }
                    continue
                }
                if let end = declarationEnd(characters, at: index) {
                    flushText()
                    advance(to: end)
                    continue
                }
            }
            if text.isEmpty { textLine = line }
            text.append(characters[index])
            if characters[index].isNewline { line += 1 }
            index += 1
        }
        flushText()
        return tokens
    }

    /// `<!-- … -->` 的结束位置（`-->` 之后）；不是注释时 nil，没有结束时到末尾。
    private static func commentEnd(_ characters: [Character], at start: Int) -> Int? {
        guard hasPrefix(characters, "<!--", at: start) else { return nil }
        var index = start + 4
        while index < characters.count {
            if hasPrefix(characters, "-->", at: index) { return index + 3 }
            index += 1
        }
        return characters.count
    }

    /// `<!DOCTYPE …>`、`<?xml …?>` 之类声明的结束位置；不是声明时 nil。
    private static func declarationEnd(_ characters: [Character], at start: Int) -> Int? {
        guard start + 1 < characters.count, characters[start + 1] == "!" || characters[start + 1] == "?" else { return nil }
        guard let close = characters[start...].firstIndex(of: ">") else { return nil }
        return close + 1
    }

    /// 从 `from` 起找 `</name` 的开头；找不到时到末尾。
    private static func closingTagStart(_ characters: [Character], name: String, from start: Int) -> Int {
        let closing = Array("</" + name)
        var index = start
        while index + closing.count <= characters.count {
            if zip(closing, characters[index..<(index + closing.count)]).allSatisfy({ $0.lowercased() == $1.lowercased() }) {
                return index
            }
            index += 1
        }
        return characters.count
    }

    private static func hasPrefix(_ characters: [Character], _ prefix: String, at start: Int) -> Bool {
        let prefix = Array(prefix)
        guard start + prefix.count <= characters.count else { return false }
        return Array(characters[start..<(start + prefix.count)]) == prefix
    }

    /// 在 `start`（一个 `<`）处读一个开始或结束标签，返回标签与 `>` 之后的位置；不是标签时 nil。
    /// 属性值可以用双引号、单引号或不加引号；引号里的 `>` 不结束标签。
    private static func parseTag(_ characters: [Character], at start: Int) -> (Tag, Int)? {
        guard start < characters.count, characters[start] == "<" else { return nil }
        var index = start + 1
        let isClosing = index < characters.count && characters[index] == "/"
        if isClosing { index += 1 }
        guard index < characters.count, characters[index].isASCII, characters[index].isLetter else { return nil }
        var name = ""
        while index < characters.count, characters[index].isASCII, characters[index].isLetter || characters[index].isNumber || characters[index] == "-" {
            name.append(characters[index])
            index += 1
        }
        var attributes: [String: String] = [:]
        while index < characters.count {
            let character = characters[index]
            if character == ">" {
                return (Tag(name: name.lowercased(), isClosing: isClosing, attributes: attributes), index + 1)
            }
            if character.isWhitespace || character == "/" {
                index += 1
                continue
            }
            var attributeName = ""
            while index < characters.count, !characters[index].isWhitespace, !"=>/".contains(characters[index]) {
                attributeName.append(characters[index])
                index += 1
            }
            guard !attributeName.isEmpty else {
                index += 1
                continue
            }
            while index < characters.count, characters[index].isWhitespace { index += 1 }
            var value = ""
            if index < characters.count, characters[index] == "=" {
                index += 1
                while index < characters.count, characters[index].isWhitespace { index += 1 }
                if index < characters.count, characters[index] == "\"" || characters[index] == "'" {
                    let quote = characters[index]
                    index += 1
                    while index < characters.count, characters[index] != quote {
                        value.append(characters[index])
                        index += 1
                    }
                    index += 1
                } else {
                    while index < characters.count, !characters[index].isWhitespace, characters[index] != ">" {
                        value.append(characters[index])
                        index += 1
                    }
                }
            }
            attributes[attributeName.lowercased()] = decodeEntities(value)
        }
        return nil
    }

    // MARK: - 排成行

    /// 换行的块级标签（开始与结束都换行）。
    private static let blockTags: Set<String> = [
        "address", "article", "aside", "blockquote", "center", "dd", "details", "dialog", "div", "dl", "dt",
        "fieldset", "figcaption", "figure", "footer", "form", "header", "hr", "main", "nav", "ol", "p",
        "section", "table", "tbody", "thead", "tfoot", "ul", "picture",
    ]

    private static let headingTags: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]

    /// 不换行的空格（`&nbsp;` 与表格单元格之间的空隙）：折叠空白时不动它，出行时换成普通空格。
    private static let hardSpace: Character = "\u{00A0}"

    private struct LineWriter {
        var lines: [Line] = []
        var current = ""
        var currentLine: Int?
        var kind: Line.Kind = .text
        var isPreformatted = false
        /// `<pre>` 之后紧跟的第一个换行不算
        var skipsNextNewline = false
        var bulletPending = false
        var cellIndex = 0

        mutating func apply(_ tag: Tag, at line: Int) {
            switch tag.name {
            case "br":
                flush(keepEmpty: isPreformatted)
            case "img":
                guard !tag.isClosing else { return }
                flush()
                let source = tag.attributes["src"] ?? ""
                let alt = tag.attributes["alt"] ?? ""
                guard !source.isEmpty || !alt.isEmpty else { return }
                lines.append(Line(kind: .image(source: source), text: alt.isEmpty ? source : alt, lineOffset: line))
            case "summary":
                flush()
                kind = tag.isClosing ? .text : .summary
            case _ where HTMLText.headingTags.contains(tag.name):
                flush()
                kind = tag.isClosing ? .text : .heading
            case "pre":
                flush()
                isPreformatted = !tag.isClosing
                skipsNextNewline = !tag.isClosing
            case "li":
                flush()
                bulletPending = !tag.isClosing
            case "tr":
                flush()
                cellIndex = 0
            case "td", "th":
                guard !tag.isClosing else { return }
                if cellIndex > 0, !current.isEmpty {
                    while current.last == " " { current.removeLast() }
                    current.append(HTMLText.hardSpace)
                    current.append(HTMLText.hardSpace)
                }
                cellIndex += 1
            case _ where HTMLText.blockTags.contains(tag.name):
                flush()
            default:
                break
            }
        }

        mutating func append(_ raw: String, startingAt startLine: Int) {
            var line = startLine
            for character in HTMLText.decodeEntities(raw) {
                if isPreformatted {
                    if character.isNewline {
                        if skipsNextNewline {
                            skipsNextNewline = false
                        } else {
                            if currentLine == nil { currentLine = line }
                            flush(keepEmpty: true)
                        }
                        line += 1
                        continue
                    }
                    skipsNextNewline = false
                    if currentLine == nil { currentLine = line }
                    current.append(character)
                    continue
                }
                if character.isNewline { line += 1 }
                if character != HTMLText.hardSpace, character.isWhitespace {
                    if !current.isEmpty, current.last != " " { current.append(" ") }
                    continue
                }
                if currentLine == nil { currentLine = line }
                current.append(character)
            }
        }

        /// 出一行：首尾空格去掉，不换行空格换成普通空格；空行只在 `keepEmpty`（`<pre>` 里）时出。
        mutating func flush(keepEmpty: Bool = false) {
            defer {
                current = ""
                currentLine = nil
            }
            var text = isPreformatted ? current : current.trimmingCharacters(in: CharacterSet(charactersIn: " "))
            guard keepEmpty || !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            text = String(text.map { $0 == HTMLText.hardSpace ? " " : $0 })
            if bulletPending, !isPreformatted {
                text = "• " + text
                bulletPending = false
            }
            lines.append(Line(kind: kind, text: text, lineOffset: currentLine ?? lines.last?.lineOffset ?? 0))
        }
    }

    // MARK: - 实体

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "copy": "©", "reg": "®", "trade": "™", "hellip": "…", "mdash": "—", "ndash": "–",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "laquo": "«", "raquo": "»",
        "middot": "·", "bull": "•", "times": "×", "divide": "÷", "deg": "°", "plusmn": "±",
        "larr": "←", "rarr": "→", "uarr": "↑", "darr": "↓", "harr": "↔", "check": "✓",
        "sect": "§", "para": "¶", "euro": "€", "pound": "£", "yen": "¥", "cent": "¢",
    ]

    /// `&name;`、`&#123;`、`&#x1F600;` 解开；认不出的原样留着。
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var index = text.startIndex
        while index < text.endIndex {
            guard text[index] == "&",
                  let semicolon = text[index...].prefix(34).firstIndex(of: ";"),
                  let decoded = decodeEntity(String(text[text.index(after: index)..<semicolon]))
            else {
                result.append(text[index])
                index = text.index(after: index)
                continue
            }
            result += decoded
            index = text.index(after: semicolon)
        }
        return result
    }

    private static func decodeEntity(_ body: String) -> String? {
        if body.hasPrefix("#") {
            let digits = body.dropFirst()
            let value = digits.first == "x" || digits.first == "X" ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
            guard let value, value != 0, let scalar = Unicode.Scalar(value) else { return nil }
            return String(Character(scalar))
        }
        return namedEntities[body]
    }
}
