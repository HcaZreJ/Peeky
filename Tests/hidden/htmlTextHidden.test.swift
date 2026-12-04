import Testing
@testable import PeekTUI

// MARK: - HTMLText 隐藏样例：跨行注释、<pre>、表格、属性写法、实体、脚本与样式、大小写

@Suite("Hidden_htmlText")
struct Hidden_htmlText {
    @Test("跨行注释隐藏，后面的文字记着自己所在的行")
    func test_htmlText_multilineComment() {
        #expect(HTMLText.blockLines("<!--\nhidden\n-->\n<p>shown</p>") == [HTMLText.Line(kind: .text, text: "shown", lineOffset: 3)])
    }

    @Test("<pre> 里保留换行与空格；紧跟 <pre> 的换行不算")
    func test_htmlText_preKeepsLines() {
        #expect(HTMLText.blockLines("<pre>\na  b\n  c\n</pre>") == [
            HTMLText.Line(kind: .text, text: "a  b", lineOffset: 1),
            HTMLText.Line(kind: .text, text: "  c", lineOffset: 2),
        ])
    }

    @Test("表格每行一行，单元格之间空两格")
    func test_htmlText_table() {
        let html = "<table>\n<tr><td>a</td><td>b</td></tr>\n<tr><th>c</th><td>d</td></tr>\n</table>"
        #expect(HTMLText.blockLines(html).map(\.text) == ["a  b", "c  d"])
    }

    @Test("属性值里的 > 不结束标签；单引号与不带引号的属性值都认；没有 alt 时文字取地址")
    func test_htmlText_attributeForms() {
        #expect(HTMLText.blockLines("<img alt=\"a > b\" src='x.png'>") == [HTMLText.Line(kind: .image(source: "x.png"), text: "a > b", lineOffset: 0)])
        #expect(HTMLText.blockLines("<img src=y.png>") == [HTMLText.Line(kind: .image(source: "y.png"), text: "y.png", lineOffset: 0)])
        #expect(HTMLText.inlineTag("<img src=\"pic.png\">") == .image(source: "pic.png", alt: ""))
    }

    @Test("实体：命名、十进制、十六进制都解开，不认识的原样；&nbsp; 不被折叠")
    func test_htmlText_entities() {
        #expect(HTMLText.blockLines("<p>&lt;tag&gt; &quot;q&quot; &#39;s&#39; &#x4E2D;&#25991; &copy; &unknown;</p>").map(\.text) == ["<tag> \"q\" 's' 中文 © &unknown;"])
        #expect(HTMLText.blockLines("<p>a&nbsp;&nbsp;b</p>").map(\.text) == ["a  b"])
    }

    @Test("脚本与样式的内容不显示；不是标签的 < 原样")
    func test_htmlText_scriptStyleAndLiteralLessThan() {
        #expect(HTMLText.blockLines("<script>alert(1)</script>\n<style>.x{color:red}</style>") == [])
        #expect(HTMLText.blockLines("<p>1 < 2</p>").map(\.text) == ["1 < 2"])
    }

    @Test("大写标签、带属性的 <details open>、摘要里的行内标签")
    func test_htmlText_uppercaseAndNestedSummary() {
        #expect(HTMLText.blockLines("<DETAILS open><SUMMARY><b>Bold</b> title</SUMMARY>") == [HTMLText.Line(kind: .summary, text: "Bold title", lineOffset: 0)])
    }

    @Test("同一行里接连的段落各占一行；全是空白时没有行")
    func test_htmlText_adjacentBlocksAndBlank() {
        #expect(HTMLText.blockLines("<p>a</p><p>b</p>").map(\.text) == ["a", "b"])
        #expect(HTMLText.blockLines("  \n\t\n").isEmpty)
    }
}
