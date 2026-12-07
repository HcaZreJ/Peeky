import Foundation
import Testing
@testable import PeekyCore
@testable import PeekTUI

// MARK: - Markdown 视图可见样例
//
// 打开 Markdown 时按当前宽度排好版，并发出代码块高亮请求；高亮结果回来后按当前宽度重排。
// 回车打开光标行上的第一个链接：文档内锚点跳到对应标题，其余交给系统打开（相对路径带上文档目录）。
// 重排后光标停在同一个源文件行；状态栏的 Ln 是源文件行号。

private let source = """
# Guide

See [install](#install-steps) or [site](https://example.com).

## Install steps

```py
print(1)
```
"""

private func markdownState(width: Int = 40, rows: Int = 30) -> TUIState {
    var state = TUIState(size: TerminalSize(columns: width, rows: rows), document: .loading(path: "guide.md"))
    let document = OpenedDocument(
        header: DocumentHeader(displayPath: "guide.md", details: ""),
        store: LineStore(source),
        presentation: .markdown,
        markdown: MarkdownLayout.render(source, width: width, theme: .dark),
        baseDirectory: URL(fileURLWithPath: "/docs")
    )
    _ = TUIReducer.reduce(&state, .loaded(document, generation: state.generation))
    return state
}

private func markdownDocument(_ text: String, path: String, width: Int = 40) -> OpenedDocument {
    OpenedDocument(
        header: DocumentHeader(displayPath: path, details: ""),
        store: LineStore(text),
        presentation: .markdown,
        markdown: MarkdownLayout.render(text, width: width, theme: .dark),
        baseDirectory: URL(fileURLWithPath: "/docs")
    )
}

private let linkSource = """
# Guide

[other](other%20doc.md#Second%20Part)

[self](#Install%20Steps)

[same](guide.md#install-steps)

[site](https://example.com)

## Install steps

text
"""

/// /docs/guide.md 已读入（终端 40×12，标题离开头足够远，跳过去光标要动）。
private func linkState() -> TUIState {
    var state = TUIState(size: TerminalSize(columns: 40, rows: 12), document: .loading(path: "guide.md"))
    state.activeFile = URL(fileURLWithPath: "/docs/guide.md")
    _ = TUIReducer.reduce(&state, .loaded(markdownDocument(linkSource, path: "guide.md"), generation: state.generation))
    return state
}

private func pressEnter(on text: String, _ state: inout TUIState) throws -> [TUIEffect] {
    state.viewport.cursor = try #require(rowIndex(state, containing: text))
    return TUIReducer.reduce(&state, .input(.key(KeyPress(key: .enter))))
}

private func rowIndex(_ state: TUIState, containing text: String) -> Int? {
    guard case let .loaded(document) = state.document else { return nil }
    return document.markdown?.rows.firstIndex { $0.spans.map(\.text).joined().contains(text) }
}

@Suite("Visible_markdownView")
struct Visible_markdownView {
    @Test("打开 Markdown 发出代码块高亮请求")
    func loadingRequestsCodeHighlighting() {
        var state = TUIState(size: TerminalSize(columns: 40, rows: 30), document: .loading(path: "guide.md"))
        let document = OpenedDocument(
            header: DocumentHeader(displayPath: "guide.md", details: ""),
            store: LineStore(source),
            presentation: .markdown,
            markdown: MarkdownLayout.render(source, width: 40, theme: .dark)
        )
        #expect(TUIReducer.reduce(&state, .loaded(document, generation: state.generation)) == [.highlightMarkdownCode(generation: state.generation, source: source)])
    }

    @Test("回车：文档内锚点跳到对应标题；外部链接交给系统打开")
    func enterActivatesLinks() throws {
        var state = markdownState()
        let linkRow = try #require(rowIndex(state, containing: "See install"))
        state.viewport.cursor = linkRow
        let effects = TUIReducer.reduce(&state, .input(.key(KeyPress(key: .enter))))
        #expect(effects.isEmpty)
        #expect(state.viewport.cursor == rowIndex(state, containing: "Install steps"))

        guard case var .loaded(document) = state.document else { Issue.record("not loaded"); return }
        var rows = try #require(document.markdown?.rows)
        rows[linkRow].links = ["https://example.com"]
        document.markdown?.rows = rows
        state.document = .loaded(document)
        state.viewport.cursor = linkRow
        #expect(TUIReducer.reduce(&state, .input(.key(KeyPress(key: .enter)))) == [.open(target: "https://example.com", baseDirectory: URL(fileURLWithPath: "/docs"))])
    }

    @Test("按新宽度重排后，光标停在同一个源文件行")
    func relayoutKeepsSourceLine() throws {
        var state = markdownState(width: 40)
        let codeRow = try #require(rowIndex(state, containing: "print(1)"))
        state.viewport.cursor = codeRow
        guard case let .loaded(before) = state.document else { Issue.record("not loaded"); return }
        let sourceLine = before.sourceLine(forLine: codeRow)
        _ = TUIReducer.reduce(&state, .resized(TerminalSize(columns: 20, rows: 30)))
        _ = TUIReducer.reduce(&state, .markdownLaidOut(MarkdownLayout.render(source, width: 20, theme: .dark), generation: state.generation))
        guard case let .loaded(after) = state.document else { Issue.record("not loaded"); return }
        #expect(after.markdown?.width == 20)
        #expect(after.sourceLine(forLine: state.viewport.cursor) == sourceLine)
    }

