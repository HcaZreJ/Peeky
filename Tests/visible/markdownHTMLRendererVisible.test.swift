import Testing
import Foundation
@testable import PeekyKit
@testable import PeekyCore

// MARK: - Helpers
//
// 结构化断言小工具：只用于从渲染出的 HTML 片段里数出现次数 / 取出某个标签
// 自身（含属性）的文本，不涉及 MarkdownHTMLRenderer 的内部实现细节。

/// 计算 needle 在 haystack 中非重叠出现次数。
private func occurrences(of needle: String, in haystack: String) -> Int {
    guard !needle.isEmpty else { return 0 }
    var count = 0
    var searchRange = haystack.startIndex..<haystack.endIndex
    while let range = haystack.range(of: needle, range: searchRange) {
        count += 1
        searchRange = range.upperBound..<haystack.endIndex
    }
    return count
}

/// 安全下标：stub 阶段集合可能是退化的空集合，直接 `array[i]` 会 trap 并
/// 中止整个共享 PeekyTests 进程；越界时返回 nil，交给调用方 `try #require`。
private func element<T>(_ array: [T], _ index: Int) -> T? {
    array.indices.contains(index) ? array[index] : nil
}

@Suite("Visible_markdownHTMLRenderer")
struct Visible_markdownHTMLRenderer {

    @Test("标题带锚点 id 与大纲序号、段落包裹、行内加粗/斜体/代码均按契约渲染")
    func test_markdownHTMLRenderer_headingsParagraphAndInlineFormatting() throws {
        let markdown = "# Title\n\nA paragraph with **bold**, *em*, and `code`."
        let html = MarkdownHTMLRenderer.renderHTML(markdown)

        #expect(html.contains("<h1 id=\"title\" data-heading-index=\"0\">Title</h1>"))
        #expect(html.contains("<p>"))
        #expect(html.contains("<strong>bold</strong>"))
        #expect(html.contains("<em>em</em>"))
        #expect(html.contains("<code>code</code>"))
    }

    @Test("无序列表与带语言的围栏代码块按契约渲染")
    func test_markdownHTMLRenderer_listsAndFencedCodeBlock() throws {
        let markdown = "- Apple\n- Banana\n\n```swift\nlet x = 1\n```"
        let html = MarkdownHTMLRenderer.renderHTML(markdown)

        #expect(html.contains("<ul>"))
        #expect(occurrences(of: "<li>", in: html) == 2)
        #expect(html.contains("Apple"))
        #expect(html.contains("Banana"))
        #expect(html.contains("<pre><code class=\"language-swift\">"))
        #expect(html.contains("let x = 1"))
    }

    @Test("顶部 YAML frontmatter 剥离为 <dl> 键值表：inline scalar 直接展示，含裸引号 value 被容忍")
    func test_markdownHTMLRenderer_extractsFrontmatterInlineScalars() throws {
        let markdown = """
            ---
            name: Explore
            description: Search agent — accepts "medium" or "very thorough" breadth
            ---

            正文段落。
            """
        let result = MarkdownHTMLRenderer.renderWithOutline(markdown)

        #expect(result.html.contains("<dl class=\"peeky-frontmatter\">"))
        #expect(result.html.contains("<dt class=\"peeky-fm-key\">name</dt>"))
        #expect(result.html.contains("<dd class=\"peeky-fm-value\">Explore</dd>"))
        #expect(result.html.contains("<dt class=\"peeky-fm-key\">description</dt>"))
        #expect(result.html.contains("\"medium\""))
        #expect(result.html.contains("\"very thorough\""))
        #expect(result.html.contains("<p>正文段落。</p>"))
        #expect(!result.html.contains("<h2"))
        #expect(!result.html.contains("<hr>"))
        #expect(result.outline.isEmpty)
    }

    @Test("嵌套 YAML frontmatter 的 block value 降级为 <pre class=peeky-fm-block> 分色源码块")
    func test_markdownHTMLRenderer_extractsFrontmatterNestedBlockValue() throws {
        let markdown = """
            ---
            name: fn
            hooks:
              PreToolUse:
                - matcher: "Read|Glob"
            ---

            body
            """
        let result = MarkdownHTMLRenderer.renderWithOutline(markdown)

        #expect(result.html.contains("<dt class=\"peeky-fm-key\">hooks</dt>"))
        #expect(result.html.contains("<pre class=\"peeky-fm-block\">"))
        #expect(result.html.contains("<span class=\"peeky-fm-nested-key\">PreToolUse</span>"))
        #expect(result.html.contains("<span class=\"peeky-fm-dash\">- </span>"))
        #expect(result.html.contains("<span class=\"peeky-fm-nested-key\">matcher</span>"))
        #expect(result.html.contains("\"Read|Glob\""))
        // 顶级扁平 pair 仍走 inline scalar
        #expect(result.html.contains("<dd class=\"peeky-fm-value\">fn</dd>"))
    }

