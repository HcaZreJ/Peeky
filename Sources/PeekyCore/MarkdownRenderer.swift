import Foundation
import Markdown

package struct MarkdownOutlineItem {
    package let level: Int
    package let title: String
    package let sourceLine: Int
}

/// Markdown 大纲抽取：WKWebView 主渲染路径与 >8MB raw 兜底路径共用；`MarkdownHTMLRenderer`
/// 在 AST→HTML 遍历中直接产大纲，本入口是纯文本 raw 兜底走的独立解析入口。
package enum MarkdownRenderer {
    package static func outline(in text: String) -> [MarkdownOutlineItem] {
        let body = MarkdownHTMLRenderer.extractFrontmatter(text).body
        let document = Document(parsing: body, options: [.disableSmartOpts])
        var items: [MarkdownOutlineItem] = []
        for child in document.children {
            collectOutline(child, into: &items)
        }
        return items
    }

    private static func collectOutline(_ markup: Markup, into items: inout [MarkdownOutlineItem]) {
        if let heading = markup as? Heading {
            if heading.level <= 4 {
                items.append(
                    MarkdownOutlineItem(
                        level: heading.level,
                        title: plainDisplayText(of: heading),
                        sourceLine: heading.range?.lowerBound.line ?? 0
                    )
                )
            }
            return
        }

        for child in markup.children {
            collectOutline(child, into: &items)
        }
    }

    /// Recursively flattens an element's readable text content, discarding
    /// Markdown syntax markers (backticks, emphasis asterisks, link
    /// brackets/URLs) so headings read naturally in the outline sidebar.
    package static func plainDisplayText(of markup: Markup) -> String {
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
            combined += plainDisplayText(of: child)
        }
        return combined
    }

    /// 生成标题锚点用的文字：同 GitHub 取页面上显示出来的文字——行内代码计入，行内 HTML 标签与图片不计入，
    /// 公式取原文。
    package static func anchorText(of markup: Markup) -> String {
        switch markup {
        case let text as Text:
            return MarkdownInline.displayText(text.string, mathAsSource: true)
        case let inlineCode as InlineCode:
            return inlineCode.code
        case is SoftBreak:
            return " "
        case is LineBreak, is InlineHTML, is Image:
            return ""
        default:
            return markup.children.map(anchorText(of:)).joined()
        }
    }
}
