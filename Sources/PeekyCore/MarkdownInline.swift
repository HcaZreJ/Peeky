import Foundation

/// 文字节点切段，app 与终端版共用（swift-markdown 把相邻文字合成一个节点交出来，这里再切）：
///
/// - 预处理留下的记号 → 脚注引用（`MarkdownExtensions.footnoteToken`）、公式（`mathToken`）；
/// - `[[名字]]`、`[[名字|显示文字]]`、`[[名字#标题]]` → 链到同目录 `名字.md` 的链接（名字自带扩展名时不加
///   `.md`，`[[#标题]]` 链到本文），`![[图片.png]]` → 图片（嵌入的不是图片时当链接）；
/// - 裸网址（`http://`、`https://`、`www.`）与邮箱 → 链接。网址前面须是开头、空白或非 ASCII 字母数字，
///   域名至少一个点；末尾的标点、不成对的右括号不算；遇到空白、`<`、中文标点结束；
/// - GitHub 认的 emoji 短码（`:rocket:`）→ emoji（并进相邻文字）。
///
/// 已经在链接里的文字（`linksAllowed == false`）不再认链接，脚注与 emoji 照认。
package enum MarkdownInline {
    package enum Segment: Equatable, Sendable {
        case text(String)
        case footnoteReference(number: Int, occurrence: Int)
        /// 链接：`destination` 是可以直接写进链接的地址（路径与 `#` 后面的部分已按百分号编码）
        case link(destination: String, text: String)
        case image(source: String, alt: String)
        /// 公式：`tex` 是公式原文，`display` 时独立成块
        case math(tex: String, display: Bool)
    }

    package static func segments(_ text: String, linksAllowed: Bool = true) -> [Segment] {
        let characters = Array(text)
        var builder = SegmentBuilder()
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == MarkdownExtensions.tokenStart, let (segment, end) = token(characters, at: index) {
                builder.append(segment)
                index = end
                continue
            }
            if linksAllowed, let (segment, end) = link(characters, at: index) {
                builder.append(segment)
                index = end
                continue
            }
            if character == ":", let (emoji, end) = shortcode(characters, at: index) {
                builder.appendText(emoji)
                index = end
                continue
            }
            builder.appendText(String(character))
            index += 1
        }
        return builder.segments
    }

    /// 切段后显示出来的纯文字：脚注引用是编号，链接是显示文字，图片是 alt，emoji 短码是 emoji，
    /// 公式转成 Unicode 文字（`LaTeXText`）；`mathAsSource` 时公式用原文。
    /// 大纲标题按它算；标题锚点也按它算、公式用原文（GitHub 按排版前的公式原文算锚点）。
    package static func displayText(_ text: String, mathAsSource: Bool = false) -> String {
        segments(text).map { segment in
            switch segment {
            case let .text(text): text
            case let .footnoteReference(number, _): String(number)
            case let .link(_, text): text
            case let .image(_, alt): alt
            case let .math(tex, _): mathAsSource ? tex : LaTeXText.unicode(tex)
            }
        }.joined()
    }

    private struct SegmentBuilder {
        var segments: [Segment] = []

        mutating func appendText(_ text: String) {
            if case let .text(previous) = segments.last {
                segments[segments.count - 1] = .text(previous + text)
            } else {
                segments.append(.text(text))
            }
        }

        mutating func append(_ segment: Segment) {
            if case let .text(text) = segment {
                appendText(text)
            } else {
                segments.append(segment)
            }
        }
    }

    // MARK: - 记号

    private static func token(_ characters: [Character], at start: Int) -> (Segment, Int)? {
        guard let (token, end) = MarkdownExtensions.token(in: characters, at: start) else { return nil }
        switch token {
        case let .footnote(number, occurrence):
            return (.footnoteReference(number: number, occurrence: occurrence), end)
        case let .math(tex, display):
            return (.math(tex: tex, display: display), end)
        }
    }

    // MARK: - 链接

    private static func link(_ characters: [Character], at index: Int) -> (Segment, Int)? {
        let character = characters[index]
        if character == "!", index + 2 < characters.count, characters[index + 1] == "[", characters[index + 2] == "[" {
            return wikiLink(characters, at: index + 1, isEmbed: true)
        }
        if character == "[", index + 1 < characters.count, characters[index + 1] == "[" {
            return wikiLink(characters, at: index, isEmbed: false)
        }
        let previous = index > 0 ? characters[index - 1] : nil
        guard previous.map(isAutolinkBoundary) ?? true else { return nil }
        if character == "h" || character == "H" || character == "w" || character == "W",
           let result = urlAutolink(characters, at: index) {
            return result
        }
        if isEmailLocal(character), let result = emailAutolink(characters, at: index) {
            return result
        }
        return nil
    }

    private static func wikiLink(_ characters: [Character], at start: Int, isEmbed: Bool) -> (Segment, Int)? {
        var close = start + 2
        while close + 1 < characters.count, !(characters[close] == "]" && characters[close + 1] == "]") {
            if characters[close] == "[" || characters[close] == "]" || characters[close].isNewline { return nil }
            close += 1
        }
        guard close + 1 < characters.count else { return nil }
        let inner = String(characters[(start + 2)..<close])
        guard !inner.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let end = close + 2

        let parts = inner.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        let name = parts[0].trimmingCharacters(in: .whitespaces)
        let alias = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        let nameParts = name.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        let path = String(nameParts[0])
        let heading = nameParts.count > 1 ? String(nameParts[1]) : nil

        guard !path.isEmpty else {
            guard let heading, !heading.isEmpty else { return nil }
            return (.link(destination: "#" + encodedFragment(heading), text: alias.isEmpty ? heading : alias), end)
        }
        let file = hasExtension(path) ? path : path + ".md"
        if isEmbed, isImage(file) {
            return (.image(source: encodedPath(file), alt: path), end)
        }
        let destination = encodedPath(file) + (heading.map { "#" + encodedFragment($0) } ?? "")
        return (.link(destination: destination, text: alias.isEmpty ? name : alias), end)
    }

    private static func hasExtension(_ path: String) -> Bool {
        let ext = (path as NSString).pathExtension
        return (1...8).contains(ext.count) && ext.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
            && !ext.allSatisfy(\.isNumber)
    }

    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "svg", "avif", "bmp", "tif", "tiff", "heic"]

    private static func isImage(_ path: String) -> Bool {
        imageExtensions.contains((path as NSString).pathExtension.lowercased())
    }

    private static func encodedPath(_ path: String) -> String {
        path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
    }

    private static func encodedFragment(_ fragment: String) -> String {
        fragment.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? fragment
    }

    /// 裸网址前面可以是什么：空白、`*` `_` `~` `(`，或任何不是 ASCII 字母数字的字（中文紧贴网址很常见）。
    private static func isAutolinkBoundary(_ character: Character) -> Bool {
        !(character.isASCII && (character.isLetter || character.isNumber))
    }

    /// 网址在这些字前结束：空白、`<`、中文标点与全角符号、记号。
    private static func endsURL(_ character: Character) -> Bool {
        if character.isWhitespace || character == "<" || character == MarkdownExtensions.tokenStart { return true }
        guard let scalar = character.unicodeScalars.first else { return true }
        switch scalar.value {
        case 0x3000...0x303F, 0xFF00...0xFF60, 0x2018...0x201F, 0x2026, 0x2014:
            return true
        default:
            return false
        }
    }

    private static func urlAutolink(_ characters: [Character], at start: Int) -> (Segment, Int)? {
        let rest = String(characters[start..<min(characters.count, start + 8)]).lowercased()
        let prefixLength: Int
        let isWWW: Bool
        if rest.hasPrefix("https://") {
            prefixLength = 8
            isWWW = false
        } else if rest.hasPrefix("http://") {
            prefixLength = 7
            isWWW = false
        } else if rest.hasPrefix("www.") {
            prefixLength = 0
            isWWW = true
        } else {
            return nil
        }
        var end = start + prefixLength
        while end < characters.count, !endsURL(characters[end]) { end += 1 }
        var candidate = Array(characters[start..<end])
        trimTrailing(&candidate)
        let domain = candidate[prefixLength...].prefix { $0 != "/" && $0 != "?" && $0 != "#" && $0 != ":" }
        guard isValidDomain(String(domain)) else { return nil }
        let text = String(candidate)
        return (.link(destination: isWWW ? "http://" + text : text, text: text), start + candidate.count)
    }

    /// 去掉网址末尾的标点与不成对的右括号。
    private static func trimTrailing(_ candidate: inout [Character]) {
        while let last = candidate.last {
            if "?!.,:*_~'\";".contains(last) {
                candidate.removeLast()
            } else if last == ")", candidate.filter({ $0 == "(" }).count < candidate.filter({ $0 == ")" }).count {
                candidate.removeLast()
            } else {
                return
            }
        }
    }

    /// 域名：点分的若干段，每段是字母、数字、`-`、`_`，至少一个点；最后两段不带 `_`。
    private static func isValidDomain(_ domain: String) -> Bool {
        let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty }) else { return false }
        guard labels.allSatisfy({ $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" } }) else { return false }
        return !labels.suffix(2).contains { $0.contains("_") }
    }

    private static func isEmailLocal(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber || ".+-_".contains(character))
    }

    private static func emailAutolink(_ characters: [Character], at start: Int) -> (Segment, Int)? {
        var at = start
        while at < characters.count, isEmailLocal(characters[at]) { at += 1 }
        guard at > start, at < characters.count, characters[at] == "@" else { return nil }
        var end = at + 1
        while end < characters.count,
              characters[end].isASCII, characters[end].isLetter || characters[end].isNumber || "-_.".contains(characters[end]) {
            end += 1
        }
        while end > at + 1, characters[end - 1] == "." { end -= 1 }
        let domain = String(characters[(at + 1)..<end])
        guard domain.contains("."), let last = domain.last, last != "-", last != "_" else { return nil }
        let address = String(characters[start..<end])
        return (.link(destination: "mailto:" + address, text: address), end)
    }

    // MARK: - emoji

    private static func shortcode(_ characters: [Character], at start: Int) -> (String, Int)? {
        var end = start + 1
        while end < characters.count, end - start <= 60, characters[end] != ":" {
            let character = characters[end]
            guard character.isASCII, character.isLowercase || character.isNumber || "_+-".contains(character) else { return nil }
            end += 1
        }
        guard end < characters.count, characters[end] == ":", end > start + 1,
              let emoji = EmojiShortcodes.table[String(characters[(start + 1)..<end])]
        else { return nil }
        return (emoji, end + 1)
    }
}
