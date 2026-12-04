import CryptoKit
import Foundation
import Markdown

/// Markdown → HTML 渲染（WebView 路径）：把 GFM markdown 转成 `.markdown-body` 内层
/// HTML，交由 WKWebView + 真 github-markdown-css 呈现，实现像素级对齐 github。
///
/// 纯函数命名空间（无状态 enum），符合本 repo functional-core 约定。
package enum MarkdownHTMLRenderer {

    /// GFM markdown → `.markdown-body` 内层 HTML 片段。
    package static func renderHTML(_ markdown: String) -> String {
        renderWithOutline(markdown).html
    }

    /// GFM markdown → (内层 HTML, 标题大纲, 是否含 Mermaid 图, 全部标题锚点, 是否含公式)。每个标题带 GitHub 规则的
    /// `id`；h1–h4 另带 `data-heading-index="N"`，N 与 `outline` 数组下标一致，供大纲项跳转。
    /// `headingAnchors` 是全部标题按出现顺序的锚点，从别的文件链接过来时据此把 `#标题原文` 对到锚点。
    ///
    /// 解析前先做 `MarkdownExtensions.preprocess`（脚注、`:::` 容器、公式）；脚注区排在正文后面。
    /// 公式画成 `.peeky-math` 元素（独立的另带 `.peeky-math-display`），里面是公式原文，由页面里的 KaTeX 排版。
    package static func renderWithOutline(_ markdown: String) -> (html: String, outline: [MarkdownOutlineItem], hasMermaid: Bool, headingAnchors: [String], hasMath: Bool) {
        let extracted = extractFrontmatter(markdown)
        let prepared = MarkdownExtensions.preprocess(extracted.body)
        let document = Document(parsing: prepared.body, options: [.disableSmartOpts])
        let anchors = headingAnchors(in: document)
        let visitor = MarkdownHTMLVisitor(headingAnchors: anchors, footnotes: prepared.footnotes)
        let bodyHTML = document.children.map { visitor.visit($0) }.joined()
        let footnotes = footnoteSection(prepared.footnotes, linkAnchors: Set(anchors))
        return (extracted.html + bodyHTML + footnotes.html, visitor.outline, visitor.hasMermaid || footnotes.hasMermaid, anchors,
                visitor.hasMath || footnotes.hasMath)
    }

    /// 文末的脚注区（GitHub 的结构与 class，样式在 github-markdown.css）：每条脚注的内容按 Markdown 渲染，
    /// 最后一段末尾接上返回各处引用的 ↩（最后一块不是段落时 ↩ 另起一段）。没有脚注时是空串。
    private static func footnoteSection(_ footnotes: [MarkdownExtensions.Footnote], linkAnchors: Set<String>) -> (html: String, hasMermaid: Bool, hasMath: Bool) {
        guard !footnotes.isEmpty else { return ("", false, false) }
        var items = ""
        var hasMermaid = false
        var hasMath = false
        for footnote in footnotes {
            let number = footnote.number
            let backReferences = (1...max(1, footnote.referenceCount)).map { occurrence in
                let label = occurrence == 1 ? "\(number)" : "\(number)-\(occurrence)"
                let mark = occurrence == 1 ? "↩" : "↩<sup>\(occurrence)</sup>"
                return "<a href=\"#fnref-\(label)\" class=\"data-footnote-backref\" aria-label=\"Back to reference \(label)\">\(mark)</a>"
            }.joined(separator: " ")
            let document = Document(parsing: footnote.markdown, options: [.disableSmartOpts])
            let visitor = MarkdownHTMLVisitor(headingAnchors: [], linkAnchors: linkAnchors, footnotes: footnotes)
            let blocks = Array(document.children)
            var content = ""
            if let last = blocks.last as? Paragraph {
                content = blocks.dropLast().map { visitor.visit($0) }.joined()
                    + "<p>\(visitor.inlineContent(of: last)) \(backReferences)</p>"
            } else {
                content = blocks.map { visitor.visit($0) }.joined() + "<p>\(backReferences)</p>"
            }
            hasMermaid = hasMermaid || visitor.hasMermaid
            hasMath = hasMath || visitor.hasMath
            items += "<li id=\"fn-\(number)\">\(content)</li>"
        }
        let html = "<section class=\"footnotes\" data-footnotes><h2 id=\"footnote-label\" class=\"sr-only\">Footnotes</h2><ol>\(items)</ol></section>"
        return (html, hasMermaid, hasMath)
    }

    /// 提示框标题前的图标（GitHub 用的 Octicons，MIT 许可）。
    fileprivate static func alertIcon(_ kind: MarkdownAlert.Kind) -> String {
        let (name, path): (String, String)
        switch kind {
        case .note:
            name = "info"
            path = "M0 8a8 8 0 1 1 16 0A8 8 0 0 1 0 8Zm8-6.5a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13ZM6.5 7.75A.75.75 0 0 1 7.25 7h1a.75.75 0 0 1 .75.75v2.75h.25a.75.75 0 0 1 0 1.5h-2a.75.75 0 0 1 0-1.5h.25v-2h-.25a.75.75 0 0 1-.75-.75ZM8 6a1 1 0 1 1 0-2 1 1 0 0 1 0 2Z"
        case .tip:
            name = "light-bulb"
            path = "M8 1.5c-2.363 0-4 1.69-4 3.75 0 .984.424 1.625.984 2.304l.214.253c.223.264.47.556.673.848.284.411.537.896.621 1.49a.75.75 0 0 1-1.484.211c-.04-.282-.163-.547-.37-.847a8.456 8.456 0 0 0-.542-.68c-.084-.1-.173-.205-.268-.32C3.201 7.75 2.5 6.766 2.5 5.25 2.5 2.31 4.863 0 8 0s5.5 2.31 5.5 5.25c0 1.516-.701 2.5-1.328 3.259-.095.115-.184.22-.268.319-.207.245-.383.453-.541.681-.208.3-.33.565-.37.847a.751.751 0 0 1-1.485-.212c.084-.593.337-1.078.621-1.489.203-.292.45-.584.673-.848.075-.088.147-.173.213-.253.561-.679.985-1.32.985-2.304 0-2.06-1.637-3.75-4-3.75ZM5.75 12h4.5a.75.75 0 0 1 0 1.5h-4.5a.75.75 0 0 1 0-1.5ZM6 15.25a.75.75 0 0 1 .75-.75h2.5a.75.75 0 0 1 0 1.5h-2.5a.75.75 0 0 1-.75-.75Z"
        case .important:
            name = "report"
            path = "M0 1.75C0 .784.784 0 1.75 0h12.5C15.216 0 16 .784 16 1.75v9.5A1.75 1.75 0 0 1 14.25 13H8.06l-2.573 2.573A1.458 1.458 0 0 1 3 14.543V13H1.75A1.75 1.75 0 0 1 0 11.25Zm1.75-.25a.25.25 0 0 0-.25.25v9.5c0 .138.112.25.25.25h2a.75.75 0 0 1 .75.75v2.19l2.72-2.72a.749.749 0 0 1 .53-.22h6.5a.25.25 0 0 0 .25-.25v-9.5a.25.25 0 0 0-.25-.25Zm7 2.25v2.5a.75.75 0 0 1-1.5 0v-2.5a.75.75 0 0 1 1.5 0ZM9 9a1 1 0 1 1-2 0 1 1 0 0 1 2 0Z"
        case .warning:
            name = "alert"
            path = "M6.457 1.047c.659-1.234 2.427-1.234 3.086 0l6.082 11.378A1.75 1.75 0 0 1 14.082 15H1.918a1.75 1.75 0 0 1-1.543-2.575Zm1.763.707a.25.25 0 0 0-.44 0L1.698 13.132a.25.25 0 0 0 .22.368h12.164a.25.25 0 0 0 .22-.368Zm.53 3.996v2.5a.75.75 0 0 1-1.5 0v-2.5a.75.75 0 0 1 1.5 0ZM9 11a1 1 0 1 1-2 0 1 1 0 0 1 2 0Z"
        case .caution:
            name = "stop"
            path = "M4.47.22A.749.749 0 0 1 5 0h6c.199 0 .389.079.53.22l4.25 4.25c.141.14.22.331.22.53v6a.749.749 0 0 1-.22.53l-4.25 4.25A.749.749 0 0 1 11 16H5a.749.749 0 0 1-.53-.22L.22 11.53A.749.749 0 0 1 0 11V5c0-.199.079-.389.22-.53Zm.84 1.28L1.5 5.31v5.38l3.81 3.81h5.38l3.81-3.81V5.31L10.69 1.5ZM8 4a.75.75 0 0 1 .75.75v3.5a.75.75 0 0 1-1.5 0v-3.5A.75.75 0 0 1 8 4Zm0 8a1 1 0 1 1 0-2 1 1 0 0 1 0 2Z"
        }
        return "<svg class=\"octicon octicon-\(name) mr-2\" viewBox=\"0 0 16 16\" version=\"1.1\" width=\"16\" height=\"16\" aria-hidden=\"true\"><path d=\"\(path)\"></path></svg>"
    }

    /// 文档里每个标题（任意级别、含引用与列表里的）按出现顺序的 GitHub 锚点。
    package static func headingAnchors(in document: Document) -> [String] {
        var generator = GitHubSlug.Generator()
        var anchors: [String] = []
        func walk(_ markup: Markup) {
            if let heading = markup as? Heading {
                anchors.append(generator.next(for: MarkdownRenderer.anchorText(of: heading)))
                return
            }
            for child in markup.children { walk(child) }
        }
        walk(document)
        return anchors
    }

    /// `file://` 写法的图片地址改成路径（仍带百分号编码），交给文档基准地址解析；其余原样。
    package static func imageSource(_ source: String) -> String {
        guard source.lowercased().hasPrefix("file://"), let url = URL(string: source), url.isFileURL else { return source }
        return url.absoluteURL.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? source
    }

    /// 顶部 YAML frontmatter (`---\n…\n---`) 剥离：命中则解析为 `key → 值` 序列
    /// （scalar / 缩进 `- item` 列表）并渲染为 `<dl class="peeky-frontmatter">`；
    /// 剩余 markdown 作为 body。行级 tokenize，不做完整 YAML 解析，容忍未加引号
    /// value 中的裸引号（agent md 常见写法）。仅当首行严格顶格 `---` 且能找到闭合
    /// `---` 时生效；其它情况返回空 HTML 与原文。
    package static func extractFrontmatter(_ markdown: String) -> (html: String, body: String) {
        let lines = markdown.components(separatedBy: "\n")
        guard let first = lines.first, isFrontmatterFence(first) else {
            return ("", markdown)
        }
        var closing: Int?
        for index in 1..<lines.count where isFrontmatterFence(lines[index]) {
            closing = index
            break
        }
        guard let closingIndex = closing else { return ("", markdown) }

        let frontmatterLines = lines[1..<closingIndex].map { stripCR($0) }
        let pairs = parseFrontmatterPairs(frontmatterLines)
        let html = renderFrontmatterHTML(pairs)
        let restJoined = lines[(closingIndex + 1)...].joined(separator: "\n")
        let body = String(restJoined.drop { $0 == "\n" })
        return (html, body)
    }

    fileprivate struct FrontmatterPair {
        let key: String
        let inlineValue: String
        let blockLines: [String]
    }

    /// 顶级 key 一行一开：无前导缩进、`key:` 前段为合法 key 名的行起新 pair；其余
    /// 行（含空行、缩进 `- item`、缩进 `nested:` 等）作为原文续行归入当前 pair 的
    /// blockLines。不做嵌套结构还原——嵌套 block 交给渲染层按原文分色展示。
    private static func parseFrontmatterPairs(_ lines: [String]) -> [FrontmatterPair] {
        var pairs: [FrontmatterPair] = []
        var currentKey: String?
        var currentInline: String = ""
        var currentBlock: [String] = []

        func flush() {
            guard let key = currentKey else { return }
            var trimmed = currentBlock
            while let last = trimmed.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
                trimmed.removeLast()
            }
            pairs.append(FrontmatterPair(key: key, inlineValue: currentInline, blockLines: trimmed))
            currentKey = nil
            currentInline = ""
            currentBlock = []
        }

        for line in lines {
            if !line.hasPrefix(" "), !line.hasPrefix("\t"),
               let colonIdx = line.firstIndex(of: ":"),
               isValidFrontmatterKey(String(line[..<colonIdx]).trimmingCharacters(in: .whitespaces)) {
                flush()
                currentKey = String(line[..<colonIdx]).trimmingCharacters(in: .whitespaces)
                currentInline = String(line[line.index(after: colonIdx)...])
                    .trimmingCharacters(in: .whitespaces)
                continue
            }
            if currentKey != nil {
                currentBlock.append(line)
            }
        }
        flush()
        return pairs
    }

    private static func isValidFrontmatterKey(_ key: String) -> Bool {
        guard let first = key.first else { return false }
        guard first.isLetter || first == "_" else { return false }
        return key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
    }

    private static func renderFrontmatterHTML(_ pairs: [FrontmatterPair]) -> String {
        guard !pairs.isEmpty else { return "" }
        let rows = pairs.map { pair -> String in
            let key = "<dt class=\"peeky-fm-key\">\(escapeText(pair.key))</dt>"
            if pair.blockLines.isEmpty {
                let value = pair.inlineValue.isEmpty ? "" : escapeText(pair.inlineValue)
                return key + "<dd class=\"peeky-fm-value\">\(value)</dd>"
            }
            var lines: [String] = []
            if !pair.inlineValue.isEmpty {
                lines.append("<span class=\"peeky-fm-value-scalar\">\(escapeText(pair.inlineValue))</span>")
            }
            lines.append(contentsOf: pair.blockLines.map(highlightYAMLLine))
            let body = lines.joined(separator: "\n")
            return key + "<dd class=\"peeky-fm-value peeky-fm-value-block\"><pre class=\"peeky-fm-block\">\(body)</pre></dd>"
        }.joined()
        return "<dl class=\"peeky-frontmatter\">\(rows)</dl>"
    }

    /// 行级 YAML 分色：拆出可选的前导缩进、可选的 `- ` list dash、可选的
    /// `nested-key:`（合法 key 名 + 冒号 + 一个空格），剩余作为 scalar value。
    /// 不解析引号/嵌套结构——只按词法 token 上色，让原文缩进与结构保持可读。
    private static func highlightYAMLLine(_ rawLine: String) -> String {
        let line = stripCR(rawLine)
        if line.isEmpty { return "" }

        var cursor = line.startIndex
        var output = ""

        while cursor < line.endIndex, line[cursor] == " " || line[cursor] == "\t" {
            cursor = line.index(after: cursor)
        }
        if cursor > line.startIndex {
            output += "<span class=\"peeky-fm-indent\">\(escapeText(String(line[line.startIndex..<cursor])))</span>"
        }

        let afterIndent = line[cursor...]
        if afterIndent.hasPrefix("- ") {
            output += "<span class=\"peeky-fm-dash\">- </span>"
            cursor = line.index(cursor, offsetBy: 2)
        }

        let rest = String(line[cursor...])
        if !rest.isEmpty, let colonIdx = rest.firstIndex(of: ":") {
            let keyPart = String(rest[..<colonIdx])
            let keyTrimmed = keyPart.trimmingCharacters(in: .whitespaces)
            if isValidFrontmatterKey(keyTrimmed) {
                output += "<span class=\"peeky-fm-nested-key\">\(escapeText(keyPart))</span>"
                output += "<span class=\"peeky-fm-colon\">:</span>"
                var afterColon = String(rest[rest.index(after: colonIdx)...])
                if afterColon.hasPrefix(" ") {
                    output += " "
                    afterColon = String(afterColon.dropFirst())
                }
                if !afterColon.isEmpty {
                    output += "<span class=\"peeky-fm-value-scalar\">\(escapeText(afterColon))</span>"
                }
                return output
            }
        }

        if !rest.isEmpty {
            output += "<span class=\"peeky-fm-value-scalar\">\(escapeText(rest))</span>"
        }
        return output
    }

    private static func isFrontmatterFence(_ line: String) -> Bool {
        stripCR(line) == "---"
    }

    private static func stripCR(_ line: String) -> String {
        line.hasSuffix("\r") ? String(line.dropLast()) : line
    }

    /// 组装完整 HTML 文档：内嵌 css + 包装样式 + `.markdown-body` 容器 + 极简滚动 JS。
    ///
    /// `rendersDiagrams` 为 true 时加上画 Mermaid 图的函数 `peekyRenderDiagrams`：mermaid.js 本身
    /// 由 WebView 以注入脚本加载（不经 HTML 解析，库里的 `<!--` 之类不会截断页面），加载后调用
    /// 这个函数。`peekyDiagramsReady` 在图全部画完后兑现（不画图时一开始就兑现），跳到标题与
    /// 恢复滚动位置都排在它后面，免得图把内容撑高后位置跑偏。
    ///
    /// `mathCSS` 是 KaTeX 的样式（`KaTeXBundle`），排公式时带上；KaTeX 本身同样由 WebView 以注入脚本加载。
    package static func documentHTML(bodyHTML: String, css: String, rendersDiagrams: Bool = false, mathCSS: String? = nil) -> String {
        let script = pageScript(rendersDiagrams: rendersDiagrams)
        return """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="\(contentSecurityPolicy(script: script))">
        <style>\(css)</style>
        <style>
        html,body{margin:0}
        body{background-color:#ffffff}
        @media (prefers-color-scheme: dark){body{background-color:#0d1117}}
        .markdown-body{box-sizing:border-box;max-width:980px;margin:0 auto;padding:32px 24px}
        .markdown-body img{max-width:100%}
        .markdown-body .sr-only{position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0}
        .markdown-body .markdown-alert .markdown-alert-title .octicon{margin-right:8px}
        .markdown-body .peeky-frontmatter{display:grid;grid-template-columns:max-content minmax(0,1fr);gap:6px 16px;padding:12px 16px;margin:0 0 16px;background-color:#f6f8fa;border:1px solid #d0d7de;border-radius:6px;font-family:ui-monospace,SFMono-Regular,"SF Mono",Menlo,Consolas,monospace;font-size:85%;line-height:1.5}
        .markdown-body .peeky-frontmatter dt.peeky-fm-key,
        .markdown-body .peeky-frontmatter .peeky-fm-nested-key{color:#953800;font-weight:600}
        .markdown-body .peeky-frontmatter dt.peeky-fm-key{margin:0;min-width:0}
        .markdown-body .peeky-frontmatter dd.peeky-fm-value{color:#0a3069;margin:0;min-width:0;white-space:pre-wrap;word-break:break-word;overflow-wrap:anywhere}
        .markdown-body .peeky-frontmatter dd.peeky-fm-value-block{white-space:normal;word-break:normal;overflow-wrap:normal}
        .markdown-body .peeky-frontmatter pre.peeky-fm-block{margin:0;padding:0;background:transparent;border:0;border-radius:0;max-width:100%;white-space:pre-wrap;word-break:break-word;overflow-wrap:anywhere;font:inherit;color:inherit;line-height:inherit}
        .markdown-body .peeky-frontmatter .peeky-fm-value-scalar{color:#0a3069}
        .markdown-body .peeky-frontmatter .peeky-fm-colon,
        .markdown-body .peeky-frontmatter .peeky-fm-dash{color:#6e7781}
        .markdown-body .peeky-frontmatter .peeky-fm-indent{color:transparent}
        @media (prefers-color-scheme: dark){
          .markdown-body .peeky-frontmatter{background-color:#161b22;border-color:#30363d}
          .markdown-body .peeky-frontmatter dt.peeky-fm-key,
          .markdown-body .peeky-frontmatter .peeky-fm-nested-key{color:#ffa657}
          .markdown-body .peeky-frontmatter dd.peeky-fm-value,
          .markdown-body .peeky-frontmatter .peeky-fm-value-scalar{color:#a5d6ff}
          .markdown-body .peeky-frontmatter .peeky-fm-colon,
          .markdown-body .peeky-frontmatter .peeky-fm-dash{color:#8b949e}
        }
        \(rendersDiagrams ? diagramStyle : "")
        \(mathCSS == nil ? "" : mathStyle)
        </style>
        \(mathCSS.map { "<style>\($0)</style>" } ?? "")
        </head>
        <body><article class="markdown-body">\(bodyHTML)</article></body>
        <script>\(script)</script>
        </html>
        """
    }

    /// 页面自己的脚本：图画完的 Promise、按大纲序号与按锚点滚动、恢复滚动位置（画图时再加画图函数）。
    private static func pageScript(rendersDiagrams: Bool) -> String {
        """
        \(rendersDiagrams ? diagramScript : "window.peekyDiagramsReady=Promise.resolve();")
        function scrollToHeading(n){window.peekyDiagramsReady.then(function(){var e=document.querySelector('[data-heading-index="'+n+'"]');if(e)e.scrollIntoView();});}
        function scrollToAnchor(id){window.peekyDiagramsReady.then(function(){var e=document.getElementById(id)||document.getElementById(id.toLowerCase())||document.getElementsByName(id)[0];if(e)e.scrollIntoView();});}
        function peekyScrollTo(y){window.peekyDiagramsReady.then(function(){window.scrollTo(0,y);});}
        """
    }

    /// 内容安全策略：脚本只放行页面自己的那一段（按内容哈希），文档里写的 `<script>` 与 `onerror=` 之类的属性
    /// 不执行——app 的 `peeky-file:` 处理器能读本机图片，不能让文档里的脚本借它读文件。app 注入的脚本
    /// （选区、查找、mermaid.js）不受页面策略限制。图片可来自本机、data: 与网络；样式允许内联（Mermaid 的 SVG 需要）。
    private static func contentSecurityPolicy(script: String) -> String {
        let hash = Data(SHA256.hash(data: Data(script.utf8))).base64EncodedString()
        return [
            "default-src 'none'",
            "img-src \(MarkdownLinkPolicy.documentScheme): data: https: http:",
            "media-src https: http:",
            "style-src 'unsafe-inline'",
            "font-src data:",
            "script-src 'sha256-\(hash)'",
            "base-uri 'none'",
            "form-action 'none'",
        ].joined(separator: "; ")
    }

    /// 公式的样式：过宽的独立公式横向滚动，不撑破页面。
    private static let mathStyle = """
        .markdown-body .katex-display{overflow-x:auto;overflow-y:hidden;padding:2px 0}
        """

    /// Mermaid 图的样式：画好后藏起源码，图居中、过宽时横向滚动；画不出来时源码下面一行红字说明原因。
    private static let diagramStyle = """
        .markdown-body .peeky-mermaid-rendered>pre{display:none}
        .markdown-body .peeky-mermaid-diagram{margin:0 0 16px;text-align:center;overflow-x:auto}
        .markdown-body .peeky-mermaid-error{margin:-8px 0 16px;font-size:85%;color:#d1242f}
        @media (prefers-color-scheme: dark){.markdown-body .peeky-mermaid-error{color:#f85149}}
        """

    /// 逐个 `.peeky-mermaid` 容器取源码画图：成功时把 SVG 插在源码前面并藏起源码，失败时留着源码、
    /// 追加一行错误首行。配色跟随系统明暗（`MermaidDiagram.initializeOptionsJSON`），明暗切换时全部重画。
    private static let diagramScript = """
        (function(){
        var markReady;
        window.peekyDiagramsReady=new Promise(function(resolve){markReady=resolve;});
        var darkScheme=window.matchMedia('(prefers-color-scheme: dark)');
        var counter=0;
        async function renderAll(){
          mermaid.initialize(darkScheme.matches?\(MermaidDiagram.initializeOptionsJSON(appearance: .dark)):\(MermaidDiagram.initializeOptionsJSON(appearance: .light)));
          for(const block of document.querySelectorAll('.peeky-mermaid')){
            const code=block.querySelector('pre code');
            if(!code)continue;
            block.querySelectorAll('.peeky-mermaid-diagram,.peeky-mermaid-error').forEach(function(e){e.remove();});
            block.classList.remove('peeky-mermaid-rendered');
            const id='peeky-mermaid-'+(counter++);
            try{
              const result=await mermaid.render(id,code.textContent);
              const diagram=document.createElement('div');
              diagram.className='peeky-mermaid-diagram';
              diagram.innerHTML=result.svg;
              block.insertBefore(diagram,block.firstChild);
              block.classList.add('peeky-mermaid-rendered');
            }catch(error){
              [id,'d'+id].forEach(function(leftover){var e=document.getElementById(leftover);if(e)e.remove();});
              const note=document.createElement('p');
              note.className='peeky-mermaid-error';
              note.textContent='Mermaid 图画不出来：'+String((error&&error.message)||error).split('\\n')[0].replace(/:\\s*$/,'');
              block.appendChild(note);
            }
          }
        }
        window.peekyRenderDiagrams=function(){
          renderAll().finally(function(){markReady();});
          darkScheme.addEventListener('change',function(){renderAll();});
        };
        })();
        """

    /// 从 PeekyCore 资源包读 github-markdown.css（寻径见 `CoreResources`）；
    /// 找不到返回空串（样式降级不崩）。
    public static func loadGithubMarkdownCSS() -> String {
        guard let cssURL = CoreResources.url(forResource: "github-markdown", withExtension: "css") else { return "" }
        return (try? String(contentsOf: cssURL, encoding: .utf8)) ?? ""
    }

    // MARK: - Escaping

    /// 文本节点转义：`&` 先转、再 `<`、`>`。不涉及属性值的引号转义。
    fileprivate static func escapeText(_ text: String) -> String {
        var escaped = text.replacingOccurrences(of: "&", with: "&amp;")
        escaped = escaped.replacingOccurrences(of: "<", with: "&lt;")
        escaped = escaped.replacingOccurrences(of: ">", with: "&gt;")
        return escaped
    }

    /// 属性值转义（href/src/alt）：在文本转义基础上再转 `"`。
    fileprivate static func escapeAttribute(_ text: String) -> String {
        var escaped = escapeText(text)
        escaped = escaped.replacingOccurrences(of: "\"", with: "&quot;")
        return escaped
    }

    // MARK: - Shared helpers

    /// 递归拉平元素的可读文本内容，丢弃 Markdown 语法标记（反引号、强调星号、
    /// 链接方括号/URL），供标题大纲标题与图片 alt 文本使用。
    fileprivate static func plainText(of markup: Markup) -> String {
        if let text = markup as? Text {
            return MarkdownInline.displayText(text.string)
        }
        if let inlineCode = markup as? InlineCode {
            return inlineCode.code
        }
        if markup is SoftBreak {
            return " "
        }
        if markup is LineBreak {
            return " "
        }
        if let html = markup as? InlineHTML {
            return html.rawHTML
        }

        var combined = ""
        for child in markup.children {
            combined += plainText(of: child)
        }
        return combined
    }
}

