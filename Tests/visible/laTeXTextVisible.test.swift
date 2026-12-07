import Testing
@testable import PeekyCore

// MARK: - LaTeXText 可见样例
//
// 终端里没法排版公式，行内公式转成 Unicode 文字：希腊字母与常用符号换成对应字符；上下标能用 Unicode
// 上下标字符写的就用，写不了的写成 ^(…) / _(…)；\frac 写成 a/b（分子分母不止一个字时加括号），\sqrt 写成 √；
// \text、\mathrm 之类只留文字，\mathbb 换成双线字母；分组用的大括号去掉，空白折叠成一个空格。

@Suite("Visible_laTeXText")
struct Visible_laTeXText {
    @Test("希腊字母与关系符号")
    func test_laTeXText_greekAndRelations() {
        #expect(LaTeXText.unicode("\\alpha + \\beta \\leq \\pi") == "α + β ≤ π")
        #expect(LaTeXText.unicode("a \\cdot b \\times c \\neq d") == "a · b × c ≠ d")
    }

    @Test("上下标：能写成 Unicode 上下标的就写，写不了的写成 ^(…)")
    func test_laTeXText_scripts() {
        #expect(LaTeXText.unicode("x^2 + y_{i+1}") == "x² + yᵢ₊₁")
        #expect(LaTeXText.unicode("e^{i\\pi}") == "e^(iπ)")
    }

    @Test("分数与根号")
    func test_laTeXText_fractionsAndRoots() {
        #expect(LaTeXText.unicode("\\frac{a+b}{2}") == "(a+b)/2")
        #expect(LaTeXText.unicode("\\frac{1}{n}") == "1/n")
        #expect(LaTeXText.unicode("\\sqrt{x} + \\sqrt{x+1}") == "√x + √(x+1)")
    }

    @Test("\\text 只留文字，\\mathbb 换成双线字母")
    func test_laTeXText_textAndFonts() {
        #expect(LaTeXText.unicode("\\text{if } x \\in \\mathbb{R}") == "if x ∈ ℝ")
    }

    @Test("函数名去掉反斜杠，后面紧跟字母时补一个空格")
    func test_laTeXText_operatorNames() {
        #expect(LaTeXText.unicode("\\sin\\theta + \\log(x)") == "sin θ + log(x)")
    }

    @Test("求和、积分、无穷与箭头")
    func test_laTeXText_bigOperators() {
        #expect(LaTeXText.unicode("\\sum_{i=1}^{n} i \\to \\infty") == "∑ᵢ₌₁ⁿ i → ∞")
    }
}
