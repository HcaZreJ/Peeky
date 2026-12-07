import Foundation
import Markdown
import PeekyCore

/// Markdown 的终端配色，取 github-markdown.css（Primer）的值，与 app 的 Markdown 预览同源。
package struct MarkdownTheme: Equatable, Sendable {
    package var appearance: PeekyPalette.Appearance
    /// 代码块是否按 shiki 结果上色：高亮服务只有 Dark Modern 一套配色，浅色下不上色（与 app 一致）
    package var highlightsCode: Bool
    package var link: TerminalColor
    package var muted: TerminalColor
    package var border: TerminalColor
    package var headingAccent: TerminalColor
    package var headingBar: TerminalColor
    /// 一级标题画成图时的文字色（github-markdown.css 的 `--fgColor-default`）；终端里的字用终端默认前景色
    package var headingText: TerminalColor
    package var quoteBar: TerminalColor
    package var codeBlockBackground: TerminalColor
    package var inlineCodeBackground: TerminalColor
    /// 提示框五种各自的颜色（GitHub 的 accent / success / done / attention / danger 前景色）
    package var alertColors: [MarkdownAlert.Kind: TerminalColor] = [:]

    package static let dark = MarkdownTheme(
        appearance: .dark,
        highlightsCode: true,
        link: .rgb(0x44, 0x93, 0xF8),
        muted: .rgb(0x91, 0x98, 0xA1),
        border: .rgb(0x3D, 0x44, 0x4D),
        headingAccent: .rgb(0x44, 0x93, 0xF8),
        headingBar: .rgb(0x1C, 0x2B, 0x41),
        headingText: .rgb(0xF0, 0xF6, 0xFC),
        quoteBar: .rgb(0x3D, 0x44, 0x4D),
        codeBlockBackground: .rgb(0x15, 0x1B, 0x23),
        inlineCodeBackground: .rgb(0x2D, 0x33, 0x3B),
        alertColors: [
            .note: .rgb(0x44, 0x93, 0xF8), .tip: .rgb(0x3F, 0xB9, 0x50), .important: .rgb(0xAB, 0x7D, 0xF8),
            .warning: .rgb(0xD2, 0x99, 0x22), .caution: .rgb(0xF8, 0x51, 0x49),
        ]
    )

    package static let light = MarkdownTheme(
        appearance: .light,
        highlightsCode: false,
        link: .rgb(0x09, 0x69, 0xDA),
        muted: .rgb(0x59, 0x63, 0x6E),
        border: .rgb(0xD1, 0xD9, 0xE0),
        headingAccent: .rgb(0x09, 0x69, 0xDA),
        headingBar: .rgb(0xDD, 0xF4, 0xFF),
        headingText: .rgb(0x1F, 0x23, 0x28),
        quoteBar: .rgb(0xD1, 0xD9, 0xE0),
        codeBlockBackground: .rgb(0xF6, 0xF8, 0xFA),
        inlineCodeBackground: .rgb(0xEF, 0xF1, 0xF3),
        alertColors: [
            .note: .rgb(0x09, 0x69, 0xDA), .tip: .rgb(0x1A, 0x7F, 0x37), .important: .rgb(0x82, 0x50, 0xDF),
            .warning: .rgb(0x9A, 0x67, 0x00), .caution: .rgb(0xD1, 0x24, 0x2F),
        ]
    )
}

/// 一行的底色铺法：从第 `column` 列起铺到正文右边界（`toEdge` 时铺到整行最右）。
package struct RowFill: Equatable, Sendable {
    package var column: Int
    package var style: CellStyle
    package var toEdge: Bool
}

/// 排好的一屏行。`spans` 从第 0 列起（含左边距）。
package struct MarkdownRow: Equatable, Sendable {
    package var spans: [StyledSpan]
    /// 来源于源文件的第几行（0 起算）
    package var sourceLine: Int
    package var fill: RowFill?
    /// 标题锚点（GitHub 规则的 slug）或脚注锚点（`fn-1`），供文档内 `#…` 链接跳转
    package var anchor: String?
    /// 这一行里各处脚注引用的锚点（`fnref-1`、同一脚注第二处是 `fnref-1-2`），供脚注的返回链接跳回来
    package var footnoteAnchors: [String] = []
    /// 这一行里链接的原始地址，按出现顺序
    package var links: [String]
    /// 是上一行的软换行续行时，复制时用它接回上一行（折行处去掉了空格时是 " "）；新的一行为 nil
    package var joinsPrevious: String?
    /// 放大标题（kitty OSC 66）的上半行或下半行；上半行的 `spans` 是不放大时的样子
    package var scaledHeading: ScaledHeading?
    /// 这一行是一张图（Unicode 占位符）的一部分：图要先传给终端才显示得出来
    package var image: TerminalImage?
}

/// 画好的一张 Mermaid 图：PNG 路径与像素尺寸（画不出来的是 `PixelSize.unreadable`）。
package struct MermaidImage: Equatable, Sendable {
    package var path: String
    package var size: PixelSize

    package init(path: String, size: PixelSize) {
        self.path = path
        self.size = size
    }
}

/// 文档里要画成图的一个 mermaid 代码块或独立公式：`key` 由种类、明暗与源码决定，同一份源码换了明暗要另画一张。
package struct MarkdownDiagramSource: Equatable, Sendable {
    package enum Kind: Equatable, Sendable {
        case mermaid
        case math
    }

    package var key: String
    package var code: String
    package var appearance: PeekyPalette.Appearance
    package var kind: Kind

    package init(key: String, code: String, appearance: PeekyPalette.Appearance, kind: Kind = .mermaid) {
        self.key = key
        self.code = code
        self.appearance = appearance
        self.kind = kind
    }

    /// 「明暗 + 源码」的 FNV-1a 64 位散列（16 位十六进制），也用作 PNG 文件名。公式另带种类，
    /// 与同样源码的 Mermaid 图分开（Mermaid 图的键不变）。
    package static func key(code: String, appearance: PeekyPalette.Appearance, kind: Kind = .mermaid) -> String {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        let prefix = kind == .math ? "math|" : ""
        for byte in "\(prefix)\(appearance == .dark ? "dark" : "light")|\(code)".utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return String(format: "%016llx", hash)
    }
}

/// 排版时显示图片的条件，终端支持 kitty 图片协议的 Unicode 占位符时才有。
package struct MarkdownImageContext: Equatable, Sendable {
    /// 一张图最多占几行。
    package static let maximumRows = 30

    /// 一格的像素尺寸
    package var cell: PixelSize
    /// 已读到的本地图片像素尺寸，按绝对路径；还没读到的图按文字显示
    package var sizes: [String: PixelSize]
    /// 文档所在目录：图片的相对路径据此解析
    package var baseDirectory: URL?
    /// 顶层 H1 / H2 画成图（终端不支持放大文字时）
    package var headingImages: Bool
    /// 已画好的 Mermaid 图，按 `MarkdownDiagramSource.key`；还没画好的按代码显示
    package var diagrams: [String: MermaidImage]

    package init(cell: PixelSize, sizes: [String: PixelSize] = [:], baseDirectory: URL?, headingImages: Bool = false, diagrams: [String: MermaidImage] = [:]) {
        self.cell = cell
        self.sizes = sizes
        self.baseDirectory = baseDirectory
        self.headingImages = headingImages
        self.diagrams = diagrams
    }
}

