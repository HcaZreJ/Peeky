import Testing
@testable import PeekyCore

// MARK: - MarkdownImageResource 可见样例
//
// 预览页面只能经 peeky-file: 读到本机图片：按扩展名认图片，给出 MIME 类型；其他文件一律不给。

@Suite("Visible_markdownImageResource")
struct Visible_markdownImageResource {
    @Test("常见图片给出 MIME 类型，扩展名不分大小写")
    func test_markdownImageResource_images() {
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/a.png") == "image/png")
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/b.JPG") == "image/jpeg")
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/c.gif") == "image/gif")
    }

    @Test("Markdown、源码、网页、没有扩展名的文件不给")
    func test_markdownImageResource_nonImages() {
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/a.md") == nil)
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/id_rsa") == nil)
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/index.html") == nil)
    }
}
