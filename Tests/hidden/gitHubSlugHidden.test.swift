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
}
