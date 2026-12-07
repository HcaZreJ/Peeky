import Testing
@testable import PeekyCore

@Suite("Hidden_gitHubSlug")
struct Hidden_gitHubSlug {
    @Test("带重音的字母保留并转小写")
    func test_gitHubSlug_accentsKept() {
        #expect(GitHubSlug.slug("Café Über") == "café-über")
    }

    @Test("数字保留，制表符与其他空白去掉")
    func test_gitHubSlug_digitsAndTabs() {
        #expect(GitHubSlug.slug("Step\t2 of 10") == "step2-of-10")
    }

    @Test("全部是标点时得到空串")
    func test_gitHubSlug_allPunctuation() {
        #expect(GitHubSlug.slug("?!...") == "")
    }

    @Test("反引号、星号等 Markdown 记号已在纯文本里去掉；剩下的 # 与 / 也去掉")
    func test_gitHubSlug_symbolsRemoved() {
        #expect(GitHubSlug.slug("C# / F# notes") == "c--f-notes")
    }

    @Test("日文与韩文保留")
    func test_gitHubSlug_japaneseKorean() {
        #expect(GitHubSlug.slug("概要 개요") == "概要-개요")
    }

    @Test("不同生成器互不影响；同一生成器空标题也编号")
    func test_gitHubSlug_generatorScopes() {
        var first = GitHubSlug.Generator()
        var second = GitHubSlug.Generator()
        #expect(first.next(for: "Intro") == "intro")
        #expect(second.next(for: "Intro") == "intro")
        #expect(first.next(for: "?") == "")
        #expect(first.next(for: "!") == "-1")
    }

    @Test("空的 # 不对到任何锚点，哪怕文档里有全是标点、锚点为空串的标题")
    func test_gitHubSlug_resolveEmpty() {
        #expect(GitHubSlug.resolve("", among: ["", "a"]) == nil)
    }

    @Test("已带重名后缀的锚点原样对上；按规则转换后的写法也对上")
    func test_gitHubSlug_resolveSuffixedAndPunctuated() {
        let anchors: Set<String> = ["setup", "setup-1", "whats-new-v20"]
        #expect(GitHubSlug.resolve("setup-1", among: anchors) == "setup-1")
        #expect(GitHubSlug.resolve("What's new? (v2.0)", among: anchors) == "whats-new-v20")
    }

    @Test("坏的百分号编码按原文去找")
    func test_gitHubSlug_resolveBadPercentEncoding() {
        #expect(GitHubSlug.resolve("100%", among: ["100"]) == "100")
    }
}
