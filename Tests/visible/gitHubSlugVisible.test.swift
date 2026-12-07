import Testing
@testable import PeekyCore

// MARK: - GitHubSlug 可见样例
//
// GitHub 的标题锚点：小写；只留字母、数字、组合附加符、`_`、`-` 与半角空格；每个半角空格换成 `-`；
// 同一文档里重名的标题从第二个起加 -1、-2。

@Suite("Visible_gitHubSlug")
struct Visible_gitHubSlug {
    @Test("英文标题：小写，空格换成 -")
    func test_gitHubSlug_english() {
        #expect(GitHubSlug.slug("Hello World") == "hello-world")
    }

    @Test("中文标题保留汉字，空格换成 -")
    func test_gitHubSlug_chinese() {
        #expect(GitHubSlug.slug("第一节 标题") == "第一节-标题")
    }

    @Test("标点去掉：问号、括号、点、撇号")
    func test_gitHubSlug_punctuationRemoved() {
        #expect(GitHubSlug.slug("What's new? (v2.0)") == "whats-new-v20")
    }

    @Test("中文标点去掉，- 与 _ 保留，每个空格各换一个 -")
    func test_gitHubSlug_cjkPunctuationAndHyphens() {
        #expect(GitHubSlug.slug("一、背景：概述") == "一背景概述")
        #expect(GitHubSlug.slug("API_key - setup") == "api_key---setup")
    }

    @Test("emoji 去掉，留下它后面的空格")
    func test_gitHubSlug_emojiRemoved() {
        #expect(GitHubSlug.slug("🚀 Launch") == "-launch")
    }

    @Test("重名标题从第二个起加 -1、-2")
    func test_gitHubSlug_duplicatesNumbered() {
        var generator = GitHubSlug.Generator()
        let slugs = ["Setup", "Setup", "Setup"].map { generator.next(for: $0) }
        #expect(slugs == ["setup", "setup-1", "setup-2"])
    }

    @Test("加了后缀仍撞上已有锚点时在撞上的那个后面继续加")
    func test_gitHubSlug_suffixCollision() {
        var generator = GitHubSlug.Generator()
        let slugs = ["a", "a", "a-1"].map { generator.next(for: $0) }
        #expect(slugs == ["a", "a-1", "a-1-1"])
    }

    @Test("链接里 # 后面的部分对到标题锚点：原样、转小写、按规则转换依次去找，百分号编码先解开")
    func test_gitHubSlug_resolve() {
        let anchors: Set<String> = ["second-part", "faq", "第二节"]
        #expect(GitHubSlug.resolve("faq", among: anchors) == "faq")
        #expect(GitHubSlug.resolve("FAQ", among: anchors) == "faq")
        #expect(GitHubSlug.resolve("Second%20Part", among: anchors) == "second-part")
        #expect(GitHubSlug.resolve("%E7%AC%AC%E4%BA%8C%E8%8A%82", among: anchors) == "第二节")
        #expect(GitHubSlug.resolve("missing", among: anchors) == nil)
    }
}
