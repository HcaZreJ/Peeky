import Testing
@testable import PeekyCore

// MARK: - MarkdownExtensions 隐藏样例：换行符、脚注里引用脚注、不合格的定义、没闭合的代码块、容器边界

private func token(_ number: Int, _ occurrence: Int) -> String {
    MarkdownExtensions.footnoteToken(number: number, occurrence: occurrence)
}

private func math(_ tex: String, display: Bool = false) -> String {
    MarkdownExtensions.mathToken(tex, display: display)
}

@Suite("Hidden_markdownExtensions")
struct Hidden_markdownExtensions {
    @Test("Windows 换行：行数不变，定义内容不带回车")
    func test_markdownExtensions_crlf() {
        let result = MarkdownExtensions.preprocess("a[^x]\r\n\r\n[^x]: Def\r\n")
        #expect(result.body.components(separatedBy: "\n").count == 4)
        #expect(result.footnotes.first?.markdown == "Def")
    }

    @Test("脚注内容里引用别的脚注：被引用的排在后面，内容里也换成记号")
    func test_markdownExtensions_nestedReference() {
        let result = MarkdownExtensions.preprocess("a[^a]\n\n[^a]: see [^b]\n[^b]: B")
        #expect(result.footnotes.map(\.label) == ["a", "b"])
        #expect(result.footnotes.first?.markdown == "see \(token(2, 1))")
    }

    @Test("标签带空格的不是定义；行中间的 [^a]: 是引用")
    func test_markdownExtensions_notDefinitions() {
        let result = MarkdownExtensions.preprocess("[^a b]: x\nSee [^a]: here\n\n[^a]: A")
        #expect(result.body == "[^a b]: x\nSee \(token(1, 1)): here\n\n")
    }

    @Test("定义第一行为空、内容全在缩进行里")
    func test_markdownExtensions_emptyFirstLine() {
        let result = MarkdownExtensions.preprocess("a[^e]\n\n[^e]:\n    Indented body")
        #expect(result.footnotes.first?.markdown == "Indented body")
    }

    @Test("没闭合的代码块到文末都算代码；~~~ 围栏也认")
    func test_markdownExtensions_unclosedAndTildeFences() {
        let result = MarkdownExtensions.preprocess("~~~\n[^a]\n~~~\nx[^a]\n\n[^a]: A\n\n```\n[^a]\n[^a]: B")
        #expect(result.body == "~~~\n[^a]\n~~~\nx\(token(1, 1))\n\n\n\n```\n[^a]\n[^a]: B")
        #expect(result.footnotes.map(\.markdown) == ["A"])
    }

    @Test("同一脚注引用三次：记作第 1、2、3 处，引用次数 3")
    func test_markdownExtensions_threeReferences() {
        let result = MarkdownExtensions.preprocess("[^a] [^a] [^a]\n\n[^a]: A")
        #expect(result.body.hasPrefix("\(token(1, 1)) \(token(1, 2)) \(token(1, 3))"))
        #expect(result.footnotes.first?.referenceCount == 3)
    }

    @Test("冒号少于开头的不结束容器；认不出的类型不改写；没结束的容器到文末")
    func test_markdownExtensions_containerEdges() {
        #expect(MarkdownExtensions.preprocess("::::tip\n:::\nx\n::::").body == "> [!TIP]\n> :::\n> x\n")
        #expect(MarkdownExtensions.preprocess(":::details Click\nx\n:::").body == ":::details Click\nx\n:::")
        #expect(MarkdownExtensions.preprocess(":::note\nopen").body == "> [!NOTE]\n> open")
    }

    @Test("美元符号边界：结尾紧跟数字、结尾前是空白、开头后是空白的都不是公式")
    func test_markdownExtensions_dollarRules() {
        #expect(MarkdownExtensions.preprocess("$x$5").body == "$x$5")
        #expect(MarkdownExtensions.preprocess("$x $").body == "$x $")
        #expect(MarkdownExtensions.preprocess("$ x$").body == "$ x$")
        #expect(MarkdownExtensions.preprocess("$5/$6").body == "$5/$6")
    }

