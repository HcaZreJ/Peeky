import Foundation

/// markdown WebView 链接点击的导航决策：WebView 永远停留在当前文档，只有跳到本文某处的锚点在页内滚动；
/// 本机文件交 app 决定在 peeky 里开还是交系统，其余地址交系统默认程序。
///
/// app 把文档的绝对路径做成 `peeky-file:` 地址（`baseURL(forDocumentAt:)`）交给 WebView 当基准地址，
/// 相对路径的图片与链接据此解析成 `peeky-file:/…`；图片经 app 的 scheme 处理器读出，链接点击在这里分流。
public enum MarkdownLinkPolicy {
    /// 文档基准地址与本地图片地址用的 scheme。
    public static let documentScheme = "peeky-file"

    /// decidePolicyFor 的去向。
    public enum Decision: Equatable {
        /// 在 WebView 内继续导航（程序性加载 / 跳到本文某处的锚点）。
        case allow
        /// 静默取消（无法解析的目标，或指向当前文档本身、不带锚点的链接）。
        case cancel
        /// 取消页内导航，改用系统默认程序（浏览器 / 邮件…）打开。
        case openExternally(URL)
        /// 取消页内导航，由 app 打开这个本机文件（`file:` 地址）；`anchor` 是 `#` 后面的部分，已解百分号编码。
        case openLocalFile(URL, anchor: String?)
    }

    /// 文档的基准地址：`peeky-file:` 加绝对路径（没有 `//`，空格与中文按百分号编码）。
    public static func baseURL(forDocumentAt fileURL: URL) -> URL? {
        var components = URLComponents()
        components.scheme = documentScheme
        components.path = fileURL.standardizedFileURL.path
        return components.url
    }

    /// 纯决策核心。`isLinkActivated == false`（loadHTMLString 等程序性加载）一律放行。用户点击的链接：
    /// 去掉 `#` 后面的部分后等于当前文档地址（`documentURL`；nil 时文档地址是 `about:blank`）且带锚点的，
    /// 留在页内滚动；`peeky-file:` 与 `file:` 地址是本机文件；其余 `about:` 目标（相对路径对 about:blank
    /// 解析的产物）无处可去、静默取消；其余合法 URL 交系统默认程序打开。
    public static func decision(for url: URL?, isLinkActivated: Bool, documentURL: URL? = nil) -> Decision {
        guard isLinkActivated else { return .allow }
        guard let url else { return .cancel }
        let current = documentURL?.absoluteString ?? "about:blank"
        if withoutFragment(url) == withoutFragment(current) {
            return url.fragment == nil ? .cancel : .allow
        }
        switch url.scheme?.lowercased() {
        case "about":
            return .cancel
        case documentScheme, "file":
            let anchor = url.fragment.flatMap { $0.isEmpty ? nil : ($0.removingPercentEncoding ?? $0) }
            return .openLocalFile(URL(fileURLWithPath: url.path), anchor: anchor)
        default:
            return .openExternally(url)
        }
    }

    private static func withoutFragment(_ url: URL) -> String {
        withoutFragment(url.absoluteString)
    }

    private static func withoutFragment(_ address: String) -> String {
        String(address.prefix { $0 != "#" }).lowercased()
    }
}
