import Testing
@testable import PeekTUI

// MARK: - HTMLText 可见样例
//
// 终端版把 Markdown 里的 HTML 转成文字：注释隐藏；`<details>` 的摘要单独一行；`<img>` 变成图片行，
// 文字取 alt；`<h1>`–`<h6>` 是标题行；`<br>` 与块级标签换行，列表项前加 •；实体解开，空白折叠。
// 行内 HTML 只认 `<br>`（换行）与 `<img>`（图片），其余标签隐藏、留下标签之间的文字。

@Suite("Visible_htmlText")
struct Visible_htmlText {
    @Test("注释整块隐藏")
    func test_htmlText_commentHidden() {
        #expect(HTMLText.blockLines("<!-- 这里是给编辑看的备注 -->") == [])
    }

    @Test("<details> 的摘要单独一行；</details> 不占行")
    func test_htmlText_detailsSummary() {
        #expect(HTMLText.blockLines("<details>\n<summary>More info</summary>\n") == [HTMLText.Line(kind: .summary, text: "More info", lineOffset: 1)])
        #expect(HTMLText.blockLines("</details>") == [])
    }

    @Test("居中的 logo：<img> 变成图片行，文字取 alt，记下地址")
    func test_htmlText_centeredLogo() {
        let html = "<p align=\"center\">\n  <img src=\"logo.png\" alt=\"Logo\" width=\"120\">\n</p>"
        #expect(HTMLText.blockLines(html) == [HTMLText.Line(kind: .image(source: "logo.png"), text: "Logo", lineOffset: 1)])
    }

    @Test("<h1>…</h1> 是标题行")
    func test_htmlText_heading() {
        #expect(HTMLText.blockLines("<h1 align=\"center\">Peeky</h1>") == [HTMLText.Line(kind: .heading, text: "Peeky", lineOffset: 0)])
    }

    @Test("<br> 与块级标签换行；实体解开；空白折叠成一个空格")
    func test_htmlText_breaksEntitiesWhitespace() {
        #expect(HTMLText.blockLines("<div>line one<br>line   two &amp;\n more</div>") == [
            HTMLText.Line(kind: .text, text: "line one", lineOffset: 0),
            HTMLText.Line(kind: .text, text: "line two & more", lineOffset: 0),
        ])
    }

    @Test("列表项前加 •")
    func test_htmlText_listItems() {
        #expect(HTMLText.blockLines("<ul>\n<li>one</li>\n<li>two</li>\n</ul>").map(\.text) == ["• one", "• two"])
    }

    @Test("行内标签：<br> 换行，<img> 是图片，注释与其他标签隐藏")
    func test_htmlText_inlineTags() {
        #expect(HTMLText.inlineTag("<br>") == .lineBreak)
        #expect(HTMLText.inlineTag("<br/>") == .lineBreak)
        #expect(HTMLText.inlineTag("<BR />") == .lineBreak)
        #expect(HTMLText.inlineTag("<!-- x -->") == .hidden)
        #expect(HTMLText.inlineTag("<sup>") == .hidden)
        #expect(HTMLText.inlineTag("</kbd>") == .hidden)
        #expect(HTMLText.inlineTag("<img src=\"a.png\" alt=\"A\">") == .image(source: "a.png", alt: "A"))
    }
}
