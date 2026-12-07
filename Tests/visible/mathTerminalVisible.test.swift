import Foundation
import Testing
@testable import PeekyCore
@testable import PeekTUI

// MARK: - 终端版独立公式可见样例
//
// 单独成段的独立公式（`$$…$$`、独占一行的 `\[…\]`）与 ```math 代码块在能显示图片时画成图：先按源码显示
// （铺代码块底色），同时记下要画的公式（种类 math，键与 Mermaid 图分开）；画好后排成占位符行，复制得到
// 公式原文。不能显示图片、画不出来时一直显示源码。行内公式转成 Unicode 文字，不画图。

private let cell = PixelSize(width: 10, height: 20)
private let base = URL(fileURLWithPath: "/docs", isDirectory: true)
private let tex = "\\int_0^1 x\\,dx"
private let source = "intro\n\n$$\n\(tex)\n$$\n\ntext $x^2$ here"

private func rendering(_ markdown: String = source, diagrams: [String: MermaidImage] = [:]) -> MarkdownRendering {
    MarkdownLayout.render(markdown, width: 44, theme: .dark, images: MarkdownImageContext(cell: cell, baseDirectory: base, diagrams: diagrams))
}

private func rowText(_ row: MarkdownRow) -> String {
    row.spans.map(\.text).joined()
}

@Suite("Visible_mathTerminal")
struct Visible_mathTerminal {
    @Test("还没画好：独立公式按源码显示（代码块底色），记下要画的公式；行内公式转成 Unicode，不记")
    func pendingMathShowsSource() throws {
        let laidOut = rendering()
        let sourceRow = try #require(laidOut.rows.first { rowText($0).contains(tex) })
        #expect(sourceRow.fill?.style.background == MarkdownTheme.dark.codeBlockBackground)
        #expect(laidOut.rows.contains { rowText($0).contains("text x² here") })
        let key = MarkdownDiagramSource.key(code: tex, appearance: .dark, kind: .math)
        #expect(laidOut.diagramSources == [MarkdownDiagramSource(key: key, code: tex, appearance: .dark, kind: .math)])
    }

    @Test("画好了：排成占位符行，复制得到公式原文；```math 代码块同样")
    func renderedMathBecomesImage() throws {
        let key = MarkdownDiagramSource.key(code: tex, appearance: .dark, kind: .math)
        let images = [key: MermaidImage(path: "/tmp/m.png", size: PixelSize(width: 200, height: 40))]
        for markdown in [source, "intro\n\n```math\n\(tex)\n```"] {
            let laidOut = rendering(markdown, diagrams: images)
            let imageRows = laidOut.rows.filter { $0.image != nil }
            #expect(imageRows.count == 2)
            #expect(!laidOut.rows.contains { rowText($0).contains(tex) })
            let first = try #require(laidOut.rows.firstIndex { $0.image != nil })
            let selection = TextSelection(anchor: TextPoint(line: first, column: 0), head: TextPoint(line: first + 1, column: 30))
            #expect(SelectionText.markdownText(selection, rows: laidOut.rows) == tex)
        }
    }

    @Test("不能显示图片：一直显示源码，不记要画的公式")
    func noImagesShowsSource() {
        let laidOut = MarkdownLayout.render(source, width: 44, theme: .dark)
        #expect(laidOut.diagramSources.isEmpty)
        #expect(laidOut.rows.contains { rowText($0).contains(tex) })
    }

    @Test("公式与 Mermaid 图的键分开：同样的源码，种类不同键不同")
    func keyDependsOnKind() {
        #expect(MarkdownDiagramSource.key(code: tex, appearance: .dark, kind: .math) != MarkdownDiagramSource.key(code: tex, appearance: .dark))
        #expect(MarkdownDiagramSource.key(code: tex, appearance: .dark, kind: .mermaid) == MarkdownDiagramSource.key(code: tex, appearance: .dark))
    }
}
