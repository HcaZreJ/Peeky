import Testing
@testable import PeekyCore
@testable import PeekTUI

// MARK: - MarkdownLayout 可见样例
//
// Markdown 按终端宽度排成屏幕行：左右各留 2 列边距；块与块之间空一行。
// 标题不放大时：H1 整行铺标题底色、H2 下方一行分隔线、H3 强调色粗体。列表按层级换项目符号，
// 任务列表用 [ ] / [✓]；引用每层前缀 ▎；代码块铺底色，有高亮结果时按 token 上色；
// 表格画框线；链接带 OSC 8 地址；每一行记着它来自源文件的第几行。

private let theme = MarkdownTheme.dark

private func rows(_ source: String, width: Int = 40, codeTokens: [Int: [[HighlightedToken]]] = [:]) -> [MarkdownRow] {
    MarkdownLayout.render(source, width: width, theme: theme, codeTokens: codeTokens).rows
}

private func text(_ row: MarkdownRow) -> String {
    row.spans.map(\.text).joined()
}

@Suite("Visible_markdownLayout")
struct Visible_markdownLayout {
    @Test("标题：H1 整行底色、H2 带分隔线、块之间空一行")
    func headings() {
        let laid = rows("# Title\n\n## Sub\n\ntext")
        #expect(text(laid[0]).trimmingCharacters(in: .whitespaces) == "Title")
        #expect(laid[0].fill?.style.background == theme.headingBar)
        #expect(laid[0].spans.contains { $0.style.bold })
        #expect(text(laid[1]).isEmpty)
        #expect(text(laid[2]).trimmingCharacters(in: .whitespaces) == "Sub")
        #expect(text(laid[3]).trimmingCharacters(in: .whitespaces).allSatisfy { $0 == "─" })
        #expect(text(laid[5]).trimmingCharacters(in: .whitespaces) == "text")
        #expect(laid[0].anchor == "title")
    }

    @Test("段落按词折行，左边距 2 列")
    func paragraphWraps() {
        let laid = rows("one two three four five six seven", width: 20)
        #expect(laid.count == 3)
        #expect(laid.allSatisfy { text($0).hasPrefix("  ") })
        #expect(laid.allSatisfy { TextWidth.width(of: text($0)) <= 18 })
    }