    @Test("renderWithOutline 给出全部标题锚点：从别的文件链接过来时，锚点写成标题原文也对得上")
    func test_markdownHTMLRenderer_headingAnchorsForLinkedDocuments() {
        let result = MarkdownHTMLRenderer.renderWithOutline("# Doc B\n\n## Second Part\n\n##### Deep\n\n## Second Part")
        #expect(result.headingAnchors == ["doc-b", "second-part", "deep", "second-part-1"])
        #expect(GitHubSlug.resolve("Second%20Part", among: Set(result.headingAnchors)) == "second-part")
    }

    @Test("renderWithOutline 提取的大纲与 html 标题 id 对应；documentHTML 组装出完整文档骨架")
    func test_markdownHTMLRenderer_outlineAndDocumentHTMLAssembly() throws {
        let result = MarkdownHTMLRenderer.renderWithOutline("# One\n\n## Two\n\n### Three")

        #expect(result.outline.count == 3)
        let first = try #require(element(result.outline, 0))
        #expect(first.level == 1)
        #expect(first.title == "One")
        let second = try #require(element(result.outline, 1))
        #expect(second.level == 2)
        #expect(second.title == "Two")
        let third = try #require(element(result.outline, 2))
        #expect(third.level == 3)
        #expect(third.title == "Three")

        #expect(result.html.contains("<h1 id=\"one\" data-heading-index=\"0\">One</h1>"))
        #expect(result.html.contains("<h2 id=\"two\" data-heading-index=\"1\">Two</h2>"))
        #expect(result.html.contains("<h3 id=\"three\" data-heading-index=\"2\">Three</h3>"))

        let doc = MarkdownHTMLRenderer.documentHTML(
            bodyHTML: "<h1 id=\"heading-0\">Hi</h1>",
            css: ".markdown-body{color:red}"
        )

        #expect(doc.lowercased().contains("<!doctype html"))
        #expect(doc.contains("<html"))
        #expect(doc.contains("<head"))
        #expect(doc.contains(".markdown-body{color:red}"))
        #expect(doc.contains("<body"))
        #expect(doc.contains("class=\"markdown-body\""))
        #expect(doc.contains("<h1 id=\"heading-0\">Hi</h1>"))
    }

    // MARK: - Mermaid

    @Test("mermaid 代码块包进 peeky-mermaid 容器，源码转义后留在代码块里，结果标出含图")
    func test_markdownHTMLRenderer_mermaidBlockWrappedInContainer() {
        let result = MarkdownHTMLRenderer.renderWithOutline("```mermaid\nflowchart LR\n  A --> B<C>\n```")

        #expect(result.html == "<div class=\"peeky-mermaid\"><pre><code class=\"language-mermaid\">flowchart LR\n  A --&gt; B&lt;C&gt;</code></pre></div>")
        #expect(result.hasMermaid)
    }

    @Test("语言名不分大小写，围栏后的附加说明不影响识别")
    func test_markdownHTMLRenderer_mermaidLanguageCaseInsensitive() {
        let result = MarkdownHTMLRenderer.renderWithOutline("```Mermaid title=\"流程\"\ngraph TD\n```")

        #expect(result.html.hasPrefix("<div class=\"peeky-mermaid\">"))
        #expect(result.hasMermaid)
    }

    @Test("其它语言的代码块照旧输出，结果标出不含图")
    func test_markdownHTMLRenderer_otherCodeBlocksUnchanged() {
        let result = MarkdownHTMLRenderer.renderWithOutline("```swift\nlet a = 1\n```\n\n```\nplain\n```")

        #expect(result.html == "<pre><code class=\"language-swift\">let a = 1</code></pre><pre><code>plain</code></pre>")
        #expect(!result.hasMermaid)
    }

