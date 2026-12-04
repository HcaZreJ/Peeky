import Testing
import Foundation
@testable import PeekyKit
@testable import PeekyCore

@Suite("Visible_markdownLinkPolicy")
struct Visible_markdownLinkPolicy {

    @Test("用户点击 http(s) 链接 → 取消页内导航，交系统默认浏览器打开原 URL")
    func test_markdownLinkPolicy_linkClickOpensExternally() throws {
        let url = try #require(URL(string: "https://example.com/docs?q=1"))
        let decision = MarkdownLinkPolicy.decision(for: url, isLinkActivated: true)
        #expect(decision == .openExternally(url))
    }

    @Test("loadHTMLString 等程序性加载（非链接点击）→ 放行")
    func test_markdownLinkPolicy_programmaticLoadAllowed() throws {
        let url = try #require(URL(string: "about:blank"))
        let decision = MarkdownLinkPolicy.decision(for: url, isLinkActivated: false)
        #expect(decision == .allow)
    }

    @Test("文档内锚点跳转（about:blank#…）→ 留在页内滚动")
    func test_markdownLinkPolicy_inDocumentAnchorAllowed() throws {
        let url = try #require(URL(string: "about:blank#heading-3"))
        let decision = MarkdownLinkPolicy.decision(for: url, isLinkActivated: true)
        #expect(decision == .allow)
    }
    @Test("文档基准地址是 peeky-file: 加绝对路径，没有 //，空格与中文按百分号编码")
    func test_markdownLinkPolicy_baseURL() throws {
        let base = try #require(MarkdownLinkPolicy.baseURL(forDocumentAt: URL(fileURLWithPath: "/tmp/a b/文档.md")))
        #expect(base.absoluteString == "peeky-file:/tmp/a%20b/%E6%96%87%E6%A1%A3.md")
    }

    @Test("去掉锚点后等于当前文档地址 → 留在页内；不带锚点 → 取消")
    func test_markdownLinkPolicy_sameDocument() throws {
        let document = try #require(URL(string: "peeky-file:/tmp/docs/a.md"))
        let anchor = try #require(URL(string: "peeky-file:/tmp/docs/a.md#%E7%AC%AC%E4%BA%8C%E8%8A%82"))
        #expect(MarkdownLinkPolicy.decision(for: anchor, isLinkActivated: true, documentURL: document) == .allow)
        #expect(MarkdownLinkPolicy.decision(for: document, isLinkActivated: true, documentURL: document) == .cancel)
    }

    @Test("指向别的本机文件 → 交 app 打开，带解码后的锚点")
    func test_markdownLinkPolicy_otherLocalFile() throws {
        let document = try #require(URL(string: "peeky-file:/tmp/docs/a.md"))
        let other = try #require(URL(string: "peeky-file:/tmp/docs/b%20c.md#%E7%AC%AC%E4%BA%8C%E8%8A%82"))
        #expect(MarkdownLinkPolicy.decision(for: other, isLinkActivated: true, documentURL: document)
            == .openLocalFile(URL(fileURLWithPath: "/tmp/docs/b c.md"), anchor: "第二节"))
    }
}