/// 放大标题的一个折行：占上下两个排版行。`column` 是放大块左上格所在的列（含左边距）。
package struct ScaledHeading: Equatable, Sendable {
    /// 0 上半行，1 下半行
    package var part: Int
    package var text: String
    package var scale: ScaleSpec
    package var column: Int
}

/// 大纲里的一项：1–4 级标题（与 app 侧栏 Contents 的取法一致），`row` 是标题第一行的排版行号。
package struct MarkdownOutlineEntry: Equatable, Sendable {
    package static let untitled = "Untitled heading"
    package static let maximumLevel = 4

    package var level: Int
    package var title: String
    package var row: Int
}

package struct MarkdownRendering: Equatable, Sendable {
    package var rows: [MarkdownRow]
    package var width: Int
    package var outline: [MarkdownOutlineEntry] = []
    /// 排版时用的明暗；与当前明暗不同时重排
    package var appearance: PeekyPalette.Appearance = .dark
    /// 排版时 H1 / H2 是否按放大文字排（每个折行两行）；与终端能力不同时重排
    package var scaledHeadings = false
    /// 排版时显示图片的条件；与当前不同（终端能力、读到的图片尺寸）时重排
    package var imageContext: MarkdownImageContext?
    /// 文档里本地图片的绝对路径（按出现顺序、不重复），有图片条件时才收集；运行时据此读尺寸
    package var imageSources: [String] = []
    /// 文档里的 mermaid 代码块与独立公式（按出现顺序、按键不重复），有图片条件时才收集；运行时据此画图
    package var diagramSources: [MarkdownDiagramSource] = []
}

extension MarkdownTheme {
    package static func forAppearance(_ appearance: PeekyPalette.Appearance) -> MarkdownTheme {
        appearance == .light ? .light : .dark
    }
}

package struct MarkdownCodeBlock: Equatable, Sendable {
    package var index: Int
    package var code: String
    package var language: String?
}

