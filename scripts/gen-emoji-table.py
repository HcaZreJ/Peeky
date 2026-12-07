"""从 GitHub 的 gemoji（MIT 许可）数据生成 Sources/PeekyCore/EmojiShortcodes.swift。

表里每行是「短码<TAB>emoji」，短码就是 GitHub 认的 `:rocket:` 冒号中间那段（gemoji 的 aliases），
按短码排序。GitHub 自带的图片表情（`:octocat:` 之类，没有 Unicode 字符）不收。
幂等：同一份输入生成同一份输出。

用法：
    curl -o /tmp/emoji.json https://raw.githubusercontent.com/github/gemoji/master/db/emoji.json
    uv run --no-project python scripts/gen-emoji-table.py /tmp/emoji.json
"""
import json
import pathlib
import sys

OUTPUT = pathlib.Path(__file__).resolve().parent.parent / "Sources/PeekyCore/EmojiShortcodes.swift"


def pairs(entries: list[dict]) -> list[tuple[str, str]]:
    table: dict[str, str] = {}
    for entry in entries:
        emoji = entry.get("emoji")
        if not emoji:
            continue
        for alias in entry.get("aliases", []):
            table.setdefault(alias, emoji)
    return sorted(table.items())


def render(rows: list[tuple[str, str]]) -> str:
    body = "\n".join(f"{alias}\t{emoji}" for alias, emoji in rows)
    return f'''// 由 scripts/gen-emoji-table.py 从 github/gemoji 的 db/emoji.json 生成（gemoji 为 MIT 许可，
// Copyright (c) 2019 GitHub, Inc.）。不要手改，重新生成。

/// GitHub 认的 emoji 短码（`:rocket:` 冒号中间那段）对应的 emoji，共 {len(rows)} 个。
package enum EmojiShortcodes {{
    /// 短码 → emoji。第一次用到时从下面的表解析一次。
    package static let table: [String: String] = {{
        var table: [String: String] = [:]
        table.reserveCapacity({len(rows)})
        for line in source.split(separator: "\\n") {{
            guard let tab = line.firstIndex(of: "\\t") else {{ continue }}
            table[String(line[..<tab])] = String(line[line.index(after: tab)...])
        }}
        return table
    }}()

    private static let source = """
{body}
"""
}}
'''


def main() -> None:
    entries = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
    OUTPUT.write_text(render(pairs(entries)), encoding="utf-8")
    print(f"wrote {OUTPUT}")


if __name__ == "__main__":
    main()
