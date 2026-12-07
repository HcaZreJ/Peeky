import AppKit
import PeekyCore
import WebKit

/// 辅助程序 `peeky-mermaid` 的入口：解析命令行，画完退出。
public enum PeekyMermaidMain {
    @MainActor
    public static func run() -> Never {
        switch MermaidRenderJob.parse(CommandLine.arguments) {
        case let .success(job):
            MermaidRenderProcess.run(job)
        case let .failure(error):
            FileHandle.standardError.write(Data("peeky-mermaid: \(error.message) [\(error.code)]\n".utf8))
            exit(64)
        }
    }
}

/// 不开窗口、不出 Dock 图标，在不上屏的窗口里用 WKWebView 逐张画 Mermaid 图与独立公式（KaTeX，display
/// 模式，文字颜色随明暗），按窗口的 backing scale（Retina 上 2 倍）截成透明底 PNG 写到输出路径，全部画完退出。
///
/// 它是单独的辅助程序，打包在 `Peeky.app/Contents/Helpers/`：放在 `Contents/MacOS/` 里时系统把它当成
/// 正在运行的 Peeky，`peek --app`（`open -a Peeky.app`）的打开请求会送到它这里丢掉。
///
/// 退出码：0 全部画出；1 有图画不出来（它的 PNG 不写，原因写进 stderr；公式写错也算）；2 找不到要用的
/// mermaid.js 或 KaTeX；3 超时；64 命令行不对。
@MainActor
final class MermaidRenderProcess: NSObject, WKNavigationDelegate {
    /// 画图的栏宽（CSS 像素），同 app Markdown 正文栏（980 减左右各 24 的内边距）：
    /// 宽图缩到这个宽度，与 app 里看到的一样。
    static let columnWidth: CGFloat = 932
    /// 图高超过这么多（CSS 像素）时按比例缩小截图，免得出几万像素高的 PNG。
    static let maximumHeight: CGFloat = 4096
    static let timeout: DispatchTimeInterval = .seconds(20)

