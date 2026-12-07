import Testing
@testable import PeekyCore

// MARK: - MarkdownExtensions 可见样例
//
// 解析前的预处理，行数不变：脚注定义从正文里抽出（原来的行变空行），正文里有定义的脚注引用换成记号，
// 编号按第一次被引用的先后；没被引用的定义丢掉，没有定义的引用原样。`:::tip 标题` 容器改写成
// `> [!TIP] 标题` 提示框。公式（`$…$`、`` $`…`$ ``、`\\(…\\)` 行内；`$$…$$`、独占一行的 `\\[…\\]` 独立成块，可跨行）换成记号，
// 公式原文原样保存；美元符号按 Pandoc 规则认（开头 `$` 后不是空白，结尾 `$` 前不是空白、后面不紧跟数字）。
// 代码块、行内代码、反斜杠转义里的写法不动。

private func token(_ number: Int, _ occurrence: Int) -> String {
    MarkdownExtensions.footnoteToken(number: number, occurrence: occurrence)
}

private func math(_ tex: String, display: Bool = false) -> String {
    MarkdownExtensions.mathToken(tex, display: display)
}

@Suite("Visible_markdownExtensions")
struct Visible_markdownExtensions {
    @Test("脚注：引用换成记号、定义抽出成空行，编号按第一次引用的先后，同一脚注第二次引用记作第 2 处")
    func test_markdownExtensions_footnotesNumberedByFirstReference() {
        let source = "A claim.[^dev2] More[^reg][^dev2]\n\n[^reg]: Reg source. https://x.gov\n[^dev2]: Dev source."
        let result = MarkdownExtensions.preprocess(source)
        #expect(result.body == "A claim.\(token(1, 1)) More\(token(2, 1))\(token(1, 2))\n\n\n")
        #expect(result.footnotes == [
            MarkdownExtensions.Footnote(number: 1, label: "dev2", markdown: "Dev source.", sourceLine: 3, referenceCount: 2),
            MarkdownExtensions.Footnote(number: 2, label: "reg", markdown: "Reg source. https://x.gov", sourceLine: 2, referenceCount: 1),
        ])
    }

    @Test("没有定义的引用原样；没被引用的定义丢掉，它的行照样变空行")
    func test_markdownExtensions_undefinedAndUnused() {
        let result = MarkdownExtensions.preprocess("See [^missing].\n\n[^unused]: Nobody cites me.")
        #expect(result.body == "See [^missing].\n\n")
        #expect(result.footnotes.isEmpty)
    }

    @Test("定义可以跨多段：缩进四格的行接着算，紧跟的不缩进行也接着算")
    func test_markdownExtensions_multiParagraphDefinition() {
        let source = "Text[^n]\n\n[^n]: First line\nlazy line\n\n    Second paragraph\n\nAfter"
        let result = MarkdownExtensions.preprocess(source)
        #expect(result.body == "Text\(token(1, 1))\n\n\n\n\n\n\nAfter")
        #expect(result.footnotes.first?.markdown == "First line\nlazy line\n\nSecond paragraph")
    }

    @Test("代码块、行内代码、反斜杠转义里的脚注写法不动")
    func test_markdownExtensions_codeUntouched() {
        let source = "Real[^n] `[^n]` \\[^n]\n\n```\n[^n]\n[^n]: in code\n```\n\n[^n]: Def"
        let result = MarkdownExtensions.preprocess(source)
        #expect(result.body == "Real\(token(1, 1)) `[^n]` \\[^n]\n\n```\n[^n]\n[^n]: in code\n```\n\n")
        #expect(result.footnotes.map(\.markdown) == ["Def"])
    }

    @Test("脚注标签不分大小写")
    func test_markdownExtensions_labelCaseInsensitive() {
        let result = MarkdownExtensions.preprocess("x[^Note]\n\n[^note]: Def")
        #expect(result.body == "x\(token(1, 1))\n\n")
        #expect(result.footnotes.map(\.label) == ["note"])
    }

    @Test(":::tip 标题 改写成提示框，容器里每行加 >，结束的 ::: 变空行")
    func test_markdownExtensions_containerToAlert() {
        #expect(MarkdownExtensions.preprocess(":::tip Pro move\nUse it.\n:::\nafter").body == "> [!TIP] Pro move\n> Use it.\n\nafter")
        #expect(MarkdownExtensions.preprocess("::: warning\nCareful\n:::").body == "> [!WARNING]\n> Careful\n")
        #expect(MarkdownExtensions.preprocess(":::info\nFYI\n:::").body == "> [!INFO]\n> FYI\n")
    }

    @Test("容器可以嵌套（外层冒号更多）；容器里的代码块原样带上 >，代码里的 ::: 不算")
    func test_markdownExtensions_nestedContainersAndCode() {
        let source = "::::note\nouter\n:::danger\ninner\n:::\n```\n:::\n```\n::::"
        #expect(MarkdownExtensions.preprocess(source).body == "> [!NOTE]\n> outer\n> > [!DANGER]\n> > inner\n> \n> ```\n> :::\n> ```\n")
    }

    @Test("行内公式三种写法换成记号，公式里的 * 与 _ 原样保存")
    func test_markdownExtensions_inlineMath() {
        #expect(MarkdownExtensions.preprocess("a $x^2$ b").body == "a \(math("x^2")) b")
        #expect(MarkdownExtensions.preprocess("\\(a_1 * b_2\\)").body == math("a_1 * b_2"))
        #expect(MarkdownExtensions.preprocess("$`y < z`$").body == math("y < z"))
    }

    @Test("独立公式：单行的 $$…$$ 与 \\[…\\]；跨行的记号放在第一行，其余行变空行")
    func test_markdownExtensions_displayMath() {
        #expect(MarkdownExtensions.preprocess("$$E=mc^2$$").body == math("E=mc^2", display: true))
        #expect(MarkdownExtensions.preprocess("\\[x^2\\]").body == math("x^2", display: true))
        #expect(MarkdownExtensions.preprocess("$$\na = 1\nb = 2\n$$\nafter").body == math("a = 1\nb = 2", display: true) + "\n\n\n\nafter")
    }

    @Test("钱数不是公式；转义的 \\$、行内代码与 ```math 代码块原样")
    func test_markdownExtensions_notMath() {
        #expect(MarkdownExtensions.preprocess("costs $5 and $10").body == "costs $5 and $10")
        #expect(MarkdownExtensions.preprocess("\\$x$ and `$y$`").body == "\\$x$ and `$y$`")
        #expect(MarkdownExtensions.preprocess("```math\nx^2\n```").body == "```math\nx^2\n```")
    }

    @Test("记号还原成原文写法（缩进代码块、HTML 块里用）：脚注写回标签，公式写回美元符号")
    func test_markdownExtensions_restoringTokens() {
        let result = MarkdownExtensions.preprocess("a[^Note] $x$\n\n[^Note]: N")
        #expect(MarkdownExtensions.restoringTokens(result.body, footnotes: result.footnotes) == "a[^Note] $x$\n\n")
        #expect(MarkdownExtensions.restoringTokens(math("y", display: true), footnotes: []) == "$$y$$")
    }
}
