import Testing
@testable import PeekyCore

// MARK: - MarkdownInline 隐藏样例：网址的起止、中文标点、[[ ]] 的残缺写法、emoji 边界、多位编号

@Suite("Hidden_markdownInline")
struct Hidden_markdownInline {
    @Test("网址前面紧贴字母的不认；没有点的域名不认")
    func test_markdownInline_autolinkStart() {
        #expect(MarkdownInline.segments("foohttps://x.com") == [.text("foohttps://x.com")])
        #expect(MarkdownInline.segments("http://localhost:3000") == [.text("http://localhost:3000")])
        #expect(MarkdownInline.segments("https://") == [.text("https://")])
    }

    @Test("网址在中文标点处结束；网址里的中文保留")
    func test_markdownInline_cjkPunctuation() {
        #expect(MarkdownInline.segments("见 https://x.com/a，然后") == [.text("见 "), .link(destination: "https://x.com/a", text: "https://x.com/a"), .text("，然后")])
        #expect(MarkdownInline.segments("https://zh.wikipedia.org/wiki/药品") == [.link(destination: "https://zh.wikipedia.org/wiki/药品", text: "https://zh.wikipedia.org/wiki/药品")])
    }

    @Test("末尾多个标点都不算")
    func test_markdownInline_trailingPunctuation() {
        #expect(MarkdownInline.segments("https://x.com/a.),") == [.link(destination: "https://x.com/a", text: "https://x.com/a"), .text(".),")])
    }

    @Test("[[ ]] 的残缺写法：空的、没闭合的原样；显示文字为空时用名字；多出的 ] 留着")
    func test_markdownInline_wikiEdges() {
        #expect(MarkdownInline.segments("[[]]") == [.text("[[]]")])
        #expect(MarkdownInline.segments("[[a") == [.text("[[a")])
        #expect(MarkdownInline.segments("[[a|]]") == [.link(destination: "a.md", text: "a")])
        #expect(MarkdownInline.segments("[[a]]]") == [.link(destination: "a.md", text: "a"), .text("]")])
    }

    @Test("emoji 短码紧挨冒号与文字也换")
    func test_markdownInline_emojiAdjacent() {
        #expect(MarkdownInline.segments("::rocket:: a:tada:b") == [.text(":🚀: a🎉b")])
    }

    @Test("没有 @ 前后两段或域名没有点的不是邮箱")
    func test_markdownInline_notEmail() {
        #expect(MarkdownInline.segments("a@b and @mention") == [.text("a@b and @mention")])
    }

    @Test("普通文字原样一段")
    func test_markdownInline_plain() {
        #expect(MarkdownInline.segments("just text") == [.text("just text")])
        #expect(MarkdownInline.segments("") == [])
    }
}
