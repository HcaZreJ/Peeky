import Testing
@testable import PeekyCore

// MARK: - KaTeXBundle 隐藏样例：排版出错不抛异常，错误文字用 GitHub 的红色并随深浅色变

@Suite("Hidden_kaTeXBundle")
struct Hidden_kaTeXBundle {
    @Test("公式写错时显示红色源码，不中断后面的公式；库没加载时什么都不做")
    func test_kaTeXBundle_renderCallIsDefensive() {
        let call = KaTeXBundle.renderCall
        #expect(call.contains("throwOnError:false"))
        #expect(call.contains("#d1242f") && call.contains("#f85149"))
        #expect(call.hasPrefix("(function(){if(!window.katex)return;"))
    }
}
