import Testing
@testable import PeekyCore

// MARK: - MarkdownAlert 可见样例
//
// 引用块第一行是 `[!NOTE]` 这类记号时是提示框：GitHub 的五种（NOTE、TIP、IMPORTANT、WARNING、CAUTION），
// 大小写不限；记号后面的文字是自定义标题（Obsidian 写法）。常见的别名（info、danger 等）归到五种之一，
// 标题默认用别名本身；认不出的记号不是提示框。

@Suite("Visible_markdownAlert")
struct Visible_markdownAlert {
    @Test("GitHub 的五种，标题用 GitHub 的英文名")
    func test_markdownAlert_githubKinds() {
        #expect(MarkdownAlert.marker("[!NOTE]") == MarkdownAlert.Marker(kind: .note, title: "Note"))
        #expect(MarkdownAlert.marker("[!TIP]") == MarkdownAlert.Marker(kind: .tip, title: "Tip"))
        #expect(MarkdownAlert.marker("[!IMPORTANT]") == MarkdownAlert.Marker(kind: .important, title: "Important"))
        #expect(MarkdownAlert.marker("[!WARNING]") == MarkdownAlert.Marker(kind: .warning, title: "Warning"))
        #expect(MarkdownAlert.marker("[!CAUTION]") == MarkdownAlert.Marker(kind: .caution, title: "Caution"))
    }

    @Test("小写记号、自定义标题、Obsidian 折叠记号")
    func test_markdownAlert_obsidianForms() {
        #expect(MarkdownAlert.marker("[!tip] Pro move") == MarkdownAlert.Marker(kind: .tip, title: "Pro move"))
        #expect(MarkdownAlert.marker("[!note]- Folded") == MarkdownAlert.Marker(kind: .note, title: "Folded"))
    }

    @Test("别名归到五种之一，标题用别名")
    func test_markdownAlert_aliases() {
        #expect(MarkdownAlert.marker("[!INFO]") == MarkdownAlert.Marker(kind: .note, title: "Info"))
        #expect(MarkdownAlert.marker("[!danger]") == MarkdownAlert.Marker(kind: .caution, title: "Danger"))
        #expect(MarkdownAlert.marker("[!success]") == MarkdownAlert.Marker(kind: .tip, title: "Success"))
    }

    @Test("认不出的记号、记号不在开头都不是提示框")
    func test_markdownAlert_notAlerts() {
        #expect(MarkdownAlert.marker("[!FOO]") == nil)
        #expect(MarkdownAlert.marker("text [!NOTE]") == nil)
        #expect(MarkdownAlert.marker("[NOTE]") == nil)
    }
}