/// Single-pass `MarkupVisitor` that returns each node's HTML representation
/// as a `String`, built bottom-up from inline leaves to the document root.
private final class MarkdownHTMLVisitor: MarkupVisitor {
    typealias Result = String

    private(set) var outline: [MarkdownOutlineItem] = []
    private(set) var hasMermaid = false
    private(set) var hasMath = false
    /// 文档里每个标题按出现顺序的锚点（`MarkdownHTMLRenderer.headingAnchors`）
    private let headingAnchors: [String]
    /// 文内 `#…` 链接对得上的锚点（脚注区的访问者拿正文的锚点）
    private let anchorSet: Set<String>
    /// 预处理抽出的脚注（原样输出的块里还原记号时查标签）
    private let footnotes: [MarkdownExtensions.Footnote]
    private var headingOrdinal = 0
    private var linkDepth = 0

    init(headingAnchors: [String], linkAnchors: Set<String>? = nil, footnotes: [MarkdownExtensions.Footnote] = []) {
        self.headingAnchors = headingAnchors
        self.anchorSet = linkAnchors ?? Set(headingAnchors)
        self.footnotes = footnotes
    }

    /// 原样输出的内容（缩进代码块、HTML）里的预处理记号还原成原文。
    private func restored(_ text: String) -> String {
        MarkdownExtensions.restoringTokens(text, footnotes: footnotes)
    }

