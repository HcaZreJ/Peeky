import Testing
@testable import PeekyCore

// MARK: - MarkdownAlert 隐藏样例：空白、紧贴文字、容器名查询

@Suite("Hidden_markdownAlert")
struct Hidden_markdownAlert {
    @Test("记号前后的空白去掉；只有空白的标题用默认标题")
    func test_markdownAlert_whitespace() {
        #expect(MarkdownAlert.marker("  [!NOTE]   ") == MarkdownAlert.Marker(kind: .note, title: "Note"))
        #expect(MarkdownAlert.marker("[!WARNING]+   ") == MarkdownAlert.Marker(kind: .warning, title: "Warning"))
    }

    @Test("记号后面紧贴文字的不是提示框")
    func test_markdownAlert_glued() {
        #expect(MarkdownAlert.marker("[!NOTE]extra") == nil)
    }

    @Test("容器名按同一张表认：认得的给出种类，认不出的 nil")
    func test_markdownAlert_kindForName() {
        #expect(MarkdownAlert.kind(forName: "Hint") == .tip)
        #expect(MarkdownAlert.kind(forName: "attention") == .warning)
        #expect(MarkdownAlert.kind(forName: "details") == nil)
    }
}
