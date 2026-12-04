import Foundation
import UniformTypeIdentifiers

/// Markdown 里一个链接（或图片）地址指向哪里。app 与终端版共用：终端版拿原始地址分类，
/// app 拿 WebView 解析好的地址经 `MarkdownLinkPolicy` 分流，落到本地文件后都用 `destination(for:isDirectory:)`
/// 决定在 peeky 里打开还是交系统默认程序。
package enum MarkdownLinkTarget: Equatable, Sendable {
    /// 本文档里的某处：`#` 后面的部分，已解百分号编码
    case anchor(String)
    /// 本机文件：绝对路径（已解百分号编码、已规整 `..`），`anchor` 是 `#` 后面的部分
    case localFile(path: String, anchor: String?)
    /// 带 scheme 的其他地址（http、mailto、vscode…），交系统打开
    case external(URL)
    /// 空地址，或相对路径但不知道文档在哪个目录
    case unresolvable

    /// 按原始地址分类。相对路径相对 `documentDirectory` 解析。
    package static func classify(_ destination: String, documentDirectory: URL?) -> MarkdownLinkTarget {
        let trimmed = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .unresolvable }
        if trimmed.hasPrefix("#") {
            return .anchor(decoded(String(trimmed.dropFirst())))
        }
        if hasScheme(trimmed) {
            guard let url = URL(string: trimmed) ?? URL(string: trimmed.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? "") else {
                return .unresolvable
            }
            guard url.isFileURL else { return .external(url) }
            return .localFile(path: url.standardizedFileURL.path, anchor: url.fragment.flatMap(nonEmptyAnchor))
        }
        let (pathPart, fragment) = splitFragment(trimmed)
        let path = decoded(String(pathPart.prefix { $0 != "?" }))
        let anchor = fragment.flatMap(nonEmptyAnchor)
        if path.hasPrefix("/") {
            return .localFile(path: URL(fileURLWithPath: path).standardizedFileURL.path, anchor: anchor)
        }
        guard let documentDirectory, !path.isEmpty else { return .unresolvable }
        return .localFile(path: documentDirectory.appendingPathComponent(path).standardizedFileURL.path, anchor: anchor)
    }

    /// `scheme:` 开头（RFC 3986：字母起头，之后字母、数字、`+`、`-`、`.`）。
    private static func hasScheme(_ text: String) -> Bool {
        guard let colon = text.firstIndex(of: ":"), colon != text.startIndex else { return false }
        let scheme = text[..<colon]
        guard let first = scheme.first, first.isASCII, first.isLetter else { return false }
        return scheme.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "+-.".contains($0)) }
    }

    private static func splitFragment(_ text: String) -> (path: Substring, fragment: String?) {
        guard let hash = text.firstIndex(of: "#") else { return (text[...], nil) }
        return (text[..<hash], String(text[text.index(after: hash)...]))
    }

    private static func nonEmptyAnchor(_ fragment: String) -> String? {
        fragment.isEmpty ? nil : decoded(fragment)
    }

    private static func decoded(_ text: String) -> String {
        text.removingPercentEncoding ?? text
    }

    /// 本地文件在哪里打开。
    package enum Destination: Equatable, Sendable {
        /// 在 peeky 里开一个新标签：peeky 认得的文本类文件
        case peeky
        /// 交系统默认程序：目录、图片、PDF、网页等
        case system
    }

    /// 文本类文件（peeky 认得的扩展名、系统归为纯文本的类型、没有扩展名）在 peeky 里打开；
    /// 目录、图片、PDF、网页与其他二进制类型交系统。
    package static func destination(for url: URL, isDirectory: Bool) -> Destination {
        guard !isDirectory else { return .system }
        let ext = url.pathExtension.lowercased()
        guard !ext.isEmpty else { return .peeky }
        if peekyExtensions.contains(ext) { return .peeky }
        guard let type = UTType(filenameExtension: ext) else { return .system }
        if type.conforms(to: .html) || type.conforms(to: .image) || type.conforms(to: .pdf) { return .system }
        return type.conforms(to: .text) ? .peeky : .system
    }

    /// peeky 有专门显示方式、或系统未必归为纯文本的扩展名。
    private static let peekyExtensions: Set<String> = [
        "md", "markdown", "mdown", "mkd", "json", "jsonl", "ndjson", "yaml", "yml", "xml", "plist",
        "csv", "tsv", "log", "txt", "toml", "ini", "conf", "config", "env",
    ]
}