    /// `MarkupVisitor.visit(_:)`'s default protocol-extension implementation
    /// is declared `mutating`, which would force every call site (including
    /// internal recursive calls on `self`) to treat this reference type as
    /// if it needed `var`-style mutation. Overriding it directly as a plain
    /// instance method lets a `let`-bound visitor recurse through its own
    /// reference without fighting Swift's mutating-witness dispatch.
    func visit(_ markup: Markup) -> String {
        var this = self
        return markup.accept(&this)
    }

    func defaultVisit(_ markup: Markup) -> String {
        markup.children.map { visit($0) }.joined()
    }

    // MARK: - Block elements

    func visitParagraph(_ paragraph: Paragraph) -> String {
        "<p>\(inlineHTML(paragraph))</p>"
    }

    /// 标题：`id` 是 GitHub 锚点；h1–h4 另带 `data-heading-index`（与 `outline` 下标一致，供大纲跳转）。
    func visitHeading(_ heading: Heading) -> String {
        let inner = inlineHTML(heading)
        let tag = "h\(heading.level)"
        let anchor = headingOrdinal < headingAnchors.count ? headingAnchors[headingOrdinal] : ""
        headingOrdinal += 1
        let idAttribute = " id=\"\(MarkdownHTMLRenderer.escapeAttribute(anchor))\""

        guard heading.level <= 4 else {
            return "<\(tag)\(idAttribute)>\(inner)</\(tag)>"
        }

        let index = outline.count
        outline.append(
            MarkdownOutlineItem(
                level: heading.level,
                title: MarkdownHTMLRenderer.plainText(of: heading),
                sourceLine: heading.range?.lowerBound.line ?? 0
            )
        )

        return "<\(tag)\(idAttribute) data-heading-index=\"\(index)\">\(inner)</\(tag)>"
    }

