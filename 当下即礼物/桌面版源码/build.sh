#!/bin/zsh
# Build the local menu-bar application on Apple Silicon with Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
app="../当下即礼物.app"
bundle="$app/Contents"
# Keep the bundle keys in sync with Theme.rawValue and filenames with Theme.title.
typeset -A pages=(
  Lights    "圣诞 · 雪松.html"
  Fireworks "春节 · 烟花.html"
  Valentine "情人节 · 双星.html"
)
for page in "${pages[@]}"; do
  [[ -r "../$page" ]] || { printf '无法读取壁纸文件：%s\n' "$page" >&2; exit 1; }
done
if [[ -e "$app" ]] && [[ "$(plutil -extract CFBundleIdentifier raw -o - "$bundle/Info.plist" 2>/dev/null || true)" != "local.shuhao.ThePresent" ]]; then
  printf '同名应用已存在，请先核对它的来源。\n' >&2
  exit 1
fi
cache="${TMPDIR:-/private/tmp}/PresentSwiftModules"
mkdir -p "$cache"
plutil -lint Info.plist
xcrun swiftc -swift-version 6 -O -target arm64-apple-macos14.0 -module-cache-path "$cache" main.swift -o "$cache/Present"
mkdir -p "$bundle/MacOS" "$bundle/Resources"
cp Info.plist "$bundle/Info.plist"
cp AppIcon.icns "$bundle/Resources/AppIcon.icns"
for resource page in "${(@kv)pages}"; do
  cp "../$page" "$bundle/Resources/$resource.html"
done
cp "$cache/Present" "$bundle/MacOS/Present"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
printf '%s\n' "已生成 $app"