    @Test("常见的非公式写法原样：表头 ($)、Excel 绝对引用、shell 变量、文字里当钱用的 $$、行内代码里的 $、转义的方括号")
    func test_markdownExtensions_notMathInProse() {
        let samples = [
            "Payment ($) and Cost ($) per row",
            "Select $B:$E then =SUM($B$2,$C$3)",
            "export PATH=$CUDA_HOME/bin:$PATH and $(uname)-$(arch)",
            "Total sales $$ of ongoing, sales $$ of discontinued",
            "Config/$schema: keep `$schema` intact",
            "Tokens \\[SEP\\] and \\[NOTICE\\] stay",
            "\\[抖音运营攻略（详）\\.pdf\\]",
            "Rename '$ARGUMENTS' to '$NAME' and \"$X.XX\" or \"~$Y\"",
            "变量 $SUITE_NAME、$RUN_ID 都要设，颜色 $ink/$faint",
            "| Pricing | $$$$ | $$$ | Free-$$ |",
            "\\(a\\) the topic sentence comes first",
            "Regex \"lm_head\\(\", \"layers\\.2[0-9]+\\)\" matches",
        ]
        for sample in samples {
            #expect(MarkdownExtensions.preprocess(sample).body == sample)
        }
        #expect(MarkdownExtensions.preprocess("  $$ E = mc^2 $$  ").body == "  " + math("E = mc^2", display: true))
        #expect(MarkdownExtensions.preprocess("where \\(x\\) is $\\theta^*$ or $x^-$").body
            == "where \(math("x")) is \(math("\\theta^*")) or \(math("x^-"))")
    }

    @Test("引用块里跨行的独立公式：公式行去掉 > 前缀，其余行留下前缀")
    func test_markdownExtensions_displayMathInQuote() {
        #expect(MarkdownExtensions.preprocess("> $$\n> x\n> $$").body == "> \(math("x", display: true))\n> \n> ")
    }

    @Test("没闭合的 $$ 原样；转义的反斜杠后面的括号不是公式")
    func test_markdownExtensions_unclosedAndEscaped() {
        #expect(MarkdownExtensions.preprocess("$$\nx").body == "$$\nx")
        #expect(MarkdownExtensions.preprocess("\\\\(a\\\\)").body == "\\\\(a\\\\)")
    }

    @Test("脚注内容里的公式也换成记号")
    func test_markdownExtensions_mathInFootnote() {
        let result = MarkdownExtensions.preprocess("a[^m]\n\n[^m]: Value $\\pi$.")
        #expect(result.footnotes.first?.markdown == "Value \(math("\\pi")).")
    }

    @Test("同一行里公式与脚注引用都换；公式里的 [^x] 不当脚注")
    func test_markdownExtensions_mathAndFootnotes() {
        let result = MarkdownExtensions.preprocess("$a[^x]$ b[^x]\n\n[^x]: X")
        #expect(result.body == "\(math("a[^x]")) b\(token(1, 1))\n\n")
    }

    @Test("链接地址、HTML 标签、尖括号网址里的 $ 不当公式；链接文字里的照认")
    func test_markdownExtensions_mathSkipsLinksAndTags() {
        let source = "[a](http://x.com/$a$b) <span title=\"$y$z\"> <http://x.com/$c$d>"
        #expect(MarkdownExtensions.preprocess(source).body == source)
        #expect(MarkdownExtensions.preprocess("[$x$](u)").body == "[\(math("x"))](u)")
    }

    @Test("跨行独立公式：列表项里的、分隔符同一行带公式的；中间有空行的不算")
    func test_markdownExtensions_displayMathVariants() {
        #expect(MarkdownExtensions.preprocess("- $$\n  x\n  $$").body == "- \(math("x", display: true))\n  \n  ")
        #expect(MarkdownExtensions.preprocess("$$ a\nb $$").body == math("a\nb", display: true) + "\n")
        #expect(MarkdownExtensions.preprocess("$$\nx\n\ny\n$$").body == "$$\nx\n\ny\n$$")
    }
}
