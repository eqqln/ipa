#!/usr/bin/env bash
# 极跃输入法一键编译（macOS / GitHub Actions）
# 产出未签名 JiyueIME.ipa：宿主 App + PlugIns/JiyueKeyboard.appex
# 兼容 iOS 13.0 ~ 最新，全系 iPhone / iPad
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APPDIR="$ROOT/JiyueIME"
BUILD="$APPDIR/build"

echo "===== [1/5] 生成 Xcode 工程 ====="
cd "$APPDIR"
xcodegen generate --spec project.yml

echo "===== [2/5] 编译归档（不签名，arm64）====="
rm -rf "$BUILD/JiyueIME.xcarchive"
xcodebuild \
  -project "$APPDIR/JiyueIME.xcodeproj" \
  -scheme JiyueIME \
  -configuration Release \
  -sdk iphoneos \
  -archivePath "$BUILD/JiyueIME.xcarchive" \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  IPHONEOS_DEPLOYMENT_TARGET=13.0 \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  EXPANDED_CODE_SIGN_IDENTITY="" \
  clean archive

echo "===== [3/5] 组装 Payload 与键盘扩展 ====="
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

APP_PLIST="$APP/Info.plist"
EXT="$APP/PlugIns/JiyueKeyboard.appex"
EXT_PLIST="$EXT/Info.plist"

# 补齐 Xcode 标准 PkgInfo，部分签名工具与系统 Bundle 校验依赖此文件
printf 'APPL????' > "$APP/PkgInfo"
printf 'XPC????' > "$EXT/PkgInfo"

# 装手机桌面 App 图标（1024 主图及全尺寸，干净无「AI 生成」字幕）
ICON_SRC="$APPDIR/Resources/icons"
if [ -d "$ICON_SRC" ]; then
  cp "$ICON_SRC"/*.png "$APP/"
  /usr/libexec/PlistBuddy -c 'Delete :CFBundleIcons' "$APP_PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons dict' "$APP_PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons:CFBundlePrimaryIcon dict' "$APP_PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName string AppIcon' "$APP_PLIST"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles array' "$APP_PLIST"
  for base in Icon-20 Icon-29 Icon-40 Icon-60 Icon-76 Icon-83.5; do
    /usr/libexec/PlistBuddy -c "Add :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconFiles: string $base" "$APP_PLIST"
  done
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIcons:CFBundlePrimaryIcon:UIPrerenderedIcon bool false' "$APP_PLIST"
fi

# 清掉所有 _CodeSignature，交给全能签统一深度重签，避免嵌套签名不一致导致键盘不显示
find "$APP" -name '_CodeSignature' -type d -prune -exec rm -rf {} +
find "$APP" -name 'CodeResources' -type f -delete

echo "===== [4/5] 校验宿主与键盘扩展 ====="
test -f "$EXT/JiyueKeyboard" || { echo "键盘扩展可执行文件缺失"; exit 1; }
test -f "$APP/JiyueIME" || { echo "宿主可执行文件缺失"; exit 1; }

echo "宿主 BundleID: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PLIST")"
echo "宿主 PackageType: $(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$APP_PLIST")"
echo "宿主最低系统: $(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$APP_PLIST")"
echo "扩展 BundleID: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$EXT_PLIST")"
echo "扩展 PackageType: $(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$EXT_PLIST")"
echo "扩展最低系统: $(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$EXT_PLIST")"
echo "扩展 PointID: $(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' "$EXT_PLIST")"
PRINCIPAL="$(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPrincipalClass' "$EXT_PLIST")"
echo "扩展 PrincipalClass: $PRINCIPAL"
echo "扩展 PrimaryLanguage: $(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionAttributes:PrimaryLanguage' "$EXT_PLIST")"
echo "扩展 IsASCIICapable: $(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionAttributes:IsASCIICapable' "$EXT_PLIST")"
echo "扩展 PrefersRightToLeft: $(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionAttributes:PrefersRightToLeft' "$EXT_PLIST")"
echo "扩展 RequestsOpenAccess: $(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionAttributes:RequestsOpenAccess' "$EXT_PLIST")"

if ! (strings "$EXT/JiyueKeyboard" 2>/dev/null | grep -q "$PRINCIPAL") && ! grep -a -q "$PRINCIPAL" "$EXT/JiyueKeyboard"; then
  echo "扩展入口类 $PRINCIPAL 未编入二进制"; exit 1
fi
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$EXT_PLIST")" = "XPC!" || { echo "扩展 PackageType 错误"; exit 1; }
test "$(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' "$EXT_PLIST")" = "com.apple.keyboard-service" || { echo "扩展注册点错误"; exit 1; }
HOST_BID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PLIST")"
EXT_BID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$EXT_PLIST")"
case "$EXT_BID" in "$HOST_BID".*) ;; *) echo "扩展 BundleID 未以宿主 BundleID 开头，iOS 将拒绝加载键盘"; exit 1;; esac
lipo -info "$APP/JiyueIME" | grep -q 'arm64' || { echo "宿主缺少 arm64"; exit 1; }
lipo -info "$EXT/JiyueKeyboard" | grep -q 'arm64' || { echo "扩展缺少 arm64"; exit 1; }
echo "校验通过：宿主与键盘扩展同属 ${HOST_BID}，arm64，无残留签名"

OPEN_ACCESS="$(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionAttributes:RequestsOpenAccess' "$EXT_PLIST")"
test "$OPEN_ACCESS" = "false" || { echo "标准版 RequestsOpenAccess 必须为 false"; exit 1; }

cd "$BUILD"
zip -qry JiyueIME.ipa Payload

# 同源编译产出「完全访问版」：独立 BundleID，避免与标准版撞包后键盘列表里不出现；开启 RequestsOpenAccess 支持键盘内语音
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier com.jiyue.ime2026.full' "$APP_PLIST"
/usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName 极跃输入法·完全访问' "$APP_PLIST"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier com.jiyue.ime2026.full.keyboard' "$EXT_PLIST"
/usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName 极跃输入法·完全访问' "$EXT_PLIST"
/usr/libexec/PlistBuddy -c 'Set :NSExtension:NSExtensionAttributes:RequestsOpenAccess true' "$EXT_PLIST"
/usr/libexec/PlistBuddy -c 'Delete :NSMicrophoneUsageDescription' "$EXT_PLIST" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Delete :NSSpeechRecognitionUsageDescription' "$EXT_PLIST" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :NSMicrophoneUsageDescription string 极跃输入法需要麦克风权限，用于在键盘内直接语音输入' "$EXT_PLIST"
/usr/libexec/PlistBuddy -c 'Add :NSSpeechRecognitionUsageDescription string 极跃输入法使用语音识别，把说的话直接转成文字，不离开当前应用' "$EXT_PLIST"
FULL_HOST="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PLIST")"
FULL_EXT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$EXT_PLIST")"
case "$FULL_EXT" in "$FULL_HOST".*) ;; *) echo "完全访问版扩展 BundleID 未以宿主开头"; exit 1;; esac
echo "完全访问版 宿主=$FULL_HOST 扩展=$FULL_EXT 显示名=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$EXT_PLIST")"
zip -qry JiyueIME_完全访问.ipa Payload

echo "===== [5/5] 完成 ====="
ls -lh "$BUILD/JiyueIME.ipa" "$BUILD/JiyueIME_完全访问.ipa"
echo "产物: $BUILD/JiyueIME.ipa"
echo "产物: $BUILD/JiyueIME_完全访问.ipa"