    func visitBlockQuote(_ blockQuote: BlockQuote) -> String {
        if let alert = alertHTML(blockQuote) { return alert }
        let inner = blockQuote.children.map { visit($0) }.joined()
        return "<blockquote>\(inner)</blockquote>"
    }

    /// 第一行是 `[!NOTE]` 这类记号的引用块画成 GitHub 的提示框：图标加标题一行（取第一行的纯文字），
    /// 记号行之后的内容照常渲染。不是提示框时 nil。
    private func alertHTML(_ blockQuote: BlockQuote) -> String? {
        guard let first = blockQuote.child(at: 0) as? Paragraph else { return nil }
        let inlines = Array(first.inlineChildren)
        let lineEnd = inlines.firstIndex { $0 is SoftBreak || $0 is LineBreak } ?? inlines.count
        let firstLine = inlines[..<lineEnd].map { MarkdownHTMLRenderer.plainText(of: $0) }.joined()
        guard let marker = MarkdownAlert.marker(firstLine) else { return nil }
        var body = ""
        let rest = inlines.dropFirst(lineEnd + 1)
        if !rest.isEmpty {
            body += "<p>\(rest.map { visit($0) }.joined())</p>"
        }
        body += blockQuote.children.dropFirst().map { visit($0) }.joined()
        let title = MarkdownHTMLRenderer.escapeText(marker.title)
        return "<div class=\"markdown-alert markdown-alert-\(marker.kind.rawValue)\"><p class=\"markdown-alert-title\">\(MarkdownHTMLRenderer.alertIcon(marker.kind))\(title)</p>\(body)</div>"
    }

