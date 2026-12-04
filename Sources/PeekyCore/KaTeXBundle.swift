import Foundation

/// 数学公式排版用的 KaTeX（0.19.1，MIT；`scripts/build-katex-bundle.sh` 从 npm 固定版本生成）。
/// app 的 Markdown 预览在文档含公式时把 `script` 作为注入脚本、`css` 作为页面样式带上；页面里的
/// `.peeky-math` 元素（`MarkdownHTMLRenderer` 画的，里面是公式原文）逐个排版，独立公式按 display 模式。
package enum KaTeXBundle {
    package struct Library: Sendable {
        /// katex.min.js（接着官方 copy-tex 扩展：复制选区里的公式得到 `$…$` 源码）加上逐个排版的调用
        package let script: String
        /// katex.min.css，字体内嵌成 data: 地址（页面的内容安全策略只放行 data: 字体）
        package let css: String
    }

    /// 从 PeekyCore 资源包读 KaTeX（寻径见 `CoreResources`）。找不到时为 nil，公式照旧显示原文。
    package static func load() -> Library? {
        guard let scriptURL = CoreResources.url(forResource: "katex.min", withExtension: "js"),
              let cssURL = CoreResources.url(forResource: "katex.min", withExtension: "css"),
              let library = try? String(contentsOf: scriptURL, encoding: .utf8),
              let css = try? String(contentsOf: cssURL, encoding: .utf8)
        else { return nil }
        return Library(script: library + "\n;" + renderCall, css: css)
    }

    /// 逐个 `.peeky-math` 元素排版：公式写错时显示红色原文（颜色与 Mermaid 的出错说明一致，随深浅色变），
    /// 一个出错不影响后面的；库没加载时什么都不做。
    static let renderCall = """
        (function(){if(!window.katex)return;\
        var dark=window.matchMedia&&window.matchMedia('(prefers-color-scheme: dark)').matches;\
        document.querySelectorAll('.peeky-math').forEach(function(e){\
        try{katex.render(e.textContent,e,{displayMode:e.classList.contains('peeky-math-display'),\
        throwOnError:false,errorColor:dark?'#f85149':'#d1242f'});}catch(x){}});})();
        """
}
