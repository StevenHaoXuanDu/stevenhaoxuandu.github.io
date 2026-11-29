#!/usr/bin/env bash
# 把 Swift Package 编译并打包成独立的 macOS .app
# 用法：./scripts/build_app.sh            → 当前架构
#       ./scripts/build_app.sh universal  → Apple Silicon + Intel 通用版
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP_NAME="ETS2 本体优化器"
EXEC_NAME="ETS2Optimizer"
BUNDLE_ID="io.github.ets2macoptimizer"
VERSION="1.0.0"
OUT="$ROOT/build"
APP="$OUT/$APP_NAME.app"

if [[ "$(uname)" != "Darwin" ]]; then
  echo "错误：只能在 macOS 上构建（需要 Xcode 或 Command Line Tools）。" >&2
  exit 1
fi

if [[ "${1:-}" == "universal" ]]; then
  echo "▶ 编译通用二进制（arm64 + x86_64）…"
  swift build -c release --arch arm64 --arch x86_64 --product "$EXEC_NAME"
  BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/$EXEC_NAME"
else
  echo "▶ 编译 $(uname -m) 版本…"
  swift build -c release --product "$EXEC_NAME"
  BIN="$(swift build -c release --show-bin-path)/$EXEC_NAME"
fi

echo "▶ 打包 $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXEC_NAME"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleExecutable</key><string>$EXEC_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
  <key>NSHumanReadableCopyright</key><string>非官方工具，与 SCS Software 无关。</string>
</dict>
</plist>
PLIST

# 可选图标：放一张 1024x1024 的 icon.png 到 Resources/ 目录即可自动生成
if [[ -f "$ROOT/Resources/icon.png" ]]; then
  ICONSET="$OUT/AppIcon.iconset"
  rm -rf "$ICONSET"; mkdir -p "$ICONSET"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$ROOT/Resources/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$ROOT/Resources/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist"
fi

echo "▶ Ad-hoc 签名"
codesign --force --deep --sign - "$APP"
codesign --verify --verbose "$APP"

echo "▶ 生成 zip"
(cd "$OUT" && rm -f "ETS2-Optimizer.zip" && ditto -c -k --keepParent "$APP_NAME.app" "ETS2-Optimizer.zip")

echo
echo "✅ 完成：$APP"
echo "   首次打开如提示“无法验证开发者”：右键 → 打开，或运行"
echo "   xattr -dr com.apple.quarantine \"$APP\""