    func visitCodeBlock(_ codeBlock: CodeBlock) -> String {
        var code = restored(codeBlock.code)
        if code.hasSuffix("\n") {
            code.removeLast()
        }
        let escaped = MarkdownHTMLRenderer.escapeText(code)
        if codeBlock.language?.lowercased() == "math" {
            hasMath = true
            return "<div class=\"peeky-math peeky-math-display\">\(escaped)</div>"
        }
        if MermaidDiagram.isDiagram(language: codeBlock.language) {
            hasMermaid = true
            return "<div class=\"peeky-mermaid\"><pre><code class=\"language-mermaid\">\(escaped)</code></pre></div>"
        }
        if let language = codeBlock.language, !language.isEmpty {
            return "<pre><code class=\"language-\(language)\">\(escaped)</code></pre>"
        }
        return "<pre><code>\(escaped)</code></pre>"
    }

    func visitHTMLBlock(_ html: HTMLBlock) -> String {
        restored(html.rawHTML)
    }

    func visitThematicBreak(_ thematicBreak: ThematicBreak) -> String {
        "<hr>"
    }

    func visitOrderedList(_ orderedList: OrderedList) -> String {
        let items: String = orderedList.listItems.map { self.visit($0) }.joined()
        let taskClass = orderedList.listItems.contains { $0.checkbox != nil } ? " class=\"contains-task-list\"" : ""
        if orderedList.startIndex != 1 {
            return "<ol\(taskClass) start=\"\(orderedList.startIndex)\">\(items)</ol>"
        }
        return "<ol\(taskClass)>\(items)</ol>"
    }

