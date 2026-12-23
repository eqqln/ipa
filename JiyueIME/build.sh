#!/usr/bin/env bash
# 极跃输入法一键编译（macOS / GitHub Actions）
# 产出未签名 JiyueIME.ipa：宿主 App + PlugIns/JiyueKeyboard.appex
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APPDIR="$ROOT/JiyueIME"
BUILD="$APPDIR/build"

echo "===== [1/4] 生成 Xcode 工程 ====="
cd "$APPDIR"
xcodegen generate --spec project.yml

echo "===== [2/4] 编译归档（不签名）====="
rm -rf "$BUILD/JiyueIME.xcarchive"
xcodebuild \
  -project "$APPDIR/JiyueIME.xcodeproj" \
  -scheme JiyueIME \
  -configuration Release \
  -sdk iphoneos \
  -archivePath "$BUILD/JiyueIME.xcarchive" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  EXPANDED_CODE_SIGN_IDENTITY="" \
  clean archive

echo "===== [3/4] 打包 IPA 并校验键盘扩展 ====="
rm -rf "$BUILD/Payload" "$BUILD/JiyueIME.ipa"
mkdir -p "$BUILD/Payload"
cp -R "$BUILD/JiyueIME.xcarchive/Products/Applications/JiyueIME.app" "$BUILD/Payload/"
APP="$BUILD/Payload/JiyueIME.app"
mkdir -p "$APP/PlugIns"

if [ ! -d "$APP/PlugIns/JiyueKeyboard.appex" ]; then
  APPEX="$(find "$BUILD/JiyueIME.xcarchive" -name 'JiyueKeyboard.appex' -type d | head -1 || true)"
  if [ -z "$APPEX" ]; then
    APPEX="$(find "$APPDIR/build" -name 'JiyueKeyboard.appex' -type d | head -1 || true)"
  fi
  test -n "$APPEX" || { echo "找不到 JiyueKeyboard.appex"; exit 1; }
  cp -R "$APPEX" "$APP/PlugIns/"
fi

rm -rf "$APP/_CodeSignature"
/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' "$APP/PlugIns/JiyueKeyboard.appex/Info.plist"
ls -lh "$APP/PlugIns/JiyueKeyboard.appex/JiyueKeyboard"

cd "$BUILD"
zip -qry JiyueIME.ipa Payload

echo "===== [4/4] 完成 ====="
ls -lh "$BUILD/JiyueIME.ipa"
echo "产物: $BUILD/JiyueIME.ipa"
