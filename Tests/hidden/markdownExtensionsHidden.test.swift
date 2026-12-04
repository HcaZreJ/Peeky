import Testing
@testable import PeekyCore

// MARK: - MarkdownExtensions 隐藏样例：换行符、脚注里引用脚注、不合格的定义、没闭合的代码块、容器边界

private func token(_ number: Int, _ occurrence: Int) -> String {
    MarkdownExtensions.footnoteToken(number: number, occurrence: occurrence)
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
}
