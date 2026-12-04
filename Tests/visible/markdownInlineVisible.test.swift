import Testing
@testable import PeekyCore

// MARK: - MarkdownInline 可见样例
//
// 文字节点切段：预处理留下的脚注记号变成脚注引用；`[[名字]]`、`[[名字|显示文字]]`、`[[名字#标题]]` 是链到
// 同目录 `名字.md` 的链接（名字自带扩展名时不加 .md），`![[图片.png]]` 是图片；裸网址（http、https、
// www.）与邮箱是链接，末尾的标点不算；`:rocket:` 这类 GitHub 认的 emoji 短码换成 emoji。
// 已经在链接里的文字不再认链接（emoji 照换）。

@Suite("Visible_markdownInline")
struct Visible_markdownInline {
    @Test("脚注记号变成脚注引用")
    func test_markdownInline_footnoteToken() {
        let text = "claim" + MarkdownExtensions.footnoteToken(number: 12, occurrence: 3) + " end"
        #expect(MarkdownInline.segments(text) == [.text("claim"), .footnoteReference(number: 12, occurrence: 3), .text(" end")])
    }

    @Test("[[ ]] 链接：默认链到 名字.md，可写显示文字与标题；自带扩展名的不加 .md；[[#标题]] 链到本文")
    func test_markdownInline_wikiLinks() {
        #expect(MarkdownInline.segments("see [[my note]].") == [.text("see "), .link(destination: "my%20note.md", text: "my note"), .text(".")])
        #expect(MarkdownInline.segments("[[note|Alias]]") == [.link(destination: "note.md", text: "Alias")])
        #expect(MarkdownInline.segments("[[note#Some Heading]]") == [.link(destination: "note.md#Some%20Heading", text: "note#Some Heading")])
        #expect(MarkdownInline.segments("[[report.pdf]]") == [.link(destination: "report.pdf", text: "report.pdf")])
        #expect(MarkdownInline.segments("[[#Setup]]") == [.link(destination: "#Setup", text: "Setup")])
    }

    @Test("![[图片]] 是图片；嵌入的不是图片时当链接")
    func test_markdownInline_embeds() {
        #expect(MarkdownInline.segments("![[diagram v2.png]]") == [.image(source: "diagram%20v2.png", alt: "diagram v2.png")])
        #expect(MarkdownInline.segments("![[note]]") == [.link(destination: "note.md", text: "note")])
    }

    @Test("裸网址与 www. 是链接，末尾标点与不成对的右括号不算")
    func test_markdownInline_autolinks() {
        #expect(MarkdownInline.segments("see https://example.com/a_b?x=1&y=2.") == [
            .text("see "), .link(destination: "https://example.com/a_b?x=1&y=2", text: "https://example.com/a_b?x=1&y=2"), .text("."),
        ])
        #expect(MarkdownInline.segments("www.example.com") == [.link(destination: "http://www.example.com", text: "www.example.com")])
        #expect(MarkdownInline.segments("(see https://x.com/a)") == [.text("(see "), .link(destination: "https://x.com/a", text: "https://x.com/a"), .text(")")])
        #expect(MarkdownInline.segments("https://en.wikipedia.org/wiki/Foo_(bar)") == [
            .link(destination: "https://en.wikipedia.org/wiki/Foo_(bar)", text: "https://en.wikipedia.org/wiki/Foo_(bar)"),
        ])
    }

    @Test("邮箱是 mailto 链接")
    func test_markdownInline_email() {
        #expect(MarkdownInline.segments("mail me@example.com.") == [.text("mail "), .link(destination: "mailto:me@example.com", text: "me@example.com"), .text(".")])
    }

    @Test("emoji 短码换成 emoji，认不出的原样")
    func test_markdownInline_emoji() {
        #expect(MarkdownInline.segments(":rocket: launch :not_an_emoji: :+1: :white_check_mark:") == [.text("🚀 launch :not_an_emoji: 👍 ✅")])
    }

    @Test("链接里的文字不再认链接，emoji 照换")
    func test_markdownInline_insideLink() {
        #expect(MarkdownInline.segments("[[x]] https://a.com :rocket:", linksAllowed: false) == [.text("[[x]] https://a.com 🚀")])
    }

    @Test("公式记号变成公式段；纯文字里公式按 Unicode 写")
    func test_markdownInline_math() {
        let text = "E " + MarkdownExtensions.mathToken("x^2", display: false) + " and " + MarkdownExtensions.mathToken("\\alpha", display: true)
        #expect(MarkdownInline.segments(text) == [.text("E "), .math(tex: "x^2", display: false), .text(" and "), .math(tex: "\\alpha", display: true)])
        #expect(MarkdownInline.displayText(text) == "E x² and α")
    }
}