/// 纯函数：按终端宽度把 Markdown 排成屏幕行。左右各留 2 列边距，块与块之间空一行。
package enum MarkdownLayout {
    static let margin = 2
    static let bullets = ["•", "◦", "▪"]

    package static func render(
        _ source: String,
        width: Int,
        theme: MarkdownTheme,
        codeTokens: [Int: [[HighlightedToken]]] = [:],
        scaledHeadings: Bool = false,
        images: MarkdownImageContext? = nil
    ) -> MarkdownRendering {
        let (frontmatter, body, bodyOffset) = splitFrontmatter(source)
        let contentWidth = max(width - 2 * margin, 10)
        var builder = Builder(theme: theme, codeTokens: codeTokens, lineOffset: bodyOffset)
        builder.scaledHeadings = scaledHeadings
        builder.images = images
        var lines: [Line] = []
        if !frontmatter.isEmpty {
            lines = frontmatter.enumerated().map { index, text in
                Line(
                    spans: [.decoration(" ", style: .plain), StyledSpan(text: text, style: CellStyle(foreground: theme.muted))],
                    sourceLine: index,
                    fill: LineFill(column: 0, style: CellStyle(background: theme.codeBlockBackground), toEdge: false)
                )
            }
        }
        let prepared = MarkdownExtensions.preprocess(body)
        builder.footnotes = prepared.footnotes
        let document = Document(parsing: prepared.body, options: [.disableSmartOpts])
        let bodyLines = builder.blocks(Array(document.children), width: contentWidth)
            + builder.footnoteSection(prepared.footnotes, width: contentWidth, bodyOffset: bodyOffset)
        if !lines.isEmpty, !bodyLines.isEmpty {
            lines.append(Line(spans: [], sourceLine: bodyLines[0].sourceLine))
        }
        lines.append(contentsOf: bodyLines)
        markFootnoteReferences(&lines)
        let marginSpan = StyledSpan.decoration(String(repeating: " ", count: margin), style: .plain)
        let outline = lines.enumerated().compactMap { index, line in
            line.heading.map { MarkdownOutlineEntry(level: $0.level, title: $0.title, row: index) }
        }
        let rows = lines.map { line in
            MarkdownRow(
                spans: line.spans.isEmpty ? [] : [marginSpan] + line.spans,
                sourceLine: line.sourceLine,
                fill: line.fill.map { fill in
                    RowFill(column: fill.toEdge ? 0 : fill.column + margin, style: fill.style, toEdge: fill.toEdge)
                },
                anchor: line.anchor,
                footnoteAnchors: line.footnoteAnchors,
                links: line.links,
                joinsPrevious: line.joinsPrevious,
                scaledHeading: line.scaledHeading.map { heading in
                    var shifted = heading
                    shifted.column += margin
                    return shifted
                },
                image: line.image
            )
        }
        return MarkdownRendering(
            rows: rows,
            width: width,
            outline: outline,
            appearance: theme.appearance,
            scaledHeadings: scaledHeadings,
            imageContext: images,
            imageSources: builder.imageSources,
            diagramSources: builder.diagramSources
        )
    }

    /// 本地图片的绝对路径：不带 scheme 的地址（去掉 `?…` / `#…`、解百分号编码）相对文档目录解析，
    /// `file:` 地址取其路径；网络地址与 `data:` 为 nil。
    static func localImagePath(_ source: String, baseDirectory: URL?) -> String? {
        if let url = URL(string: source), let scheme = url.scheme, !scheme.isEmpty {
            return url.isFileURL ? url.standardizedFileURL.path : nil
        }
        let path = String(source.prefix { $0 != "?" && $0 != "#" })
        guard !path.isEmpty else { return nil }
        let decoded = path.removingPercentEncoding ?? path
        if decoded.hasPrefix("/") { return URL(fileURLWithPath: decoded).standardizedFileURL.path }
        guard let baseDirectory else { return nil }
        return baseDirectory.appendingPathComponent(decoded).standardizedFileURL.path
    }

    /// 图占几列几行：不放大（最宽到原图按格子算的列数），不超过 `maxColumns` 与 `maxRows`，
    /// 按格子的像素比例保持长宽比。
    static func imageCells(_ size: PixelSize, cell: PixelSize, maxColumns: Int, maxRows: Int) -> (columns: Int, rows: Int) {
        let aspect = Double(size.height) / Double(size.width)
        var columns = min(maxColumns, max(1, Int((Double(size.width) / Double(cell.width)).rounded(.up))))
        var rows = max(1, Int((Double(columns * cell.width) * aspect / Double(cell.height)).rounded()))
        if rows > maxRows {
            rows = maxRows
            columns = max(1, min(columns, Int((Double(rows * cell.height) / aspect / Double(cell.width)).rounded())))
        }
        return (min(columns, ImagePlaceholder.maximumCells), min(rows, ImagePlaceholder.maximumCells))
    }

    /// 文档里的代码块（按出现顺序编号，与排版时的编号一致），供运行时逐块高亮。
    /// 与排版一样先做预处理，先数正文里的、再数各条脚注里的。
    package static func codeBlocks(in source: String) -> [MarkdownCodeBlock] {
        let (_, body, _) = splitFrontmatter(source)
        let prepared = MarkdownExtensions.preprocess(body)
        var result: [MarkdownCodeBlock] = []
        func visit(_ markup: Markup) {
            if let code = markup as? CodeBlock {
                let text = MarkdownExtensions.restoringTokens(trimmedCode(code.code), footnotes: prepared.footnotes)
                result.append(MarkdownCodeBlock(index: result.count, code: text, language: code.language))
                return
            }
            for child in markup.children { visit(child) }
        }
        visit(Document(parsing: prepared.body, options: [.disableSmartOpts]))
        for footnote in prepared.footnotes {
            visit(Document(parsing: footnote.markdown, options: [.disableSmartOpts]))
        }
        return result
    }

    /// 正文里的脚注引用（`[n]`，链到 `#fn-n`）按出现先后记上锚点：同一脚注第一处 `fnref-n`，
    /// 第 k 处 `fnref-n-k`，与预处理编的序号一致，脚注的返回链接据此跳回来。
    private static func markFootnoteReferences(_ lines: inout [Line]) {
        var occurrences: [String: Int] = [:]
        for index in lines.indices {
            for span in lines[index].spans {
                guard let target = span.target, target.hasPrefix("#fn-"), span.text == "[\(target.dropFirst(4))]" else { continue }
                let number = String(target.dropFirst(4))
                let occurrence = occurrences[number, default: 0] + 1
                occurrences[number] = occurrence
                lines[index].footnoteAnchors.append(occurrence == 1 ? "fnref-\(number)" : "fnref-\(number)-\(occurrence)")
            }
        }
    }

    static func trimmedCode(_ code: String) -> String {
        code.hasSuffix("\n") ? String(code.dropLast()) : code
    }

    /// 开头的 `---` … `---` frontmatter：返回其内容行、正文、正文在源文件里的起始行。
    static func splitFrontmatter(_ source: String) -> (lines: [String], body: String, bodyOffset: Int) {
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.first.map({ $0.trimmingCharacters(in: .whitespaces) == "---" }) == true,
              let closing = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" })
        else {
            return ([], source, 0)
        }
        let content = lines[1..<closing].map(String.init)
        let body = lines[(closing + 1)...].joined(separator: "\n")
        return (content, body, closing + 1)
    }

    // MARK: - 排版

    private struct LineFill {
        var column: Int
        var style: CellStyle
        var toEdge: Bool
    }

    private struct Line {
        var spans: [StyledSpan]
        var sourceLine: Int
        var fill: LineFill?
        var anchor: String?
        var footnoteAnchors: [String] = []
        var links: [String] = []
        /// 进大纲的标题只在第一行记级别与标题
        var heading: (level: Int, title: String)?
        var joinsPrevious: String?
        var scaledHeading: ScaledHeading?
        var image: TerminalImage?
    }

    private enum InlinePiece {
        case text(StyledSpan)
        case lineBreak
    }

    /// 段落里的一张图，可以外面包一层链接。
    private struct ParagraphImage {
        /// 段落的直接子节点：图本身，或包着图的链接
        let node: Markup
        let image: Image
        /// 外面包的链接地址
        let target: String?

        /// 段落子节点是一张图（或只包着一张图的链接）时成立。
        init?(_ node: Markup) {
            if let image = node as? Image {
                self.init(node: node, image: image, target: nil)
            } else if let link = node as? Link, link.childCount == 1, let image = link.child(at: 0) as? Image {
                self.init(node: node, image: image, target: link.destination)
            } else {
                return nil
            }
        }

        private init(node: Markup, image: Image, target: String?) {
            self.node = node
            self.image = image
            self.target = target
        }
    }

    /// 图片段落切成的段：排成图的一张图，或按文字排的一串节点（排不成图的图与它们之间的分隔）。
    private enum ImageParagraphSegment {
        case image(ParagraphImage, path: String, size: PixelSize)
        case text([Markup])

        var isImage: Bool {
            if case .image = self { return true }
            return false
        }
    }

    private struct Builder {
        let theme: MarkdownTheme
        let codeTokens: [Int: [[HighlightedToken]]]
        /// 源文件行号的偏移：正文是 frontmatter 之后的起始行，排脚注时换成脚注定义所在的行
        var lineOffset: Int
        var codeBlockIndex = 0
        var listDepth = 0
        var slugs = GitHubSlug.Generator()
        /// H1 / H2 按放大文字排；只放大顶层标题（列表、引用的前缀会让放大块错位）
        var scaledHeadings = false
        var containerDepth = 0
        /// 显示图片的条件；nil 时图片一律按文字显示
        var images: MarkdownImageContext?
        /// 遇到的本地图片（绝对路径，不重复）
        var imageSources: [String] = []
        /// 遇到的 mermaid 代码块（按键不重复）
        var diagramSources: [MarkdownDiagramSource] = []
        /// 预处理抽出的脚注（原样显示的块里还原记号时查标签）
        var footnotes: [MarkdownExtensions.Footnote] = []

        init(theme: MarkdownTheme, codeTokens: [Int: [[HighlightedToken]]], lineOffset: Int) {
            self.theme = theme
            self.codeTokens = codeTokens
            self.lineOffset = lineOffset
        }

        func sourceLine(_ markup: Markup) -> Int {
            (markup.range?.lowerBound.line ?? 1) - 1 + lineOffset
        }

        /// 原样显示的内容（缩进代码块、HTML）里的预处理记号还原成原文。
        func restored(_ text: String) -> String {
            MarkdownExtensions.restoringTokens(text, footnotes: footnotes)
        }

        /// `tight` 时子块之间不空行（列表项内部：段落后紧跟嵌套列表，与 GitHub 一致）。
        mutating func blocks(_ children: [Markup], width: Int, tight: Bool = false) -> [Line] {
            var lines: [Line] = []
            for child in children {
                let rendered = block(child, width: width)
                guard !rendered.isEmpty else { continue }
                if !lines.isEmpty, !tight {
                    lines.append(Line(spans: [], sourceLine: rendered[0].sourceLine))
                }
                lines.append(contentsOf: rendered)
            }
            return lines
        }

        mutating func block(_ markup: Markup, width: Int) -> [Line] {
            let line = sourceLine(markup)
            switch markup {
            case let heading as Heading:
                return self.heading(heading, width: width)
            case let paragraph as Paragraph:
                if let tex = Self.standaloneDisplayMath(paragraph) {
                    let firstLine = tex.contains("\n") ? line + 1 : line
                    return mathImageLines(tex, width: width, sourceLine: line)
                        ?? codeLines(tex.split(separator: "\n", omittingEmptySubsequences: false), tokens: nil, width: width, firstLine: firstLine)
                }
                if let lines = imageParagraph(paragraph, width: width) { return lines }
                return wrapInline(Array(paragraph.children), style: .plain, width: width, sourceLine: line)
            case let list as UnorderedList:
                return self.list(Array(list.listItems), ordered: nil, width: width)
            case let list as OrderedList:
                return self.list(Array(list.listItems), ordered: Int(list.startIndex), width: width)
            case let quote as BlockQuote:
                return blockQuote(quote, width: width)
            case let code as CodeBlock:
                return codeBlock(code, width: width)
            case let table as Table:
                return self.table(table, width: width, sourceLine: line)
            case is ThematicBreak:
                return [Line(spans: [.decoration(String(repeating: "─", count: width), style: CellStyle(foreground: theme.border))], sourceLine: line)]
            case let html as HTMLBlock:
                return htmlBlock(html, width: width, sourceLine: line)
            default:
                return blocks(Array(markup.children), width: width)
            }
        }

        /// 整块 HTML 转成文字（`HTMLText`）：摘要行前加 ▸ 并加粗，标题行强调色加粗，图片行像 Markdown 图片一样
        /// 显示 `[图片] alt`；每行按宽度折行，记着自己在源文件的行号。
        func htmlBlock(_ html: HTMLBlock, width: Int, sourceLine line: Int) -> [Line] {
            HTMLText.blockLines(restored(html.rawHTML)).flatMap { htmlLine -> [Line] in
                var text = htmlLine.text
                var style = CellStyle.plain
                var target: String?
                switch htmlLine.kind {
                case .text:
                    break
                case .heading:
                    style.bold = true
                    style.foreground = theme.headingAccent
                case .summary:
                    text = "▸ " + text
                    style.bold = true
                case let .image(source):
                    text = "[图片] " + text
                    style.foreground = theme.muted
                    style.link = Self.resolvedLink(source)
                    target = source
                }
                let segment = [StyledSpan(text: text, style: style, target: target)]
                let rows = WrapEngine.wrap(segment, width: width)
                let joiners = Self.joiners(original: segment, rows: rows)
                return rows.enumerated().map { index, row in
                    Line(spans: row, sourceLine: line + htmlLine.lineOffset, links: Self.targets(in: row), joinsPrevious: joiners[index])
                }
            }
        }

        /// 记下一张本地图片的路径（有图片条件时）；返回它的绝对路径。
        @discardableResult
        mutating func recordImage(_ source: String) -> String? {
            guard let images, let path = MarkdownLayout.localImagePath(source, baseDirectory: images.baseDirectory) else { return nil }
            if !imageSources.contains(path) { imageSources.append(path) }
            return path
        }

        /// 只由图片组成的段落（图片之间只有空白与换行，图片可以外面包一层链接）：读到尺寸的本地图片排成
        /// 占位符行，一张接一张往下排，各自上方一行说明，图与图之间空一行；其余的图按文字排在原处。
        /// 段落里有文字，或者一张图也排不成（尺寸还没读到、网络图片）时返回 nil，整段按文字显示。
        mutating func imageParagraph(_ paragraph: Paragraph, width: Int) -> [Line]? {
            guard let images else { return nil }
            var segments: [ImageParagraphSegment] = []
            var pendingText: [Markup] = []
            for child in paragraph.children {
                if Self.separatesImages(child) {
                    pendingText.append(child)
                    continue
                }
                guard let picture = ParagraphImage(child) else { return nil }
                guard let source = picture.image.source, let path = recordImage(source),
                      let size = images.sizes[path], !size.isEmpty
                else {
                    pendingText.append(child)
                    continue
                }
                segments.append(.text(pendingText))
                segments.append(.image(picture, path: path, size: size))
                pendingText = []
            }
            segments.append(.text(pendingText))
            guard segments.contains(where: \.isImage) else { return nil }

            var groups: [[Line]] = []
            for segment in segments {
                switch segment {
                case let .image(picture, path, size):
                    groups.append(captionedImageLines(picture, path: path, size: size, context: images, width: width))
                case let .text(nodes):
                    let text = Self.trimmingSeparators(nodes)
                    guard let first = text.first else { continue }
                    groups.append(wrapInline(text, style: .plain, width: width, sourceLine: sourceLine(first)))
                }
            }
            return groups.enumerated().flatMap { index, group in
                index == 0 ? group : [Line(spans: [], sourceLine: group[0].sourceLine)] + group
            }
        }

        /// 一张图：说明非空时上方先排说明（灰字、按正文宽折行、只显示不复制），再排占位符行；
        /// 图的第一行复制成「[图片] 说明」（没有说明时是图片地址）。说明行与图的第一行都带链接
        /// （外面包了链接时是链接地址，否则是图片地址）。
        func captionedImageLines(_ picture: ParagraphImage, path: String, size: PixelSize, context: MarkdownImageContext, width: Int) -> [Line] {
            let source = picture.image.source ?? ""
            let alt = picture.image.children.compactMap { ($0 as? Text)?.string }.joined()
            let link = picture.target ?? source
            let line = sourceLine(picture.node)
            let captionStyle = CellStyle(foreground: theme.muted)
            let caption = alt.isEmpty ? [] : WrapEngine.wrap([StyledSpan(text: alt, style: captionStyle)], width: width).enumerated().map { index, row in
                Line(
                    spans: row.map { StyledSpan.decoration($0.text, style: $0.style) },
                    sourceLine: line,
                    links: index == 0 ? [link] : []
                )
            }
            let copyText = "[图片] " + (alt.isEmpty ? source : alt)
            return caption + imageLines(path: path, size: size, context: context, width: width, copyText: copyText, link: link, sourceLine: line)
        }

        /// 图片段落里图与图之间可以有的东西：软换行、硬换行、只有空白的文字。
        static func separatesImages(_ markup: Markup) -> Bool {
            if markup is SoftBreak || markup is LineBreak { return true }
            if let text = markup as? Text { return text.string.allSatisfy(\.isWhitespace) }
            return false
        }

        /// 去掉首尾的分隔（软换行、空白），中间的保留：几张连写的网络图片仍按原样排成一行文字。
        static func trimmingSeparators(_ nodes: [Markup]) -> [Markup] {
            guard let first = nodes.firstIndex(where: { !separatesImages($0) }),
                  let last = nodes.lastIndex(where: { !separatesImages($0) })
            else { return [] }
            return Array(nodes[first...last])
        }

        /// 单独成段的独立公式（段落里只有一个 `$$…$$` / `\[…\]` 记号）的公式原文；不是时 nil。
        static func standaloneDisplayMath(_ paragraph: Paragraph) -> String? {
            let children = paragraph.children.filter { child in
                if child is SoftBreak { return false }
                if let text = child as? Text { return !text.string.allSatisfy(\.isWhitespace) }
                return true
            }
            guard children.count == 1, let text = children[0] as? Text else { return nil }
            let segments = MarkdownInline.segments(text.string.trimmingCharacters(in: .whitespaces))
            guard segments.count == 1, case let .math(tex, display: true) = segments[0] else { return nil }
            return tex
        }

        /// 独立公式（有图片条件时）：记下要画的公式；画好时排成占位符行，复制得到公式原文。
        /// 还没画好、画不出来时返回 nil，按源码显示。
        mutating func mathImageLines(_ tex: String, width: Int, sourceLine line: Int) -> [Line]? {
            guard let images else { return nil }
            let key = MarkdownDiagramSource.key(code: tex, appearance: theme.appearance, kind: .math)
            if !diagramSources.contains(where: { $0.key == key }) {
                diagramSources.append(MarkdownDiagramSource(key: key, code: tex, appearance: theme.appearance, kind: .math))
            }
            guard let image = images.diagrams[key], !image.size.isEmpty else { return nil }
            return imageLines(path: image.path, size: image.size, context: images, width: width, copyText: tex, link: nil, sourceLine: line)
        }

        /// mermaid 代码块（有图片条件时）：记下要画的源码；图已画好时排成占位符行，复制得到 Mermaid 源码。
        /// 还没画好、画不出来时返回 nil，按代码显示。
        mutating func diagramLines(_ code: CodeBlock, width: Int, sourceLine line: Int) -> [Line]? {
            guard let images, MermaidDiagram.isDiagram(language: code.language) else { return nil }
            let text = MarkdownLayout.trimmedCode(code.code)
            let key = MarkdownDiagramSource.key(code: text, appearance: theme.appearance)
            if !diagramSources.contains(where: { $0.key == key }) {
                diagramSources.append(MarkdownDiagramSource(key: key, code: text, appearance: theme.appearance))
            }
            guard let diagram = images.diagrams[key], !diagram.size.isEmpty else { return nil }
            return imageLines(path: diagram.path, size: diagram.size, context: images, width: width, copyText: text, link: nil, sourceLine: line)
        }

        /// 一张图的占位符行：占格按 `imageCells`（不放大，不超过正文宽与 30 行）；第一行复制成 `copyText`
        /// 并带链接，其余行是装饰。
        func imageLines(path: String, size: PixelSize, context: MarkdownImageContext, width: Int, copyText: String, link: String?, sourceLine line: Int) -> [Line] {
            let cells = MarkdownLayout.imageCells(size, cell: context.cell, maxColumns: width, maxRows: MarkdownImageContext.maximumRows)
            let terminalImage = TerminalImage(content: .file(path: path), columns: cells.columns, rows: cells.rows, cell: context.cell)
            let style = CellStyle(foreground: ImagePlaceholder.color(for: terminalImage.id))
            return (0..<terminalImage.rows).map { row in
                Line(
                    spans: [StyledSpan(
                        text: ImagePlaceholder.rowText(row: row, columns: terminalImage.columns),
                        style: style,
                        copyText: row == 0 ? copyText : ""
                    )],
                    sourceLine: line,
                    links: row == 0 ? link.map { [$0] } ?? [] : [],
                    image: terminalImage
                )
            }
        }

        mutating func heading(_ heading: Heading, width: Int) -> [Line] {
            var lines = headingLines(heading, width: width)
            if heading.level <= MarkdownOutlineEntry.maximumLevel, !lines.isEmpty {
                let title = MarkdownRenderer.plainDisplayText(of: heading)
                lines[0].heading = (heading.level, title.isEmpty ? MarkdownOutlineEntry.untitled : title)
            }
            return lines
        }

        mutating func headingLines(_ heading: Heading, width: Int) -> [Line] {
            let line = sourceLine(heading)
            let anchor = slug(for: heading)
            var style = CellStyle(bold: true)
            let scales = scaledHeadings && containerDepth == 0
            let drawsImage = !scales && containerDepth == 0 && images?.headingImages == true
            switch heading.level {
            case 1 where drawsImage:
                return imageHeadingLines(heading, spec: .h1, color: theme.headingText, width: width, leading: 1, line: line, anchor: anchor)
            case 2 where drawsImage:
                var rows = imageHeadingLines(heading, spec: .h2, color: theme.headingAccent, width: width, leading: 0, line: line, anchor: anchor)
                rows.append(Line(spans: [.decoration(String(repeating: "─", count: width), style: CellStyle(foreground: theme.border))], sourceLine: line))
                return rows
            case 1 where scales:
                return scaledLines(heading, spec: .h1, style: style, width: width, leading: 1, line: line, anchor: anchor)
            case 2 where scales:
                style.foreground = theme.headingAccent
                var rows = scaledLines(heading, spec: .h2, style: style, width: width, leading: 0, line: line, anchor: anchor)
                rows.append(Line(spans: [.decoration(String(repeating: "─", count: width), style: CellStyle(foreground: theme.border))], sourceLine: line))
                return rows
            case 1:
                let wrapped = wrapInline(Array(heading.children), style: style, width: width - 1, sourceLine: line)
                return wrapped.enumerated().map { index, row in
                    Line(
                        spans: [.decoration(" ", style: .plain)] + row.spans,
                        sourceLine: line,
                        fill: LineFill(column: 0, style: CellStyle(background: theme.headingBar), toEdge: true),
                        anchor: index == 0 ? anchor : nil,
                        links: row.links,
                        joinsPrevious: row.joinsPrevious
                    )
                }
            case 2:
                style.foreground = theme.headingAccent
                var rows = wrapInline(Array(heading.children), style: style, width: width, sourceLine: line)
                if !rows.isEmpty { rows[0].anchor = anchor }
                rows.append(Line(spans: [.decoration(String(repeating: "─", count: width), style: CellStyle(foreground: theme.border))], sourceLine: line))
                return rows
            case 3:
                style.foreground = theme.headingAccent
                fallthrough
            default:
                var rows = wrapInline(Array(heading.children), style: style, width: width, sourceLine: line)
                if !rows.isEmpty { rows[0].anchor = anchor }
                return rows
            }
        }

        /// 放大标题：按一半宽度折行，每个折行排成上下两行；上半行的片段是不放大时的样子（视口截断时用）。
        /// H1 左侧留 1 列并铺整行标题底色，与不放大的 H1 一致。
        mutating func scaledLines(_ heading: Heading, spec: ScaleSpec, style: CellStyle, width: Int, leading: Int, line: Int, anchor: String) -> [Line] {
            let wrapped = wrapInline(Array(heading.children), style: style, width: max((width - leading) / spec.scale, 4), sourceLine: line)
            let fill = leading > 0 ? LineFill(column: 0, style: CellStyle(background: theme.headingBar), toEdge: true) : nil
            let leadingSpans: [StyledSpan] = leading > 0 ? [.decoration(String(repeating: " ", count: leading), style: .plain)] : []
            return wrapped.enumerated().flatMap { index, row -> [Line] in
                let text = row.spans.map(\.text).joined()
                let top = ScaledHeading(part: 0, text: text, scale: spec, column: leading)
                var bottom = top
                bottom.part = 1
                return [
                    Line(
                        spans: leadingSpans + row.spans,
                        sourceLine: line,
                        fill: fill,
                        anchor: index == 0 ? anchor : nil,
                        links: row.links,
                        joinsPrevious: row.joinsPrevious,
                        scaledHeading: top
                    ),
                    Line(spans: [], sourceLine: line, fill: fill, joinsPrevious: "", scaledHeading: bottom),
                ]
            }
        }

        /// 画成图的标题（终端能显示图片、不支持放大文字时）：与放大标题同样按一半宽度折行，每个折行是一张
        /// 宽为文字两倍、高两行的图，上下两行都是它的占位符；复制时上一行给出标题文字，下一行是装饰。
        /// H1 左侧留 1 列并铺整行标题底色。
        mutating func imageHeadingLines(_ heading: Heading, spec: ScaleSpec, color: TerminalColor, width: Int, leading: Int, line: Int, anchor: String) -> [Line] {
            guard let images else { return [] }
            var rgb: (UInt8, UInt8, UInt8) = (0xF0, 0xF6, 0xFC)
            if case let .rgb(red, green, blue) = color { rgb = (red, green, blue) }
            let wrapped = wrapInline(Array(heading.children), style: CellStyle(bold: true), width: max((width - leading) / spec.scale, 4), sourceLine: line)
            let fill = leading > 0 ? LineFill(column: 0, style: CellStyle(background: theme.headingBar), toEdge: true) : nil
            let leadingSpans: [StyledSpan] = leading > 0 ? [.decoration(String(repeating: " ", count: leading), style: .plain)] : []
            let fontScale = Double(spec.numerator) / Double(spec.denominator)
            return wrapped.enumerated().flatMap { index, row -> [Line] in
                let text = row.spans.map(\.text).joined()
                let image = TerminalImage(
                    content: .heading(text: text, red: rgb.0, green: rgb.1, blue: rgb.2, fontScale: fontScale),
                    columns: TextWidth.width(of: text) * spec.scale,
                    rows: spec.scale,
                    cell: images.cell
                )
                let style = CellStyle(foreground: ImagePlaceholder.color(for: image.id))
                return (0..<image.rows).map { part in
                    Line(
                        spans: leadingSpans + [StyledSpan(
                            text: ImagePlaceholder.rowText(row: part, columns: image.columns),
                            style: style,
                            copyText: part == 0 ? text : ""
                        )],
                        sourceLine: line,
                        fill: fill,
                        anchor: index == 0 && part == 0 ? anchor : nil,
                        links: part == 0 ? row.links : [],
                        joinsPrevious: part == 0 ? row.joinsPrevious : "",
                        image: image
                    )
                }
            }
        }

        mutating func list(_ items: [ListItem], ordered start: Int?, width: Int) -> [Line] {
            let lastNumber = (start ?? 1) + max(items.count - 1, 0)
            let numberWidth = "\(lastNumber).".count
            var lines: [Line] = []
            for (index, item) in items.enumerated() {
                let marker: String
                if let checkbox = item.checkbox {
                    marker = checkbox == .checked ? "[✓]" : "[ ]"
                } else if let start {
                    let number = "\(start + index)."
                    marker = number + String(repeating: " ", count: numberWidth - number.count)
                } else {
                    marker = MarkdownLayout.bullets[listDepth % MarkdownLayout.bullets.count]
                }
                let markerWidth = TextWidth.width(of: marker) + 1
                listDepth += 1
                containerDepth += 1
                let itemLines = blocks(Array(item.children), width: max(width - markerWidth, 4), tight: true)
                listDepth -= 1
                containerDepth -= 1
                let markerStyle = CellStyle(foreground: item.checkbox == nil ? theme.muted : (item.checkbox == .checked ? theme.link : theme.muted))
                for (lineIndex, itemLine) in itemLines.enumerated() {
                    var prefixed = itemLine
                    let prefix = lineIndex == 0
                        ? StyledSpan.decoration(marker + " ", style: markerStyle)
                        : StyledSpan.decoration(String(repeating: " ", count: markerWidth), style: .plain)
                    prefixed.spans = itemLine.spans.isEmpty && lineIndex > 0 ? [] : [prefix] + itemLine.spans
                    prefixed.fill = itemLine.fill.map { LineFill(column: $0.column + markerWidth, style: $0.style, toEdge: $0.toEdge) }
                    lines.append(prefixed)
                }
                if itemLines.isEmpty {
                    lines.append(Line(spans: [.decoration(marker, style: markerStyle)], sourceLine: sourceLine(item)))
                }
            }
            return lines
        }

        mutating func blockQuote(_ quote: BlockQuote, width: Int) -> [Line] {
            if let lines = alert(quote, width: width) { return lines }
            containerDepth += 1
            let inner = blocks(Array(quote.children), width: max(width - 2, 4))
            containerDepth -= 1
            let barStyle = CellStyle(foreground: theme.quoteBar)
            return inner.map { line in
                var prefixed = line
                let content = line.spans.map { span -> StyledSpan in
                    var muted = span
                    if muted.style.foreground == .default { muted.style.foreground = theme.muted }
                    return muted
                }
                prefixed.spans = content.isEmpty
                    ? [.decoration("▎", style: barStyle)]
                    : [.decoration("▎ ", style: barStyle)] + content
                prefixed.fill = line.fill.map { LineFill(column: $0.column + 2, style: $0.style, toEdge: $0.toEdge) }
                return prefixed
            }
        }

        /// 第一行是 `[!NOTE]` 这类记号的引用块画成提示框：竖条与标题用提示框的颜色，标题粗体（取第一行的纯文字），
        /// 内容照常显示（不像普通引用那样变暗）。不是提示框时 nil。
        mutating func alert(_ quote: BlockQuote, width: Int) -> [Line]? {
            guard let first = quote.child(at: 0) as? Paragraph else { return nil }
            let inlines: [Markup] = Array(first.inlineChildren)
            let lineEnd = inlines.firstIndex { $0 is SoftBreak || $0 is LineBreak } ?? inlines.count
            let firstLine = inlines[..<lineEnd].map { MarkdownRenderer.plainDisplayText(of: $0) }.joined()
            guard let marker = MarkdownAlert.marker(firstLine) else { return nil }
            let color = theme.alertColors[marker.kind] ?? theme.quoteBar
            let innerWidth = max(width - 2, 4)
            let titleLine = sourceLine(first)
            containerDepth += 1
            var body: [Line] = []
            let rest = Array(inlines.dropFirst(lineEnd + 1))
            if !rest.isEmpty {
                body = wrapInline(rest, style: .plain, width: innerWidth, sourceLine: titleLine + 1)
            }
            let others = blocks(Array(quote.children.dropFirst()), width: innerWidth)
            containerDepth -= 1
            if !body.isEmpty, let next = others.first {
                body.append(Line(spans: [], sourceLine: next.sourceLine))
            }
            body += others
            let title = Line(spans: [StyledSpan(text: marker.title, style: CellStyle(foreground: color, bold: true))], sourceLine: titleLine)
            let barStyle = CellStyle(foreground: color)
            return ([title] + body).map { line in
                var prefixed = line
                prefixed.spans = line.spans.isEmpty
                    ? [.decoration("▎", style: barStyle)]
                    : [.decoration("▎ ", style: barStyle)] + line.spans
                prefixed.fill = line.fill.map { LineFill(column: $0.column + 2, style: $0.style, toEdge: $0.toEdge) }
                return prefixed
            }
        }

        // MARK: 脚注

        /// 文末脚注区：空一行、一条分隔线，之后每条脚注以 `[n]` 开头（链回正文第一处引用）、以 ↩ 结尾
        /// （每处引用各一个，第 k 处标 ↩ᵏ），内容变暗；每行的行号对着脚注定义所在的行。
        mutating func footnoteSection(_ footnotes: [MarkdownExtensions.Footnote], width: Int, bodyOffset: Int) -> [Line] {
            guard let firstFootnote = footnotes.first else { return [] }
            let savedOffset = lineOffset
            defer { lineOffset = savedOffset }
            let firstLine = bodyOffset + firstFootnote.sourceLine
            var lines = [
                Line(spans: [], sourceLine: firstLine),
                Line(spans: [.decoration(String(repeating: "─", count: width), style: CellStyle(foreground: theme.border))], sourceLine: firstLine),
            ]
            let linkStyle = CellStyle(foreground: theme.link)
            for footnote in footnotes {
                lineOffset = bodyOffset + footnote.sourceLine
                let number = footnote.number
                let marker = "[\(number)]"
                let markerWidth = TextWidth.width(of: marker) + 1
                var backReferences: [StyledSpan] = []
                for occurrence in 1...max(1, footnote.referenceCount) {
                    let anchor = occurrence == 1 ? "fnref-\(number)" : "fnref-\(number)-\(occurrence)"
                    let mark = occurrence == 1 ? "↩" : "↩" + Self.superscript(occurrence)
                    backReferences.append(StyledSpan(text: " ", style: .plain))
                    backReferences.append(StyledSpan(text: mark, style: linkStyle, target: "#" + anchor))
                }
                let content = footnoteContent(footnote.markdown, width: max(width - markerWidth, 4), trailing: backReferences)
                for (index, line) in content.enumerated() {
                    var prefixed = line
                    let spans = line.spans.map { span -> StyledSpan in
                        var muted = span
                        if muted.style.foreground == .default { muted.style.foreground = theme.muted }
                        return muted
                    }
                    if index == 0 {
                        prefixed.spans = [StyledSpan(text: marker, style: linkStyle, target: "#fnref-\(number)"), .decoration(" ", style: .plain)] + spans
                        prefixed.anchor = "fn-\(number)"
                    } else {
                        prefixed.spans = spans.isEmpty ? [] : [.decoration(String(repeating: " ", count: markerWidth), style: .plain)] + spans
                    }
                    prefixed.fill = line.fill.map { LineFill(column: $0.column + markerWidth, style: $0.style, toEdge: $0.toEdge) }
                    prefixed.links = Self.targets(in: prefixed.spans)
                    lines.append(prefixed)
                }
            }
            return lines
        }

        /// 一条脚注的内容：最后一块是段落时 ↩ 接在段落末尾一起折行，否则 ↩ 另起一行。
        mutating func footnoteContent(_ markdown: String, width: Int, trailing: [StyledSpan]) -> [Line] {
            let children = Array(Document(parsing: markdown, options: [.disableSmartOpts]).children)
            guard let last = children.last as? Paragraph else {
                return blocks(children, width: width) + [Line(spans: Array(trailing.dropFirst()), sourceLine: lineOffset, links: Self.targets(in: trailing))]
            }
            var lines = blocks(Array(children.dropLast()), width: width)
            let tail = wrapInline(Array(last.children), style: .plain, width: width, sourceLine: sourceLine(last), trailing: trailing)
            if !lines.isEmpty, let next = tail.first {
                lines.append(Line(spans: [], sourceLine: next.sourceLine))
            }
            return lines + tail
        }

        /// 2 → ²：第 k 处引用的返回链接上标。
        static func superscript(_ number: Int) -> String {
            let digits: [Character] = ["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"]
            return String(String(number).compactMap { $0.wholeNumberValue.map { digits[$0] } })
        }

        mutating func codeBlock(_ code: CodeBlock, width: Int) -> [Line] {
            let index = codeBlockIndex
            codeBlockIndex += 1
            let firstLine = sourceLine(code) + 1
            if let lines = diagramLines(code, width: width, sourceLine: firstLine) { return lines }
            if code.language?.split(whereSeparator: \.isWhitespace).first?.lowercased() == "math",
               let lines = mathImageLines(MarkdownLayout.trimmedCode(code.code), width: width, sourceLine: firstLine) {
                return lines
            }
            let tokens = theme.highlightsCode ? codeTokens[index] : nil
            let sourceLines = restored(MarkdownLayout.trimmedCode(code.code)).split(separator: "\n", omittingEmptySubsequences: false)
            return codeLines(sourceLines, tokens: tokens, width: width, firstLine: firstLine)
        }

        /// 代码块的行：铺代码块底色，有高亮结果时按 token 上色，长行软折行。
        func codeLines(_ sourceLines: [Substring], tokens: [[HighlightedToken]]?, width: Int, firstLine: Int) -> [Line] {
            let fill = LineFill(column: 0, style: CellStyle(background: theme.codeBlockBackground), toEdge: false)
            var lines: [Line] = []
            for (offset, text) in sourceLines.enumerated() {
                let spans: [StyledSpan]
                if let tokens, offset < tokens.count {
                    spans = tokens[offset].map { token in
                        StyledSpan(text: token.text, style: CellStyle(foreground: TerminalPalette.color(hex: token.colorHex) ?? .default))
                    }
                } else {
                    spans = [StyledSpan(text: String(text), style: .plain)]
                }
                // 长行软折行：续行先补上原行的缩进，再画暗色的 ↪（都不复制）
                let expanded = LineLayout.expandTabs(spans)
                let codeWidth = max(width - 2, 4)
                let indent = min(expanded.map(\.text).joined().prefix { $0 == " " }.count, codeWidth / 2)
                let continuation: [StyledSpan] = [
                    .decoration(" " + String(repeating: " ", count: indent), style: .plain),
                    .decoration("↪ ", style: CellStyle(foreground: theme.muted)),
                ]
                let wrapped = LineLayout.wrapCode(expanded, firstWidth: codeWidth, continuationWidth: max(codeWidth - indent - 2, 4))
                for (rowIndex, row) in wrapped.enumerated() {
                    lines.append(Line(
                        spans: (rowIndex == 0 ? [.decoration(" ", style: .plain)] : continuation) + row,
                        sourceLine: firstLine + offset,
                        fill: fill,
                        joinsPrevious: rowIndex == 0 ? nil : ""
                    ))
                }
            }
            if lines.isEmpty {
                lines.append(Line(spans: [.decoration(" ", style: .plain)], sourceLine: firstLine, fill: fill))
            }
            return lines
        }

        mutating func table(_ table: Table, width: Int, sourceLine line: Int) -> [Line] {
            var header: [[StyledSpan]] = []
            for cell in table.head.cells {
                header.append(plainSpans(Array(cell.children), style: .plain))
            }
            var rows: [[[StyledSpan]]] = []
            for row in table.body.rows {
                var cells: [[StyledSpan]] = []
                for cell in row.cells {
                    cells.append(plainSpans(Array(cell.children), style: .plain))
                }
                rows.append(cells)
            }
            let alignments: [TableAlignment] = table.columnAlignments.map { alignment in
                switch alignment {
                case .center: return .center
                case .right: return .right
                default: return .left
                }
            }
            let rendered = TableLayout.render(
                header: Array(header),
                rows: Array(rows),
                alignments: alignments,
                width: width,
                borderStyle: CellStyle(foreground: theme.border),
                headerStyle: CellStyle(bold: true)
            )
            return rendered.map { Line(spans: $0, sourceLine: line, links: Self.targets(in: $0)) }
        }

        // MARK: 行内

        /// `trailing` 接在最后一段末尾一起折行（脚注的 ↩）。
        mutating func wrapInline(_ children: [Markup], style: CellStyle, width: Int, sourceLine line: Int, trailing: [StyledSpan] = []) -> [Line] {
            var segments: [[StyledSpan]] = [[]]
            for piece in children.flatMap({ inline($0, style: style) }) {
                switch piece {
                case let .text(span): segments[segments.count - 1].append(span)
                case .lineBreak: segments.append([])
                }
            }
            segments[segments.count - 1].append(contentsOf: trailing)
            return segments.flatMap { segment in
                let rows = WrapEngine.wrap(segment, width: width)
                let joiners = Self.joiners(original: segment, rows: rows)
                return rows.enumerated().map { index, row in
                    Line(spans: row, sourceLine: line, links: Self.targets(in: row), joinsPrevious: joiners[index])
                }
            }
        }

        /// 每个折出来的行怎样接回上一行：第一行 nil；折行处原文有空格（被折行去掉了）时为 " "，否则为 ""。
        static func joiners(original: [StyledSpan], rows: [[StyledSpan]]) -> [String?] {
            let characters = Array(original.map(\.text).joined())
            var position = 0
            return rows.enumerated().map { index, row in
                var skippedSpace = false
                while position < characters.count, characters[position] == " " {
                    position += 1
                    skippedSpace = true
                }
                position += row.map(\.text).joined().count
                guard index > 0 else { return nil }
                return skippedSpace ? " " : ""
            }
        }

        /// 一行里各链接的原始地址，按出现顺序去重。
        static func targets(in spans: [StyledSpan]) -> [String] {
            var result: [String] = []
            for target in spans.compactMap(\.target) where !result.contains(target) {
                result.append(target)
            }
            return result
        }

        /// 表格单元格等不折行的行内内容：换行一律当空格。
        mutating func plainSpans(_ children: [Markup], style: CellStyle) -> [StyledSpan] {
            children.flatMap { inline($0, style: style) }.map { piece in
                switch piece {
                case let .text(span): return span
                case .lineBreak: return StyledSpan(text: " ", style: style)
                }
            }
        }

        mutating func inline(_ markup: Markup, style: CellStyle, target: String? = nil) -> [InlinePiece] {
            func span(_ text: String, _ style: CellStyle) -> InlinePiece {
                .text(StyledSpan(text: text, style: style, target: target))
            }
            switch markup {
            case let text as Text:
                return textPieces(text.string, style: style, target: target)
            case let emphasis as Emphasis:
                var italic = style
                italic.italic = true
                return emphasis.children.flatMap { inline($0, style: italic, target: target) }
            case let strong as Strong:
                var bold = style
                bold.bold = true
                return strong.children.flatMap { inline($0, style: bold, target: target) }
            case let strike as Strikethrough:
                var struck = style
                struck.strikethrough = true
                return strike.children.flatMap { inline($0, style: struck, target: target) }
            case let code as InlineCode:
                var codeStyle = style
                codeStyle.background = theme.inlineCodeBackground
                return [span(code.code, codeStyle)]
            case let link as Link:
                let destination = link.destination ?? ""
                var linkStyle = style
                linkStyle.underline = true
                linkStyle.foreground = theme.link
                linkStyle.link = Self.resolvedLink(destination)
                return link.children.flatMap { inline($0, style: linkStyle, target: destination) }
            case let image as Image:
                let source = image.source ?? ""
                recordImage(source)
                var imageStyle = style
                imageStyle.foreground = theme.muted
                imageStyle.link = Self.resolvedLink(source)
                let alt = image.children.compactMap { ($0 as? Text)?.string }.joined()
                return [.text(StyledSpan(text: "[图片] " + (alt.isEmpty ? source : alt), style: imageStyle, target: source))]
            case is SoftBreak:
                return [span(" ", style)]
            case is LineBreak:
                return [.lineBreak]
            case let html as InlineHTML:
                switch HTMLText.inlineTag(restored(html.rawHTML)) {
                case .lineBreak:
                    return [.lineBreak]
                case .hidden:
                    return []
                case let .image(source, alt):
                    var imageStyle = style
                    imageStyle.foreground = theme.muted
                    imageStyle.link = Self.resolvedLink(source)
                    return [.text(StyledSpan(text: "[图片] " + (alt.isEmpty ? source : alt), style: imageStyle, target: source))]
                }
            default:
                return markup.children.flatMap { inline($0, style: style, target: target) }
            }
        }

        /// 文字按 `MarkdownInline` 切段：脚注引用是链到文末的 `[n]`（链接文字里的只留编号），`[[ ]]` 与裸网址
        /// 是链接，`![[图片]]` 显示 `[图片] 名字`，emoji 短码换成 emoji，公式转成 Unicode 文字（`LaTeXText`）。
        func textPieces(_ text: String, style: CellStyle, target: String?) -> [InlinePiece] {
            var pieces: [InlinePiece] = []
            for segment in MarkdownInline.segments(text, linksAllowed: target == nil) {
                switch segment {
                case let .text(text):
                    pieces.append(.text(StyledSpan(text: text, style: style, target: target)))
                case let .footnoteReference(number, _):
                    guard target == nil else {
                        pieces.append(.text(StyledSpan(text: "[\(number)]", style: style, target: target)))
                        continue
                    }
                    var referenceStyle = style
                    referenceStyle.foreground = theme.link
                    pieces.append(.text(StyledSpan(text: "[\(number)]", style: referenceStyle, target: "#fn-\(number)")))
                case let .link(destination, text):
                    var linkStyle = style
                    linkStyle.underline = true
                    linkStyle.foreground = theme.link
                    linkStyle.link = Self.resolvedLink(destination)
                    pieces.append(.text(StyledSpan(text: text, style: linkStyle, target: destination)))
                case let .image(source, alt):
                    var imageStyle = style
                    imageStyle.foreground = theme.muted
                    imageStyle.link = Self.resolvedLink(source)
                    pieces.append(.text(StyledSpan(text: "[图片] " + alt, style: imageStyle, target: source)))
                case let .math(tex, _):
                    pieces.append(.text(StyledSpan(text: LaTeXText.unicode(tex), style: style, target: target)))
                }
            }
            return pieces
        }

        /// 终端超链接只认绝对地址：带 scheme 的原样用，文档内锚点（`#…`）与相对路径不设 OSC 8。
        static func resolvedLink(_ destination: String) -> String? {
            guard let url = URL(string: destination), let scheme = url.scheme, !scheme.isEmpty else { return nil }
            return destination
        }

        /// 标题锚点：GitHub 规则（与 app 预览的标题 `id` 相同），重名的加 -1、-2。
        mutating func slug(for heading: Heading) -> String {
            slugs.next(for: MarkdownRenderer.anchorText(of: heading))
        }
    }
}
