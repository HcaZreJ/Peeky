import Foundation
import PeekyCore
import WebKit

/// Markdown 预览页面里 `peeky-file:` 地址的读取：页面的基准地址是文档自己的 `peeky-file:/…`，
/// 相对路径、绝对路径的图片都解析成这个 scheme，经这里读出本机文件。只供图片
/// （`MarkdownImageResource.mimeType`），超过上限、不存在、不是图片的一律回失败；文件在后台读，
/// 回主线程交给 WebView。WebView 先停掉的请求不再回数据（对已停止的请求回调会抛异常）。
@MainActor
final class MarkdownImageSchemeHandler: NSObject, WKURLSchemeHandler {
    private var activeTasks: [ObjectIdentifier: any WKURLSchemeTask] = [:]

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url,
              let mimeType = MarkdownImageResource.mimeType(forPath: url.path)
        else {
            urlSchemeTask.didFailWithError(URLError(.resourceUnavailable))
            return
        }
        let id = ObjectIdentifier(urlSchemeTask)
        activeTasks[id] = urlSchemeTask
        let path = url.path
        Task.detached(priority: .userInitiated) { [weak self] in
            let data = Self.readImage(atPath: path)
            await self?.finish(id, url: url, mimeType: mimeType, data: data)
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        activeTasks[ObjectIdentifier(urlSchemeTask)] = nil
    }

    private func finish(_ id: ObjectIdentifier, url: URL, mimeType: String, data: Data?) {
        guard let task = activeTasks.removeValue(forKey: id) else { return }
        guard let data else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        task.didReceive(URLResponse(url: url, mimeType: mimeType, expectedContentLength: data.count, textEncodingName: nil))
        task.didReceive(data)
        task.didFinish()
    }

    /// 读一张图：不存在、是目录、超过上限，或经符号链接指到非图片文件时为 nil。
    nonisolated private static func readImage(atPath requestedPath: String) -> Data? {
        let path = URL(fileURLWithPath: requestedPath).resolvingSymlinksInPath().path
        guard MarkdownImageResource.mimeType(forPath: path) != nil,
              let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType != .typeDirectory,
              let size = attributes[.size] as? Int, size <= MarkdownImageResource.maximumBytes
        else { return nil }
        return FileManager.default.contents(atPath: path)
    }
}