    func visitUnorderedList(_ unorderedList: UnorderedList) -> String {
        let items: String = unorderedList.listItems.map { self.visit($0) }.joined()
        // contains-task-list：github-markdown-css 据此调整任务列表的列表内边距。
        let taskClass = unorderedList.listItems.contains { $0.checkbox != nil } ? " class=\"contains-task-list\"" : ""
        return "<ul\(taskClass)>\(items)</ul>"
    }

    /// 普通列表项用无属性 `<li>`；段落子块不额外包 `<p>`（内容直接内联拼接），
    /// 嵌套块（子列表/引用/代码块等）按其自身块级渲染规则递归展开。
    func visitListItem(_ listItem: ListItem) -> String {
        var content = ""
        for child in listItem.children {
            if let paragraph = child as? Paragraph {
                content += inlineHTML(paragraph)
            } else {
                content += visit(child)
            }
        }

        if let checkbox = listItem.checkbox {
            let checkedAttribute = checkbox == .checked ? " checked" : ""
            // task-list-item-checkbox：github-markdown-css 用它给勾选框加负左边距、
            // 拉进列表左内边距，使内容与普通列表项左缘对齐（否则勾选框内联挤右）。
            return "<li class=\"task-list-item\"><input type=\"checkbox\"\(checkedAttribute) disabled class=\"task-list-item-checkbox\"> \(content)</li>"
        }

        return "<li>\(content)</li>"
    }