    @Test("列表里的 mermaid 块同样包进容器")
    func test_markdownHTMLRenderer_nestedMermaidBlock() {
        let result = MarkdownHTMLRenderer.renderWithOutline("- item\n\n  ```mermaid\n  graph TD\n  ```")

        #expect(result.html.contains("<div class=\"peeky-mermaid\"><pre><code class=\"language-mermaid\">graph TD</code></pre></div>"))
        #expect(result.hasMermaid)
    }

    @Test("画图时整页带上画图函数与藏起源码的样式；不画图时没有画图函数，但滚动等待的 Promise 照样定义")
    func test_markdownHTMLRenderer_documentHTMLDiagramScript() {
        let withDiagrams = MarkdownHTMLRenderer.documentHTML(bodyHTML: "", css: "", rendersDiagrams: true)
        #expect(withDiagrams.contains("window.peekyRenderDiagrams"))
        #expect(withDiagrams.contains(".peeky-mermaid-rendered>pre{display:none}"))
        #expect(withDiagrams.contains("window.peekyDiagramsReady"))

        let plain = MarkdownHTMLRenderer.documentHTML(bodyHTML: "", css: "")
        #expect(!plain.contains("window.peekyRenderDiagrams"))
        #expect(plain.contains("window.peekyDiagramsReady=Promise.resolve()"))
    }

    @Test("跳到标题与恢复滚动位置都等图画完之后再做")
    func test_markdownHTMLRenderer_scrollWaitsForDiagrams() {
        let doc = MarkdownHTMLRenderer.documentHTML(bodyHTML: "", css: "")

        #expect(doc.contains("function scrollToHeading(n){window.peekyDiagramsReady.then("))
        #expect(doc.contains("function scrollToAnchor(id){window.peekyDiagramsReady.then("))
        #expect(doc.contains("function peekyScrollTo(y){window.peekyDiagramsReady.then("))
    }
    // MARK: - 锚点、本地图片、页面安全策略

    @Test("标题 id 用 GitHub 锚点，重名的加 -1；文内 #… 链接写成与标题 id 一致")
    func test_markdownHTMLRenderer_headingAnchorsAndInPageLinks() {
        let html = MarkdownHTMLRenderer.renderHTML("[去设置](#Setup) [去第二节](#第二节-标题)\n\n## Setup\n\n## 第二节 标题\n\n## Setup")
        #expect(html.contains("<h2 id=\"setup\" data-heading-index=\"0\">Setup</h2>"))
        #expect(html.contains("<h2 id=\"第二节-标题\" data-heading-index=\"1\">第二节 标题</h2>"))
        #expect(html.contains("<h2 id=\"setup-1\" data-heading-index=\"2\">Setup</h2>"))
        #expect(html.contains("<a href=\"#setup\">去设置</a>"))
        #expect(html.contains("<a href=\"#第二节-标题\">去第二节</a>"))
    }

    @Test("file:// 写法的图片地址改成路径，交给文档基准地址解析；相对路径原样保留")
    func test_markdownHTMLRenderer_fileImageSource() {
        let html = MarkdownHTMLRenderer.renderHTML("![a](file:///tmp/shots/a%20b.png) ![b](../assets/b.png)")
        #expect(html.contains("<img src=\"/tmp/shots/a%20b.png\" alt=\"a\">"))
        #expect(html.contains("<img src=\"../assets/b.png\" alt=\"b\">"))
    }

    @Test("整页带内容安全策略：只放行页面自己的脚本，文档里的脚本不执行，图片可来自本机与网络")
    func test_markdownHTMLRenderer_contentSecurityPolicy() {
        let doc = MarkdownHTMLRenderer.documentHTML(bodyHTML: "<script>alert(1)</script>", css: "")
        #expect(doc.contains("<meta http-equiv=\"Content-Security-Policy\""))
        #expect(doc.contains("script-src 'sha256-"))
        #expect(doc.contains("img-src peeky-file: data: https: http:"))
        #expect(!doc.contains("script-src 'unsafe-inline'"))
    }

