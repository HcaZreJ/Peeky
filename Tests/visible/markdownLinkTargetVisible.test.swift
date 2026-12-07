import Testing
import Foundation
@testable import PeekyCore

// MARK: - MarkdownLinkTarget 可见样例
//
// 链接地址分四类：本文某处（#…）、本机文件（相对路径按文档目录解析）、带 scheme 的外部地址、解析不了。
// 本机文件里，文本类在 peeky 里开，目录、图片、PDF、网页交系统。

private let documentDirectory = URL(fileURLWithPath: "/tmp/docs", isDirectory: true)

@Suite("Visible_markdownLinkTarget")
struct Visible_markdownLinkTarget {
    @Test("# 开头是本文某处，锚点解百分号编码")
    func test_markdownLinkTarget_anchor() {
        #expect(MarkdownLinkTarget.classify("#第二节", documentDirectory: documentDirectory) == .anchor("第二节"))
        #expect(MarkdownLinkTarget.classify("#%E7%AC%AC%E4%BA%8C%E8%8A%82", documentDirectory: documentDirectory) == .anchor("第二节"))
    }

    @Test("相对路径按文档目录解析，带锚点的拆出锚点")
    func test_markdownLinkTarget_relativeFile() {
        #expect(MarkdownLinkTarget.classify("other.md", documentDirectory: documentDirectory) == .localFile(path: "/tmp/docs/other.md", anchor: nil))
        #expect(MarkdownLinkTarget.classify("../a b/x.md#sec", documentDirectory: documentDirectory) == .localFile(path: "/tmp/a b/x.md", anchor: "sec"))
    }

    @Test("百分号编码的相对路径解码；绝对路径与 file: 地址取路径")
    func test_markdownLinkTarget_encodedAndAbsolute() {
        #expect(MarkdownLinkTarget.classify("my%20file.md", documentDirectory: documentDirectory) == .localFile(path: "/tmp/docs/my file.md", anchor: nil))
        #expect(MarkdownLinkTarget.classify("/abs/y.md", documentDirectory: documentDirectory) == .localFile(path: "/abs/y.md", anchor: nil))
        #expect(MarkdownLinkTarget.classify("file:///abs/z.md#h", documentDirectory: documentDirectory) == .localFile(path: "/abs/z.md", anchor: "h"))
    }

    @Test("带 scheme 的地址是外部地址；空地址与没有文档目录的相对路径解析不了")
    func test_markdownLinkTarget_externalAndUnresolvable() throws {
        let web = try #require(URL(string: "https://example.com/x?q=1#top"))
        #expect(MarkdownLinkTarget.classify("https://example.com/x?q=1#top", documentDirectory: documentDirectory) == .external(web))
        #expect(MarkdownLinkTarget.classify("  ", documentDirectory: documentDirectory) == .unresolvable)
        #expect(MarkdownLinkTarget.classify("other.md", documentDirectory: nil) == .unresolvable)
    }

    @Test("文本类文件与没有扩展名的文件在 peeky 里开；目录、图片、PDF、网页交系统")
    func test_markdownLinkTarget_destination() {
        func destination(_ path: String, directory: Bool = false) -> MarkdownLinkTarget.Destination {
            MarkdownLinkTarget.destination(for: URL(fileURLWithPath: path), isDirectory: directory)
        }
        #expect(destination("/tmp/a.md") == .peeky)
        #expect(destination("/tmp/main.swift") == .peeky)
        #expect(destination("/tmp/Makefile") == .peeky)
        #expect(destination("/tmp/shot.png") == .system)
        #expect(destination("/tmp/paper.pdf") == .system)
        #expect(destination("/tmp/index.html") == .system)
        #expect(destination("/tmp/docs", directory: true) == .system)
    }
}