    func visitTable(_ table: Table) -> String {
        let columnCount = table.maxColumnCount
        guard columnCount > 0 else { return "" }

        let rawAlignments = table.columnAlignments
        let alignments: [Table.ColumnAlignment?] = (0..<columnCount).map { index in
            index < rawAlignments.count ? rawAlignments[index] : nil
        }

        let headCells = Array(table.head.cells)
        var headRow = "<tr>"
        for index in 0..<columnCount {
            let content = index < headCells.count ? inlineHTML(headCells[index]) : ""
            headRow += "<th\(alignmentAttribute(alignments[index]))>\(content)</th>"
        }
        headRow += "</tr>"

        var bodyRows = ""
        for row in table.body.rows {
            let cells = Array(row.cells)
            var rowHTML = "<tr>"
            for index in 0..<columnCount {
                let content = index < cells.count ? inlineHTML(cells[index]) : ""
                rowHTML += "<td\(alignmentAttribute(alignments[index]))>\(content)</td>"
            }
            rowHTML += "</tr>"
            bodyRows += rowHTML
        }

        return "<table><thead>\(headRow)</thead><tbody>\(bodyRows)</tbody></table>"
    }

    // MARK: - Inline elements

    /// 文字按 `MarkdownInline` 切段：脚注引用是上标编号（链接文字里的只留编号），`[[ ]]`、裸网址是链接，
    /// `![[图片]]` 是图片，emoji 短码换成 emoji，公式是 `.peeky-math` 元素。
    func visitText(_ text: Text) -> String {
        MarkdownInline.segments(text.string, linksAllowed: linkDepth == 0).map { segment in
            switch segment {
            case let .text(text):
                return MarkdownHTMLRenderer.escapeText(text)
            case let .footnoteReference(number, occurrence):
                guard linkDepth == 0 else { return "<sup>\(number)</sup>" }
                let id = occurrence == 1 ? "fnref-\(number)" : "fnref-\(number)-\(occurrence)"
                return "<sup><a href=\"#fn-\(number)\" id=\"\(id)\" data-footnote-ref aria-describedby=\"footnote-label\">\(number)</a></sup>"
            case let .link(destination, text):
                return "<a href=\"\(MarkdownHTMLRenderer.escapeAttribute(inPageHref(destination)))\">\(MarkdownHTMLRenderer.escapeText(text))</a>"
            case let .image(source, alt):
                return "<img src=\"\(MarkdownHTMLRenderer.escapeAttribute(source))\" alt=\"\(MarkdownHTMLRenderer.escapeAttribute(alt))\">"
            case let .math(tex, display):
                hasMath = true
                let classes = display ? "peeky-math peeky-math-display" : "peeky-math"
                return "<span class=\"\(classes)\">\(MarkdownHTMLRenderer.escapeText(tex))</span>"
            }
        }.joined()
    }