    @Test("代码块高亮回来后按当前宽度发出重排")
    func codeTokensTriggerRelayout() {
        var state = markdownState(width: 40)
        let tokens: [Int: [[HighlightedToken]]] = [0: [[HighlightedToken(text: "print(1)", colorHex: "#dcdcaa")]]]
        let effects = TUIReducer.reduce(&state, .markdownCodeHighlighted(tokens, generation: state.generation))
        #expect(effects == [.layoutMarkdown(generation: state.generation, source: source, width: 40, codeTokens: tokens, appearance: .dark)])
    }

    @Test("围栏语言名换算成 shiki 语言", arguments: [
        ("py", "python"), ("python", "python"), ("Shell", "bash"), ("ts", "typescript"), ("rust", nil), (nil, nil),
    ] as [(String?, String?)])
    func fenceLanguage(fence: String?, expected: String?) {
        #expect(CodeFenceLanguage.shikiLanguage(for: fence) == expected)
    }

    @Test("状态栏的 Ln 是源文件行号")
    func statusShowsSourceLine() throws {
        var state = markdownState()
        state.viewport.cursor = try #require(rowIndex(state, containing: "print(1)"))
        let frame = FrameRenderer.render(state)
        #expect(frame.rowText(29).contains("Ln 8/9"))
    }

    @Test("回车：链到本机文件的先交后台查文件在不在（路径相对文档目录、解开百分号编码）")
    func enterOnLocalFileLink() throws {
        var state = linkState()
        #expect(try pressEnter(on: "other", &state) == [.inspectLinkedFile(path: "/docs/other doc.md", anchor: "Second Part")])
    }

    @Test("回车：本文锚点写成标题原文也能跳；指向本文件自己的链接在本文跳")
    func enterOnAnchorsInSameDocument() throws {
        var state = linkState()
        let heading = try #require(rowIndex(state, containing: "Install steps"))
        #expect(try pressEnter(on: "self", &state).isEmpty)
        #expect(state.viewport.cursor == heading)
        #expect(try pressEnter(on: "same", &state).isEmpty)
        #expect(state.viewport.cursor == heading)
    }

    @Test("查到是文本文件：开新标签，读入后光标落在锚点对应的标题")
    func linkedTextFileOpensInNewTabAtAnchor() throws {
        var state = linkState()
        let effects = TUIReducer.reduce(&state, .linkedFileInspected(path: "/docs/other.md", anchor: "Second Part", kind: .file))
        #expect(state.tabs.count == 2)
        #expect(state.activeFile?.path == "/docs/other.md")
        #expect(effects.contains { if case let .load(url, _, _, _, _, _, _) = $0 { url.path == "/docs/other.md" } else { false } })
        let other = "# Other\n\n" + (1...30).map { "line \($0)" }.joined(separator: "\n\n") + "\n\n## Second Part\n\nhere"
        _ = TUIReducer.reduce(&state, .loaded(markdownDocument(other, path: "other.md"), generation: state.generation))
        #expect(state.viewport.cursor == rowIndex(state, containing: "Second Part"))
    }

    @Test("查到是图片或目录交系统打开；不存在时提示，不开标签")
    func linkedNonTextFiles() {
        var state = linkState()
        #expect(TUIReducer.reduce(&state, .linkedFileInspected(path: "/docs/pic.png", anchor: nil, kind: .file)) == [.open(target: "file:///docs/pic.png", baseDirectory: nil)])
        #expect(TUIReducer.reduce(&state, .linkedFileInspected(path: "/docs/assets", anchor: nil, kind: .directory)) == [.open(target: "file:///docs/assets/", baseDirectory: nil)])
        _ = TUIReducer.reduce(&state, .linkedFileInspected(path: "/docs/gone.md", anchor: nil, kind: .missing))
        #expect(state.toast == "找不到文件 gone.md")
        #expect(state.tabs.count == 1)
    }

    @Test("回车：正文的脚注编号跳到文末那条脚注；脚注第一行回车跳回正文引用处")
    func footnoteJumpAndBack() throws {
        let filler = (1...20).map { "line \($0)" }.joined(separator: "\n\n")
        let text = "Claim[^a].\n\n\(filler)\n\n[^a]: Source https://x.gov"
        var state = TUIState(size: TerminalSize(columns: 60, rows: 12), document: .loading(path: "notes.md"))
        _ = TUIReducer.reduce(&state, .loaded(markdownDocument(text, path: "notes.md", width: 60), generation: state.generation))
        let claim = try #require(rowIndex(state, containing: "Claim"))
        let note = try #require(rowIndex(state, containing: "Source"))
        state.viewport.cursor = claim
        #expect(TUIReducer.reduce(&state, .input(.key(KeyPress(key: .enter)))).isEmpty)
        #expect(state.viewport.cursor == note)
        #expect(TUIReducer.reduce(&state, .input(.key(KeyPress(key: .enter)))).isEmpty)
        #expect(state.viewport.cursor == claim)
    }
}