    private static func pageHTML(mathCSS: String?) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8">\
        <style>html,body{margin:0;background:transparent}#host{width:\(Int(columnWidth))px}\
        #host .peeky-math-image{display:inline-block;width:max-content;padding:6px;font-size:18px}\
        #host .katex-display{margin:0}</style>\
        \(mathCSS.map { "<style>\($0)</style>" } ?? "")\
        </head><body><div id="host"></div></body></html>
        """
    }

    /// 公式的文字颜色：GitHub 正文色（深色 #e6edf3、浅色 #1f2328）。
    private var mathColor: String {
        job.appearance == .dark ? "#e6edf3" : "#1f2328"
    }

    /// 清掉上一张留下的临时节点，把一条公式按 display 模式排进 #host（写错时抛错），把 KaTeX 的字体全部
    /// 加载完（`document.fonts.ready` 在字体还没开始加载时就已兑现，靠不住），
    /// 返回公式块的包围盒（CSS 像素，含一圈内边距，免得字形边缘被裁掉）。
    private static let mathScript = """
        document.querySelectorAll('body > :not(#host)').forEach(function(e){e.remove();});
        const host=document.getElementById('host');
        host.innerHTML='';
        const box=document.createElement('div');
        box.className='peeky-math-image';
        box.style.color=color;
        host.appendChild(box);
        katex.render(source,box,{displayMode:true,throwOnError:true});
        await Promise.all([...document.fonts].map(function(f){return f.load().catch(function(){});}));
        await document.fonts.ready;
        const r=box.getBoundingClientRect();
        return [r.x,r.y,r.width,r.height];
        """

    /// 清掉上一张留下的临时节点，画一张图放进 #host，返回 SVG 的包围盒（CSS 像素）。
    private static let renderScript = """
        document.querySelectorAll('body > :not(#host)').forEach(function(e){e.remove();});
        mermaid.initialize(JSON.parse(options));
        const host=document.getElementById('host');
        host.innerHTML='';
        const result=await mermaid.render(id,source);
        host.innerHTML=result.svg;
        const box=host.querySelector('svg').getBoundingClientRect();
        return [box.x,box.y,box.width,box.height];
        """

    private struct RenderFailure: Error {
        let code: String
        let message: String
    }

    private let job: MermaidRenderJob
    private let mathCSS: String?
    private let window: NSWindow
    private let webView: WKWebView

    /// 跑完任务后退出进程，不返回。只读任务里用得到的库：有图才要 mermaid.js，有公式才要 KaTeX。
    static func run(_ job: MermaidRenderJob) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let needsMermaid = job.diagrams.contains { !$0.isMath }
        let needsMath = job.diagrams.contains(where: \.isMath)
        let mermaid = needsMermaid ? MermaidDiagram.loadLibrary() : nil
        let math = needsMath ? KaTeXBundle.load() : nil
        if needsMermaid, mermaid == nil {
            writeError("找不到 mermaid.js 资源 [library_missing]")
            exit(2)
        }
        if needsMath, math == nil {
            writeError("找不到 KaTeX 资源 [library_missing]")
            exit(2)
        }
        let process = MermaidRenderProcess(job: job, mermaid: mermaid, math: math)
        process.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
            writeError("超过 20 秒没画完 [timeout]")
            exit(3)
        }
        app.run()
        exit(0)
    }

    private init(job: MermaidRenderJob, mermaid: String?, math: KaTeXBundle.Library?) {
        self.job = job
        mathCSS = math?.css
        let configuration = WKWebViewConfiguration()
        // 库走注入脚本，不内联进 HTML（库里的 `<!--` 之类会干扰 HTML 解析）
        for library in [mermaid, math?.script].compactMap({ $0 }) {
            configuration.userContentController.addUserScript(
                WKUserScript(source: library, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
            )
        }
        let frame = NSRect(x: 0, y: 0, width: Self.columnWidth, height: 600)
        webView = WKWebView(frame: frame, configuration: configuration)
        webView.setValue(false, forKey: "drawsBackground")
        window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = webView
        super.init()
        webView.navigationDelegate = self
    }

    private func start() {
        webView.loadHTMLString(Self.pageHTML(mathCSS: mathCSS), baseURL: nil)
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated {
            startRendering()
        }
    }

    private func startRendering() {
        Task { await renderAll() }
    }

    private func renderAll() async {
        var failed = false
        for (index, diagram) in job.diagrams.enumerated() {
            do {
                let png = try await render(diagram, id: "peeky-diagram-\(index)")
                try png.write(to: diagram.output)
            } catch {
                failed = true
                try? FileManager.default.removeItem(at: diagram.output)
                let failure = error as? RenderFailure ?? RenderFailure(code: "render_failed", message: Self.describe(error))
                Self.writeError("\(diagram.source.path): \(failure.message) [\(failure.code)]")
            }
        }
        exit(failed ? 1 : 0)
    }

    private func render(_ diagram: MermaidRenderJob.Diagram, id: String) async throws -> Data {
        guard let source = try? String(contentsOf: diagram.source, encoding: .utf8) else {
            throw RenderFailure(code: "source_unreadable", message: "读不了源码文件")
        }
        let value: Any?
        if diagram.isMath {
            value = try await webView.callAsyncJavaScript(
                Self.mathScript,
                arguments: ["source": source, "color": mathColor],
                contentWorld: .page
            )
        } else {
            let options = MermaidDiagram.initializeOptionsJSON(appearance: job.appearance)
            value = try await webView.callAsyncJavaScript(
                Self.renderScript,
                arguments: ["source": source, "options": options, "id": id],
                contentWorld: .page
            )
        }
        guard let numbers = value as? [NSNumber], numbers.count == 4 else {
            throw RenderFailure(code: "no_svg", message: diagram.isMath ? "KaTeX 没有排出公式" : "mermaid 没有画出 SVG")
        }
        let box = numbers.map { CGFloat($0.doubleValue) }
        let width = ceil(box[2])
        let height = ceil(box[3])
        guard width > 0, height > 0 else {
            throw RenderFailure(code: "empty_svg", message: "画出的图是空的")
        }
        // 窗口撑到整张图都在视口里，截图才不被裁掉
        window.setContentSize(NSSize(width: max(Self.columnWidth, box[0] + width), height: box[1] + height))
        let configuration = WKSnapshotConfiguration()
        configuration.rect = CGRect(x: box[0], y: box[1], width: width, height: height)
        configuration.snapshotWidth = NSNumber(value: Double(width * min(1, Self.maximumHeight / height)))
        configuration.afterScreenUpdates = true
        let image = try await webView.takeSnapshot(configuration: configuration)
        var rect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil),
              let png = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
        else {
            throw RenderFailure(code: "encode_failed", message: "截图编不成 PNG")
        }
        return png
    }

    /// JS 抛错时 WebKit 只给一句「A JavaScript exception occurred」，mermaid 的原因在 userInfo 里。
    private static func describe(_ error: Error) -> String {
        let info = (error as NSError).userInfo
        guard let message = info["WKJavaScriptExceptionMessage"] as? String else { return error.localizedDescription }
        return message.split(separator: "\n").joined(separator: " ")
    }

    private static func writeError(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }
}