    /// 文内 `#…` 地址改成对上的标题锚点；对不上或不是文内地址时原样。
    private func inPageHref(_ destination: String) -> String {
        guard destination.hasPrefix("#"),
              let anchor = GitHubSlug.resolve(String(destination.dropFirst()), among: anchorSet)
        else { return destination }
        return "#" + anchor
    }

    func visitSoftBreak(_ softBreak: SoftBreak) -> String {
        "\n"
    }

    func visitLineBreak(_ lineBreak: LineBreak) -> String {
        "<br>"
    }

    func visitInlineHTML(_ inlineHTML: InlineHTML) -> String {
        restored(inlineHTML.rawHTML)
    }

    func visitInlineCode(_ inlineCode: InlineCode) -> String {
        "<code>\(MarkdownHTMLRenderer.escapeText(inlineCode.code))</code>"
    }

    func visitEmphasis(_ emphasis: Emphasis) -> String {
        "<em>\(inlineHTML(emphasis))</em>"
    }

    func visitStrong(_ strong: Strong) -> String {
        "<strong>\(inlineHTML(strong))</strong>"
    }

    func visitStrikethrough(_ strikethrough: Strikethrough) -> String {
        "<del>\(inlineHTML(strikethrough))</del>"
    }

    func visitLink(_ link: Link) -> String {
        guard let destination = link.destination, !destination.isEmpty else {
            return inlineHTML(link)
        }

        linkDepth += 1
        let inner = inlineHTML(link)
        linkDepth -= 1

        return "<a href=\"\(MarkdownHTMLRenderer.escapeAttribute(inPageHref(destination)))\">\(inner)</a>"
    }

    func visitImage(_ image: Image) -> String {
        let alt = MarkdownHTMLRenderer.plainText(of: image)
        let source = MarkdownHTMLRenderer.imageSource(image.source ?? "")
        return "<img src=\"\(MarkdownHTMLRenderer.escapeAttribute(source))\" alt=\"\(MarkdownHTMLRenderer.escapeAttribute(alt))\">"
    }

    // MARK: - Shared helpers

    private func inlineHTML<Container: InlineContainer>(_ container: Container) -> String {
        container.inlineChildren.map { self.visit($0) }.joined()
    }

    /// 段落的行内内容（不带 `<p>`），脚注区接 ↩ 用。
    func inlineContent(of paragraph: Paragraph) -> String {
        inlineHTML(paragraph)
    }

    private func alignmentAttribute(_ alignment: Table.ColumnAlignment?) -> String {
        guard let alignment else { return "" }
        switch alignment {
        case .left: return " align=\"left\""
        case .center: return " align=\"center\""
        case .right: return " align=\"right\""
        @unknown default: return ""
        }
    }
}
