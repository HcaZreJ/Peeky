import Foundation
import UniformTypeIdentifiers

/// app 预览页面经 `peeky-file:` 地址读本机文件时的放行规则：只供图片，按扩展名认类型，
/// 给出回给 WebView 的 MIME 类型。Markdown、源码、网页等一律不供，页面里的链接点击由
/// `MarkdownLinkPolicy` 另行分流。
package enum MarkdownImageResource {
    /// 图片的 MIME 类型；不是图片时为 nil。
    package static func mimeType(forPath path: String) -> String? {
        let ext = (path as NSString).pathExtension.lowercased()
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext), type.conforms(to: .image) else { return nil }
        return type.preferredMIMEType ?? "application/octet-stream"
    }

    /// 单张图片的大小上限，与文件读取上限一致。
    package static let maximumBytes = PreviewBudget.maxPreviewBytes
}
