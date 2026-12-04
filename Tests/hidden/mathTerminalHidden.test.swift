import Foundation
import Testing
@testable import PeekyCore
@testable import PeekTUI

// MARK: - 终端版独立公式隐藏样例：夹在文字里的、引用块里的、画不出来的、跨行源码

private let cell = PixelSize(width: 10, height: 20)
private let base = URL(fileURLWithPath: "/docs", isDirectory: true)

private func rendering(_ markdown: String, diagrams: [String: MermaidImage] = [:]) -> MarkdownRendering {
    MarkdownLayout.render(markdown, width: 44, theme: .dark, images: MarkdownImageContext(cell: cell, baseDirectory: base, diagrams: diagrams))
}

private func rowText(_ row: MarkdownRow) -> String {
    row.spans.map(\.text).joined()
}

@Suite("Hidden_mathTerminal")
struct Hidden_mathTerminal {
    @Test("夹在文字里的 $$…$$ 转成 Unicode，不画图")
    func displayMathInsideTextStaysText() {
        let laidOut = rendering("Long: $$\\alpha^2$$ end")
        #expect(laidOut.diagramSources.isEmpty)
        #expect(laidOut.rows.contains { rowText($0).contains("Long: α² end") })
    }

    @Test("引用块里的独立公式也画，图不超过引用块里的宽度")
    func displayMathInQuote() throws {
        let key = MarkdownDiagramSource.key(code: "x", appearance: .dark, kind: .math)
        let laidOut = rendering("> $$x$$", diagrams: [key: MermaidImage(path: "/tmp/q.png", size: PixelSize(width: 2000, height: 100))])
        let image = try #require(laidOut.rows.first { $0.image != nil }?.image)
        #expect(image.columns <= 40)
    }

    @Test("画不出来（尺寸为空）：显示源码，跨行公式每行一行")
    func unreadableShowsMultilineSource() {
        let tex = "a = 1 \\\\\nb = 2"
        let key = MarkdownDiagramSource.key(code: tex, appearance: .dark, kind: .math)
        let laidOut = rendering("$$\n\(tex)\n$$", diagrams: [key: MermaidImage(path: "/tmp/u.png", size: .unreadable)])
        #expect(!laidOut.rows.contains { $0.image != nil })
        #expect(laidOut.rows.contains { rowText($0).contains("a = 1 \\\\") })
        #expect(laidOut.rows.contains { rowText($0).contains("b = 2") })
    }
}
