import Foundation

/// 引用块第一行的提示框记号：GitHub 的 `> [!NOTE]` 五种，大小写不限；记号后面的文字是自定义标题
/// （Obsidian 的写法，`[!tip]- 标题` 里表示折叠的 `-` / `+` 忽略）。常见别名（info、danger 等）归到
/// 五种之一，标题默认用别名本身；认不出的记号不是提示框。`:::tip` 容器的预处理也查这张表。
package enum MarkdownAlert {
    package enum Kind: String, CaseIterable, Sendable {
        case note, tip, important, warning, caution

        /// GitHub 显示的标题
        package var githubTitle: String {
            rawValue.prefix(1).uppercased() + rawValue.dropFirst()
        }
    }

    package struct Marker: Equatable, Sendable {
        package var kind: Kind
        package var title: String

        package init(kind: Kind, title: String) {
            self.kind = kind
            self.title = title
        }
    }

    private static let kindsByName: [String: Kind] = {
        var table: [String: Kind] = [:]
        let groups: [(Kind, [String])] = [
            (.note, ["note", "info", "todo", "abstract", "summary", "tldr", "example", "quote", "cite"]),
            (.tip, ["tip", "hint", "success", "check", "done"]),
            (.important, ["important", "question", "help", "faq"]),
            (.warning, ["warning", "attention"]),
            (.caution, ["caution", "danger", "error", "failure", "fail", "missing", "bug"]),
        ]
        for (kind, names) in groups {
            for name in names { table[name] = kind }
        }
        return table
    }()

    /// 记号名（`NOTE`、`info`、`danger`…）归到哪一种；认不出时 nil。
    package static func kind(forName name: String) -> Kind? {
        kindsByName[name.lowercased()]
    }

    /// 引用块第一行是不是提示框记号；是的话给出种类与标题。
    package static func marker(_ firstLine: String) -> Marker? {
        let line = firstLine.trimmingCharacters(in: .whitespaces)
        guard line.hasPrefix("[!"), let close = line.firstIndex(of: "]") else { return nil }
        let name = String(line[line.index(line.startIndex, offsetBy: 2)..<close])
        guard let kind = kind(forName: name) else { return nil }
        var rest = line[line.index(after: close)...]
        if rest.first == "+" || rest.first == "-" { rest = rest.dropFirst() }
        guard rest.first.map(\.isWhitespace) ?? true else { return nil }
        let title = rest.trimmingCharacters(in: .whitespaces)
        guard title.isEmpty else { return Marker(kind: kind, title: title) }
        let defaultTitle = name.lowercased() == kind.rawValue
            ? kind.githubTitle
            : name.prefix(1).uppercased() + name.dropFirst().lowercased()
        return Marker(kind: kind, title: defaultTitle)
    }
}
