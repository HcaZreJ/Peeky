# Markdown 扩展语法补齐（方案 A）

## 要做什么

Markdown 预览（app 与终端版）补齐「GitHub 网页上能正常显示的写法」，再加上本机常用、GitHub 不支持的三种：反斜杠括号公式、`[[双中括号链接]]`、`:::tip` 冒号提示框。另外修好链接、本地图片、标题跳转。分三批：

1. 链接与图片：app 能显示本地图片（相对路径、绝对路径、`file://`）；点链向其他文件的链接在 peeky 里打开；标题锚点用 GitHub 规则，`[见第二节](#第二节)` 能跳；终端版的 HTML 标签（注释隐藏、`<br>` 换行、`<details>` 显示摘要与内容、`<sup>` `<sub>` 等去掉标签只留文字）。
2. 脚注 `[^x]`、提示框 `> [!NOTE]` 五种与 `:::tip`、`[[双中括号链接]]`、emoji 短码 `:rocket:`。
3. 数学公式：`$…$`、`$$…$$`、` ```math `、`\(…\)`、`\[…\]`。

## 不做什么

`H~2~O` / `x^2^` 上下标写法、`==高亮==`、定义列表、缩写、`[TOC]`、文献引用 `[@key]`、行内脚注 `^[…]`、标题 `{#id}`。不换解析库（继续用 swift-markdown 0.8.0），不新增 SPM 依赖。

## 验收判据

- `~/Documents/coeval-task-sources/pharma-ra/pharma-ra-100-keywords.md`：正文显示上标编号、可点；文末编号来源列表，每条带 ↩ 可点回正文；app 与终端版都对。
- `~/.agents/skills/interface-design/references/book-cases.md` 的 44 张相对路径图片在 app 里全部显示；`saas-cases.md` 的链接点了能打开。
- Claude Code 记忆文件里的 `[[名字]]` 点了打开同目录的 `名字.md`。
- 探针文档（每种写法一例）在 app 浅色、深色与终端版里逐项对得上上面三批的描述。
- 全量测试 0 失败；新增纯函数模块按 visible / hidden 双层 test-first。

## 已经决定的事项

- 用户 2026-12-04 原话：「A，做完且自己验收通过之前不用向我汇报了」。A 的内容：「GitHub 支持的全部补上，再加上 GitHub 不支持、但你本机用得较多的三种：反斜杠括号写法的数学公式（随美元符号公式一起做）、双中括号链接和冒号提示框。」「`H~2~O`、`x^2^` 这种上下标写法、高亮、定义列表等暂不做。」
- 分工（与会话「interface-design photo rendering」约定）：app 本地图片、链接判定、`.md` 链接在 peeky 里打开、标题锚点归本 plan；终端版多图段落（`MarkdownLayout` 的 `blockImage` / `imageLines`、`terminalImageVisible` 测试）归对方，分支 `feat/md-local-images`。
- 页内跳转判定：链接去掉 `#` 后面的部分后等于当前文档地址，就是页内跳转。
- app 文档基准地址用自定义 scheme `peeky-file:`（`URLComponents(scheme:path:)`，无 `//`）作 `loadHTMLString` 的 baseURL，`WKURLSchemeHandler` 只供图片类文件，大小上限 `PreviewBudget.maxPreviewBytes`；链接导航一律在策略里取消、由 app 分流；`file://` 图片地址渲染时改写成路径。页面加 CSP：文档里的 `<script>` 与事件属性不执行（防止恶意 md 借图片 scheme 读本机文件）。
- 扩展语法的识别写成 PeekyCore 里的纯函数，app 与终端版共用。解析前做一遍保持行号不变的预处理（公式、脚注定义、`:::` 容器），解析后在文字节点里认脚注引用、emoji、`[[ ]]`。
- 美元符号公式用 Pandoc 规则：开头 `$` 后不是空白，结尾 `$` 前不是空白、后面不紧跟数字；`\$` 是普通美元符号。
- app 公式用 KaTeX（MIT，构建脚本固定版本与校验和下载，产物 checked-in），只在文档含公式时注入。终端版独立成行的公式画成图（沿用 Mermaid 的后台辅助程序），画不出来或终端不能显示图片时显示源码；行内公式转成 Unicode 文字。

## 否决方案

- 换 md4c / swift-markdownkit / markdown-it：换库要重写两套显示代码，md4c 还丢行号（调研报告结论，用户选 A 时接受）。
- 方案 B（只补 GitHub 支持的）、方案 C（全部扩展，含单波浪号下标）：用户选了 A。

## 工作单元

| 编号 | 内容 | 批次 |
|---|---|---|
| U1 | PeekyCore：`GitHubSlug`（从终端版移来共用）、`MarkdownLinkTarget`（链接分类：页内 / 本地文件 / 外部）、`MarkdownLinkPolicy` 改成按文档地址判断 | 1 |
| U2 | app：`peeky-file:` scheme 处理器、baseURL、`file://` 改写、CSP、标题 id 改 slug、大纲按 id 跳、链接点击分流（文本文件在 peeky 开、目录与其他文件交系统） | 1 |
| U3 | 终端版：链接打开本地文本文件进新标签（带锚点跳转）、HTML 标签处理 | 1 |
| U4 | PeekyCore：预处理（`:::` 容器转提示框、脚注定义抽出与引用编号、公式保护）与行内分段（脚注引用、emoji、`[[ ]]`）；emoji 对照表资源 | 2 |
| U5 | app：脚注、提示框、emoji、`[[ ]]` 的 HTML 与样式 | 2 |
| U6 | 终端版：脚注、提示框、emoji、`[[ ]]` 的排版 | 2 |
| U7 | PeekyCore：公式识别（并入 U4 的预处理）、LaTeX 转 Unicode（终端行内公式） | 3 |
| U8 | app：KaTeX 打包脚本与资源、公式渲染 | 3 |
| U9 | 终端版：独立公式画成图（辅助程序加公式模式） | 3 |
| U10 | 文档（PROJECT / PATTERNS / TECHSTACK / DEVFLOW）、issue #14 按 A 改写、全量测试、装 dev 版、app 浅深色与终端版验收、汇报 | 收尾 |

## Status

- 2026-12-04：plan 写成，worktree `.claude/worktrees/md-extensions`（分支 `feat/md-extensions`，基于 main 8e02f62）。
- U1 完成：`GitHubSlug`、`MarkdownLinkTarget`、`MarkdownLinkPolicy`（含 `peeky-file:` baseURL）、`MarkdownImageResource`，双层测试通过。
- U2 完成：app 图片处理器、baseURL、CSP、标题 slug id + `data-heading-index`、链接分流、跨文件锚点（按标题原文对到锚点）。冒烟（临时测试文件放在 `/tmp/md-ext-smoke/markdownWebSmoke.swift`，不进仓库；用法：拷进 `Tests/smoke/`，把 `markdownWebView` 临时改成非 private，`--filter Smoke_markdownWeb` 单独跑，跑完撤回）：book-cases 44/44 图显示；相对、`..`、绝对、`file://`、空格中文文件名都显示，文本文件、指向文本的符号链接、不存在的不显示；页内锚点、大纲、Mermaid、查找脚本在 CSP 下正常；点不存在的文件留在原页；点 `.md` 带锚点开新标签并滚到标题。全量 572 通过。PATTERNS 规定窗口测试必须同步，WebView 行为只能冒烟，不进测试集。
- U3 完成：终端版回车跟链接——本文锚点按标题原文也能跳；本机路径交后台查（文本文件开新标签并跳锚点，目录与图片等交系统，不存在时提示「找不到文件 …」）；标题锚点改用共用的 `GitHubSlug`；HTML 经 `HTMLText` 转文字（注释、脚本隐藏，`<details>` 摘要 ▸ 行，`<img>` 图片行，`<br>` 换行，其余标签只留文字）。kitty 冒烟通过（探针 `/tmp/md-ext-smoke/tui/a.md`）。全量 597 通过。
- U4–U6 完成（第二批）：PeekyCore 新增 `MarkdownExtensions`（预处理：脚注抽出编号、`:::` 容器转提示框）、`MarkdownInline`（文字切段：脚注引用、`[[ ]]`、裸网址与邮箱、emoji）、`MarkdownAlert`（提示框记号与别名表）、`EmojiShortcodes`（`scripts/gen-emoji-table.py` 从 gemoji 生成，MIT）。app：GitHub 结构的脚注区与提示框（Octicons 图标），裸网址改用共用规则（去掉 NSDataDetector）。终端版：`[n]` 跳文末、脚注首行的 `[n]` 跳回（回车只开行内第一个链接，网址仍可 ⌘ 点），提示框彩色竖条与标题。范围外加做：GitHub 的裸网址自动链接（验收文档的来源都是裸网址，终端版原来不识别）。冒烟：药政文档 app 224 处引用、94 条脚注，点引用与 ↩ 往返正常；终端版回车往返正常；探针文档 `/tmp/md-ext-smoke/probe/probe.md` 浅色深色截图（WebView 离屏截图，本机终端没有屏幕录制权限）与 GitHub 一致。临时冒烟文件 `/tmp/md-ext-smoke/batch2Smoke.swift`。全量 649 通过。
- U7 完成：公式识别并入预处理（`MarkdownMath`），公式原文以十六进制编进记号，swift-markdown 碰不到里面的 `*` `_` `\`；`LaTeXText` 把公式转成一行 Unicode（终端行内公式、标题纯文字）；缩进代码块、HTML 块里漏进的记号由渲染器还原成原文（`restoringTokens`）。app 已画成 `.peeky-math` 元素、带 `hasMath`，KaTeX 未接。误认把关：扫本机 1985 个含 `$` 的 Markdown（扫描用的临时测试 `/tmp/md-ext-smoke/mathScanSmoke.swift`，`SCAN_ROOTS=目录:目录` 指定范围），按扫出的误认在 Pandoc 规则外加了几条：`\[…\]` 只在独占一行（且像公式）或跨行时算，`\(1\)` 这种行首编号不算，`$` 公式不以 `)` `.` `:` 等开头、不以 `(` `:` `/` 中文标点等结尾、`+ - *` 结尾只在上下标里、内部没有反引号与双引号，第一个没转义的 `$` 不合格就不算。余下误认只有 bcrypt 哈希格式串 `$2b$`、`$5$salt$`（Pandoc、GitHub 同样会认，接受）。全量 679 通过。
- U8 完成：`scripts/build-katex-bundle.sh` 从 npm 下 KaTeX 0.19.1（MIT，sha512 校验），库后面接官方 copy-tex（复制公式得到 `$…$` 源码），CSS 里 20 个字体只留 woff2 并内嵌成 data: 地址（CSP 只放行 data: 字体），资源 `katex.min.js` 275 KB、`katex.min.css` 369 KB。`KaTeXBundle` 读资源；文档含公式时 app 注入脚本、页面带样式，宽公式横向滚动，写错的公式显示红色原文（颜色随深浅色）。⌘F 查找跳过 KaTeX 藏着的 MathML，不重复计数。标题锚点按公式原文算（与 GitHub 一致），大纲显示 Unicode 写法。冒烟（`/tmp/md-ext-smoke/mathSmoke.swift`，探针 `/tmp/md-ext-smoke/math/math.md`）：14 处公式全部排好，6 种 KaTeX 字体加载，钱数、`$B:$E`、写错的公式、缩进代码原样，浅深色截图正常。全量 682 通过。
- U9 完成：终端版单独成段的独立公式与 ` ```math ` 块交辅助程序 `peeky-mermaid` 画成图（源码文件扩展名 `.tex` 即公式模式，命令行不变；KaTeX display 模式，18px，文字色随明暗；先把 KaTeX 字体全部加载再截图——只等 `document.fonts.ready` 会缺字形）。画好前、画不出来（公式写错）、终端不能显示图片时显示源码（代码块底色）；复制图得到公式原文。`MarkdownDiagramSource` 加种类，公式的键与 Mermaid 图分开、Mermaid 图的键不变。行内 Unicode 补了矩阵括号、上标星号、括号内侧去空格。kitty 冒烟（深色、浅色）三个独立公式都成图，辅助程序单跑的 PNG 浅深色目测完整。全量 691 通过。
- U10 进行中：四份文档与 README 已改写（待两遍审读后提交）；全量 691 通过；dev 版已装（`~/Applications/Peeky Dev.app`，`peek` 指向它）。终验（冒烟文件 `/tmp/md-ext-smoke/finalSmoke.swift` 加前三批的冒烟一起跑，7 项全过）：药政文档 app 224 处引用、94 条脚注，点引用与 ↩ 往返正常，终端版回车往返正常；book-cases 44/44 图显示；saas-cases 94 个链接按策略分流无一出错（46 个外链交浏览器、46 个图片交系统、2 个文本在 peeky 开，目标文件都存在）；记忆文件（memory 已清空，用备份包 `~/Documents/claude-memory-backup-2026-12-04.tar.gz` 解到 `/tmp/md-ext-smoke/memfix`）的 `[[名字]]` 点了打开同目录文件，目标不存在时留在原页；探针与公式文档浅深色截图正常；装好的终端版公式成图、探针逐项正常。与 `feat/md-local-images` 试合：终端排版代码一处、DEVFLOW 一处冲突，都是两边各加一段、保留两边即可。
- U10 完成：文档改写经两遍审读后提交；issue #14 按方案 A 改写（正文草稿 `/tmp/md-ext-smoke/issue14.md`）。收尾时发现遗漏：GitHub 还会把 ` ```geojson ` / ` ```topojson ` 画成地图、` ```stl ` 画成 3D 模型，调研报告与本 plan 都没列，没有做；本机 Markdown 里 0 篇用到，建议合并时另开 issue，已在 #14 写明待定。
- 2026-12-07：`feat/md-local-images` 已合进 main（#65，78033dd）。本分支并入新 main（合并提交 6eb0e36，冲突两处按预期解：段落分支先判独立公式再交 `imageParagraph`，DEVFLOW 两条都保留），全量 695 通过，kitty 冒烟 book-cases 多图与公式图都正常，dev 版已重装。
- 待用户批准合并到 main（汇报里的甲 / 丙；乙已不适用）。合并后：勾 #14 各项并关闭，按用户意见为地图 / 3D 模型写法开 issue，删除本 plan。
