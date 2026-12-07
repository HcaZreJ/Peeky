import Testing
@testable import PeekyCore

// MARK: - LaTeXText 隐藏样例：转义字符、间距命令、嵌套、认不出的命令、空输入

@Suite("Hidden_laTeXText")
struct Hidden_laTeXText {
    @Test("转义字符与间距命令")
    func test_laTeXText_escapesAndSpacing() {
        #expect(LaTeXText.unicode("\\{a\\} 50\\%") == "{a} 50%")
        #expect(LaTeXText.unicode("a\\,b\\quad c") == "a b c")
    }

    @Test("嵌套：根号在分子里、上标在分母里")
    func test_laTeXText_nested() {
        #expect(LaTeXText.unicode("\\frac{\\sqrt{a}}{b^2}") == "√a/b²")
    }

    @Test("单个写不成上标的字母写成 ^q；多个字母都能写时整串上标")
    func test_laTeXText_scriptFallbacks() {
        #expect(LaTeXText.unicode("x^q") == "x^q")
        #expect(LaTeXText.unicode("x^{ab}") == "xᵃᵇ")
    }

    @Test("\\left 与 \\right 去掉，括号留下；\\mathbf 只留字母")
    func test_laTeXText_delimitersAndBold() {
        #expect(LaTeXText.unicode("\\left(\\mathbf{v}\\right)") == "(v)")
    }

    @Test("认不出的命令原样留着；空输入得到空串")
    func test_laTeXText_unknownAndEmpty() {
        #expect(LaTeXText.unicode("\\unknowncmd x") == "\\unknowncmd x")
        #expect(LaTeXText.unicode("") == "")
    }

    @Test("双线字母、省略号、偏导")
    func test_laTeXText_misc() {
        #expect(LaTeXText.unicode("\\mathbb{N} \\ldots \\partial f") == "ℕ … ∂ f")
    }

    @Test("矩阵按环境加括号，行之间用分号；上标星号写成 *；括号内侧不留空格")
    func test_laTeXText_matricesAndStar() {
        #expect(LaTeXText.unicode("\\begin{pmatrix} 1 & 0 \\\\ 0 & 1 \\end{pmatrix}") == "(1 0; 0 1)")
        #expect(LaTeXText.unicode("\\begin{bmatrix} a \\end{bmatrix}") == "[a]")
        #expect(LaTeXText.unicode("x_i^* + \\left( a + b \\right)") == "xᵢ* + (a + b)")
    }
}
