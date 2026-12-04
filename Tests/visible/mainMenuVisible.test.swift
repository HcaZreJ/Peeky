import Testing
import AppKit
@testable import PeekyKit
@testable import PeekyCore

// 文本框里的 ⌘V / ⌘X / ⌘Z 靠菜单栏里对应的菜单项生效：没有这一项，打开面板的「前往文件夹」路径框
// 和 ⌘F 查找栏的搜索框按快捷键都没反应，只能右键粘贴。这里查 Edit 菜单把这几个快捷键交给当前
// 焦点所在的控件，并且查看文件的正文区依旧只读：粘贴、剪切在正文里置灰。

@MainActor
private func editMenu() throws -> NSMenu {
    _ = NSApplication.shared
    let mainMenu = AppDelegate().makeMainMenu()
    let editItem = try #require(mainMenu.items.first { $0.submenu?.title == "Edit" })
    return try #require(editItem.submenu)
}

@MainActor
private func item(in menu: NSMenu, key: String, modifiers: NSEvent.ModifierFlags) -> NSMenuItem? {
    menu.items.first {
        $0.keyEquivalent == key
            && $0.keyEquivalentModifierMask.intersection(.deviceIndependentFlagsMask) == modifiers
    }
}

@MainActor
@Suite struct Visible_mainMenu {
    @Test func textEditingShortcutsGoToTheFocusedControl() throws {
        let menu = try editMenu()
        let expected = [
            (key: "z", modifiers: [.command], action: "undo:"),
            (key: "z", modifiers: [.command, .shift], action: "redo:"),
            (key: "x", modifiers: [.command], action: "cut:"),
            (key: "c", modifiers: [.command], action: "copy:"),
            (key: "v", modifiers: [.command], action: "paste:"),
            (key: "a", modifiers: [.command], action: "selectAll:")
        ] as [(key: String, modifiers: NSEvent.ModifierFlags, action: String)]

        for shortcut in expected {
            let found = try #require(
                item(in: menu, key: shortcut.key, modifiers: shortcut.modifiers),
                "Edit 菜单缺 \(shortcut.action) 的快捷键"
            )
            #expect(found.action.map(NSStringFromSelector) == shortcut.action)
            // target 为 nil：动作沿响应链送到当前焦点控件（面板路径框、查找框、正文）。
            #expect(found.target == nil)
        }
    }

    @Test func fileContentStaysReadOnlyForPasteAndCut() throws {
        let menu = try editMenu()
        let paste = try #require(item(in: menu, key: "v", modifiers: [.command]))
        let cut = try #require(item(in: menu, key: "x", modifiers: [.command]))

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("mainMenuVisibleTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("notes.txt")
        try "第一行\n第二行".write(to: url, atomically: true, encoding: .utf8)

        let controller = PreviewWindowController()
        let window = try #require(controller.window)
        controller.open(url: url)
        window.contentView?.layoutSubtreeIfNeeded()

        let textView = try #require(firstTextView(in: window))
        textView.setSelectedRange(NSRange(location: 0, length: 3))
        #expect(textView.validateMenuItem(paste) == false)
        #expect(textView.validateMenuItem(cut) == false)
    }
}

@MainActor
private func firstTextView(in window: NSWindow) -> DropTextView? {
    func walk(_ view: NSView) -> DropTextView? {
        if let match = view as? DropTextView { return match }
        for child in view.subviews {
            if let found = walk(child) { return found }
        }
        return nil
    }
    return window.contentView.flatMap(walk)
}