    @Test("嵌套列表按层级换项目符号，有序列表编号")
    func lists() {
        let laid = rows("- a\n  - b\n\n1. one\n2. two").map { text($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        #expect(laid == ["• a", "◦ b", "1. one", "2. two"])
    }

    @Test("任务列表用 [ ] 与 [✓]")
    func taskList() {
        let laid = rows("- [ ] todo\n- [x] done").map { text($0).trimmingCharacters(in: .whitespaces) }
        #expect(laid == ["[ ] todo", "[✓] done"])
    }

    @Test("嵌套引用每层一个 ▎ 前缀")
    func nestedQuotes() {
        let laid = rows("> outer\n>\n> > inner").map { text($0).trimmingCharacters(in: .whitespaces) }.filter { $0 != "▎" }
        #expect(laid.first == "▎ outer")
        #expect(laid.last == "▎ ▎ inner")
    }

    @Test("代码块铺底色；有高亮结果时按 token 上色")
    func codeBlock() {
        let source = "```swift\nlet a = 1\n```"
        let plain = rows(source)
        #expect(plain.contains { text($0).contains("let a = 1") && $0.fill?.style.background == theme.codeBlockBackground })
        let colored = rows(source, codeTokens: [0: [[HighlightedToken(text: "let", colorHex: "#569cd6"), HighlightedToken(text: " a = 1", colorHex: "#cccccc")]]])
        let codeRow = colored.first { text($0).contains("let a = 1") }
        #expect(codeRow?.spans.contains { $0.text == "let" && $0.style.foreground == .rgb(0x56, 0x9C, 0xD6) } == true)
        #expect(MarkdownLayout.codeBlocks(in: source) == [MarkdownCodeBlock(index: 0, code: "let a = 1", language: "swift")])
    }

    @Test("代码块长行在空格处软折行，续行以 ↪ 开头并对齐原缩进；复制仍是原文")
    func codeBlockSoftWrap() {
        let laidOut = rows("```\n  alpha beta gamma delta\n```", width: 20)
        let code = laidOut.filter { $0.fill?.style.background == theme.codeBlockBackground }
        // 左边距 2 列 + 代码块内边距 1 列；续行先补原行的 2 格缩进再画 ↪
        let trimmed = code.map { text($0).replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }
        #expect(trimmed == ["     alpha beta", "     ↪ gamma", "     ↪ delta"])
        let selection = TextSelection(anchor: TextPoint(line: 0, column: 0), head: TextPoint(line: laidOut.count - 1, column: .max))
        #expect(SelectionText.markdownText(selection, rows: laidOut) == "  alpha beta gamma delta")
    }

    @Test("表格画框线，中英混排竖线对齐")
    func table() {
        let laid = rows("| 名称 | 说明 |\n|---|---|\n| peek | 终端查看器 |").map(text)
        let tableLines = laid.filter { line in line.contains { "│┌├└".contains($0) } }
        #expect(tableLines.count == 5)
        #expect(Set(tableLines.map { TextWidth.width(of: $0) }).count == 1)
    }

    @Test("链接带地址；每一行记着来源行号")
    func linksAndSourceLines() {
        let laid = rows("first\n\nsee [docs](https://example.com) here")
        #expect(laid[0].sourceLine == 0)
        let linkRow = laid[2]
        #expect(linkRow.sourceLine == 2)
        #expect(linkRow.spans.contains { $0.text == "docs" && $0.style.link == "https://example.com" && $0.style.underline })
        #expect(linkRow.links == ["https://example.com"])
    }

    @Test("HTML：注释隐藏，<details> 显示摘要与内容，行内 <br> 换行，<sup> 等标签只留文字")
    func htmlTags() {
        let laid = rows("<!-- note -->\n\n<details>\n<summary>More</summary>\n\nBody text\n\n</details>\n\nA<br>B<sup>1</sup>")
        let texts = laid.map { text($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        #expect(texts == ["▸ More", "Body text", "A", "B1"])
    }

    @Test("标题锚点按 GitHub 规则：行内代码算字，重名加后缀，加了后缀撞上的继续加")
    func headingAnchors() {
        let laid = rows("# The `peek` tool\n\n## A\n\n## A\n\n## A-1")
        #expect(laid.compactMap(\.anchor) == ["the-peek-tool", "a", "a-1", "a-1-1"])
    }

    @Test("脚注：正文里是 [1] 链到文末；文末一条分隔线，每条脚注以 [1] 开头（链回正文）、↩ 结尾，行号对着定义所在的行")
    func footnotes() throws {
        let laid = rows("Claim[^a].\n\n[^a]: Source https://x.gov", width: 60)
        let claim = try #require(laid.first { text($0).contains("Claim") })
        #expect(text(claim).trimmingCharacters(in: .whitespaces) == "Claim[1].")
        #expect(claim.links == ["#fn-1"])
        #expect(claim.footnoteAnchors == ["fnref-1"])
        #expect(laid.contains { text($0).trimmingCharacters(in: .whitespaces).allSatisfy { $0 == "─" } && !text($0).trimmingCharacters(in: .whitespaces).isEmpty })
        let note = try #require(laid.first { text($0).contains("Source") })
        #expect(text(note).trimmingCharacters(in: .whitespaces) == "[1] Source https://x.gov ↩")
        #expect(note.anchor == "fn-1")
        #expect(note.links == ["#fnref-1", "https://x.gov"])
        #expect(note.sourceLine == 2)
    }

    @Test("提示框：标题一行（提示框颜色、粗体），竖条用提示框颜色，记号行不显示；::: 容器同样")
    func alerts() throws {
        let laid = rows("> [!WARNING]\n> Be careful.")
        #expect(laid.map { text($0).trimmingCharacters(in: .whitespaces) } == ["▎ Warning", "▎ Be careful."])
        let color = try #require(theme.alertColors[.warning])
        #expect(laid[0].spans.contains { $0.text == "Warning" && $0.style.bold && $0.style.foreground == color })
        #expect(laid[1].spans.contains { $0.text.hasPrefix("▎") && $0.style.foreground == color })
        let tip = rows(":::tip Pro move\nUse it.\n:::")
        #expect(tip.map { text($0).trimmingCharacters(in: .whitespaces) } == ["▎ Pro move", "▎ Use it."])
    }

    @Test("[[ ]] 链接、emoji 短码、裸网址")
    func wikiLinksEmojiAutolinks() throws {
        let laid = rows("See [[my note|notes]] :rocket: https://a.com", width: 60)
        #expect(text(laid[0]).trimmingCharacters(in: .whitespaces) == "See notes 🚀 https://a.com")
        #expect(laid[0].links == ["my%20note.md", "https://a.com"])
        #expect(laid[0].spans.contains { $0.text == "https://a.com" && $0.style.link == "https://a.com" && $0.style.underline })
    }

    @Test("代码块编号：先正文、后脚注，与排版时一致；::: 容器里的也算")
    func codeBlocksIncludeFootnotes() {
        let source = "x[^c]\n\n[^c]: Intro\n\n    ```py\n    print(1)\n    ```\n\n:::tip\n```sh\nls\n```\n:::"
        #expect(MarkdownLayout.codeBlocks(in: source).map(\.code) == ["ls", "print(1)"])
    }

    @Test("公式：行内的转成 Unicode 文字；缩进代码块里的记号还原成原文")
    func math() {
        let laid = rows("Area $\\pi r^2$ here")
        #expect(text(laid[0]).trimmingCharacters(in: .whitespaces) == "Area π r² here")
        #expect(rows("    echo $HOME/$USER").contains { text($0).contains("echo $HOME/$USER") })
        #expect(MarkdownLayout.codeBlocks(in: "    echo $HOME/$USER").map(\.code) == ["echo $HOME/$USER"])
    }
}
