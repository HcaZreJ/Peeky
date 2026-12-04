import Testing
@testable import PeekyCore

// MARK: - KaTeXBundle 可见样例
//
// 页面里的 `.peeky-math` 元素交 KaTeX 排版：资源包里有 katex.min.js（接着 copy-tex 扩展）与 katex.min.css
// （字体全部内嵌成 data: 地址）。注入页面的脚本是库加上逐个排版的调用，独立公式按 display 模式排。

@Suite("Visible_kaTeXBundle")
struct Visible_kaTeXBundle {
    @Test("资源读得到：脚本带逐个排版 .peeky-math 的调用，样式里的字体全部内嵌")
    func test_kaTeXBundle_load() throws {
        let library = try #require(KaTeXBundle.load())
        #expect(library.script.contains("katex.render"))
        #expect(library.script.contains("querySelectorAll('.peeky-math')"))
        #expect(library.script.contains("peeky-math-display"))
        #expect(library.css.contains("data:font/woff2;base64,"))
        #expect(!library.css.contains("url(fonts/"))
    }
}
