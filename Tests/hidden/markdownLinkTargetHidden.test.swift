import Testing
import Foundation
@testable import PeekyCore

private let documentDirectory = URL(fileURLWithPath: "/tmp/docs", isDirectory: true)

@Suite("Hidden_markdownLinkTarget")
struct Hidden_markdownLinkTarget {
    @Test("mailto 与自定义 scheme 是外部地址")
    func test_markdownLinkTarget_otherSchemes() throws {
        #expect(MarkdownLinkTarget.classify("mailto:a@b.c", documentDirectory: documentDirectory) == .external(try #require(URL(string: "mailto:a@b.c"))))
        #expect(MarkdownLinkTarget.classify("vscode://file/tmp/a.swift", documentDirectory: documentDirectory) == .external(try #require(URL(string: "vscode://file/tmp/a.swift"))))
    }

    @Test("?query 去掉，只留路径；空锚点算没有锚点")
    func test_markdownLinkTarget_queryAndEmptyAnchor() {
        #expect(MarkdownLinkTarget.classify("x.md?raw=1#", documentDirectory: documentDirectory) == .localFile(path: "/tmp/docs/x.md", anchor: nil))
    }

    @Test("未编码的中文与空格的相对路径原样解析")
    func test_markdownLinkTarget_unencodedUnicode() {
        #expect(MarkdownLinkTarget.classify("笔记 草稿.md#第一节", documentDirectory: documentDirectory) == .localFile(path: "/tmp/docs/笔记 草稿.md", anchor: "第一节"))
    }

    @Test("./ 与多级 .. 规整")
    func test_markdownLinkTarget_dotSegments() {
        #expect(MarkdownLinkTarget.classify("./sub/../a.md", documentDirectory: documentDirectory) == .localFile(path: "/tmp/docs/a.md", anchor: nil))
        #expect(MarkdownLinkTarget.classify("../../x.md", documentDirectory: URL(fileURLWithPath: "/a/b/c", isDirectory: true)) == .localFile(path: "/a/x.md", anchor: nil))
    }

    @Test("只有 # 的地址是空锚点（页首）")
    func test_markdownLinkTarget_bareHash() {
        #expect(MarkdownLinkTarget.classify("#", documentDirectory: documentDirectory) == .anchor(""))
    }

    @Test("JSON、YAML、日志、纯文本在 peeky 里开；视频、压缩包、SVG 图交系统")
    func test_markdownLinkTarget_moreDestinations() {
        func destination(_ path: String) -> MarkdownLinkTarget.Destination {
            MarkdownLinkTarget.destination(for: URL(fileURLWithPath: path), isDirectory: false)
        }
        #expect(destination("/tmp/a.json") == .peeky)
        #expect(destination("/tmp/a.yaml") == .peeky)
        #expect(destination("/tmp/a.log") == .peeky)
        #expect(destination("/tmp/a.txt") == .peeky)
        #expect(destination("/tmp/a.mp4") == .system)
        #expect(destination("/tmp/a.zip") == .system)
        #expect(destination("/tmp/a.svg") == .system)
    }
}
