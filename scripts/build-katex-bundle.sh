#!/usr/bin/env bash
# 重新生成 Sources/PeekyCore/Resources/katex.min.js 与 katex.min.css（Markdown 里的数学公式用它排版）。
#
# 从 npm 仓库下载固定版本的 KaTeX 发布包（MIT），按 npm 记录的 sha512 校验，取出 dist/katex.min.js（后面接上
# contrib/copy-tex.min.js）与 dist/katex.min.css；CSS 里每个字体只留 woff2 一种，并改写成 data: 地址内嵌
# （页面的内容安全策略只放行 data: 字体）。幂等，不需要 Node。
# 升级：改下面两行（integrity 取自 `npm view katex@<版本> dist.integrity`），再运行本脚本。
set -euo pipefail

KATEX_VERSION="0.19.1"
KATEX_INTEGRITY="sha512-jG8uKntjSEcm2EpQOh0XturpPuuC9r3Sq5HLHdsFdWZT27E672SF19QEi+of0/YeOy15lDgRhKvr5614uRrEfA=="

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RESOURCES="$ROOT_DIR/Sources/PeekyCore/Resources"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

TARBALL="$WORK_DIR/katex.tgz"
curl --fail --silent --show-error --location \
  "https://registry.npmjs.org/katex/-/katex-$KATEX_VERSION.tgz" -o "$TARBALL"

actual="sha512-$(openssl dgst -sha512 -binary "$TARBALL" | base64)"
if [[ "$actual" != "$KATEX_INTEGRITY" ]]; then
  echo "katex-$KATEX_VERSION.tgz 校验不符：期望 $KATEX_INTEGRITY，实际 $actual" >&2
  exit 1
fi

tar -xzf "$TARBALL" -C "$WORK_DIR" package/dist/katex.min.js package/dist/katex.min.css package/dist/fonts \
  package/dist/contrib/copy-tex.min.js
# 库后面接上官方的 copy-tex 扩展：复制选区里的公式时得到 `$…$` 源码
{
  cat "$WORK_DIR/package/dist/katex.min.js"
  printf '\n;'
  cat "$WORK_DIR/package/dist/contrib/copy-tex.min.js"
  printf '\n'
} > "$RESOURCES/katex.min.js"

# src:url(fonts/X.woff2) format("woff2"),url(fonts/X.woff) format("woff"),url(fonts/X.ttf) format("truetype")
# → src:url(data:font/woff2;base64,…) format("woff2")
FONTS_DIR="$WORK_DIR/package/dist/fonts" perl -MMIME::Base64 -0pe '
  sub inline_font {
    my ($name) = @_;
    open(my $fh, "<:raw", "$ENV{FONTS_DIR}/$name") or die "读不到字体 $name\n";
    local $/;
    my $data = <$fh>;
    return "src:url(data:font/woff2;base64," . encode_base64($data, "") . ") format(\"woff2\")";
  }
  s{src:url\(fonts/([^)]+\.woff2)\) format\("woff2"\)(?:,url\([^)]+\) format\("[^"]+"\))*}{inline_font($1)}ge;
' "$WORK_DIR/package/dist/katex.min.css" > "$RESOURCES/katex.min.css"

if grep -q 'url(fonts/' "$RESOURCES/katex.min.css"; then
  echo "katex.min.css 里还有没内嵌的字体地址" >&2
  exit 1
fi

echo "$RESOURCES/katex.min.js ($(wc -c < "$RESOURCES/katex.min.js" | tr -d ' ') bytes)"
echo "$RESOURCES/katex.min.css ($(wc -c < "$RESOURCES/katex.min.css" | tr -d ' ') bytes, KaTeX $KATEX_VERSION)"
