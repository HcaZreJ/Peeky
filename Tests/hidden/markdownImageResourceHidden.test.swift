import Testing
@testable import PeekyCore

@Suite("Hidden_markdownImageResource")
struct Hidden_markdownImageResource {
    @Test("SVG、WebP、HEIC 也是图片")
    func test_markdownImageResource_moreImages() {
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/a.svg") == "image/svg+xml")
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/a.webp") == "image/webp")
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/a.heic") != nil)
    }

    @Test("PDF、JSON、压缩包、隐藏文件不给")
    func test_markdownImageResource_moreNonImages() {
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/a.pdf") == nil)
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/a.json") == nil)
        #expect(MarkdownImageResource.mimeType(forPath: "/tmp/a.zip") == nil)
        #expect(MarkdownImageResource.mimeType(forPath: "/Users/x/.ssh/config") == nil)
    }

    @Test("上限等于文件读取上限")
    func test_markdownImageResource_limit() {
        #expect(MarkdownImageResource.maximumBytes == PreviewBudget.maxPreviewBytes)
    }
}