    @Test("脚注：正文里是上标编号链到文末，同一脚注第二处引用另有 id；文末列表每条带 ↩ 链回各处引用，裸网址可点")
    func test_markdownHTMLRenderer_footnotes() {
        let html = MarkdownHTMLRenderer.renderHTML("Claim.[^a] Again[^a]\n\n[^a]: Source https://x.gov")
        #expect(html.contains("<sup><a href=\"#fn-1\" id=\"fnref-1\" data-footnote-ref aria-describedby=\"footnote-label\">1</a></sup>"))
        #expect(html.contains("<sup><a href=\"#fn-1\" id=\"fnref-1-2\" data-footnote-ref aria-describedby=\"footnote-label\">1</a></sup>"))
        #expect(html.contains("<section class=\"footnotes\" data-footnotes><h2 id=\"footnote-label\" class=\"sr-only\">Footnotes</h2><ol><li id=\"fn-1\">"))
        #expect(html.contains("<p>Source <a href=\"https://x.gov\">https://x.gov</a> <a href=\"#fnref-1\" class=\"data-footnote-backref\" aria-label=\"Back to reference 1\">↩</a> <a href=\"#fnref-1-2\" class=\"data-footnote-backref\" aria-label=\"Back to reference 1-2\">↩<sup>2</sup></a></p>"))
        #expect(!html.contains("[^a]"))
    }

    @Test("提示框：> [!WARNING] 画成 GitHub 的提示框（图标加标题），记号行不显示；::: 容器同样，标题可自定")
    func test_markdownHTMLRenderer_alerts() {
        let warning = MarkdownHTMLRenderer.renderHTML("> [!WARNING]\n> Be careful.")
        #expect(warning.hasPrefix("<div class=\"markdown-alert markdown-alert-warning\"><p class=\"markdown-alert-title\"><svg class=\"octicon octicon-alert mr-2\""))
        #expect(warning.contains("</svg>Warning</p><p>Be careful.</p></div>"))
        #expect(!warning.contains("[!WARNING]"))
        let tip = MarkdownHTMLRenderer.renderHTML(":::tip Pro move\nUse it.\n:::")
        #expect(tip.contains("markdown-alert-tip"))
        #expect(tip.contains("</svg>Pro move</p><p>Use it.</p></div>"))
        #expect(MarkdownHTMLRenderer.renderHTML("> just a quote") == "<blockquote><p>just a quote</p></blockquote>")
    }

    @Test("[[ ]] 链接与 emoji 短码")
    func test_markdownHTMLRenderer_wikiLinksAndEmoji() {
        let html = MarkdownHTMLRenderer.renderHTML("See [[my note|notes]] :rocket:")
        #expect(html == "<p>See <a href=\"my%20note.md\">notes</a> 🚀</p>")
    }

    @Test("标题里的 emoji 短码：大纲显示 emoji，锚点按 GitHub 规则去掉 emoji")
    func test_markdownHTMLRenderer_emojiInHeading() {
        let result = MarkdownHTMLRenderer.renderWithOutline("# Launch :rocket:")
        #expect(result.outline.first?.title == "Launch 🚀")
        #expect(result.html == "<h1 id=\"launch-\" data-heading-index=\"0\">Launch 🚀</h1>")
    }

    @Test("公式：行内与独立的画成带 class 的元素，原文转义后放在里面；```math 代码块是独立公式；含公式时 hasMath")
    func test_markdownHTMLRenderer_math() {
        #expect(MarkdownHTMLRenderer.renderHTML("a $x<y$ b") == "<p>a <span class=\"peeky-math\">x&lt;y</span> b</p>")
        #expect(MarkdownHTMLRenderer.renderHTML("$$\\sum_i a_i$$") == "<p><span class=\"peeky-math peeky-math-display\">\\sum_i a_i</span></p>")
        #expect(MarkdownHTMLRenderer.renderHTML("```math\nE=mc^2\n```") == "<div class=\"peeky-math peeky-math-display\">E=mc^2</div>")
        #expect(MarkdownHTMLRenderer.renderWithOutline("$x$").hasMath)
        #expect(!MarkdownHTMLRenderer.renderWithOutline("costs $5").hasMath)
    }

    @Test("排公式时整页带上 KaTeX 样式与宽公式横向滚动的样式；不排公式时没有")
    func test_markdownHTMLRenderer_documentHTMLMathStyle() {
        let withMath = MarkdownHTMLRenderer.documentHTML(bodyHTML: "", css: "", mathCSS: ".katex{font:1em KaTeX_Main}")
        #expect(withMath.contains("<style>.katex{font:1em KaTeX_Main}</style>"))
        #expect(withMath.contains(".markdown-body .katex-display{overflow-x:auto"))
        let plain = MarkdownHTMLRenderer.documentHTML(bodyHTML: "", css: "")
        #expect(!plain.contains("katex"))
    }
}
