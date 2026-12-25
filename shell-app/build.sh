#!/usr/bin/env bash
# ============================================================
#  IPA 插件注入壳 App 一键编译脚本（macOS / GitHub Actions）
#  产出：未签名 IPAShell.ipa —— 下载后用全能签重签安装
#  内置：7 个插件 dylib（AppLock/AdBlock/AuthGuard/BrandKit/
#        AntiDebug/AntiCrash/SwipeBack）+ 授权验证插件
#
#  本地运行：  cd shell-app && bash build.sh
#  GitHub：    由 .github/workflows/build.yml 自动调用
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"       # 项目根目录
APPDIR="$ROOT/shell-app"
RESOURCES="$APPDIR/Resources"
PLUGDIR="$RESOURCES/Plugins"
BUILD="$APPDIR/build"

echo "===== [1/6] 编译授权验证插件 dylib (tweak/VerifyPlugin.m) ====="
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
mkdir -p "$RESOURCES"
clang -dynamiclib \
  -arch arm64 \
  -isysroot "$SDK" \
  -miphoneos-version-min=15.0 \
  -fobjc-arc \
  -framework UIKit \
  -framework Foundation \
  -framework Security \
  "$ROOT/tweak/VerifyPlugin.m" \
  -o "$RESOURCES/VerifyPlugin.dylib"
file "$RESOURCES/VerifyPlugin.dylib"

echo "===== [2/6] 校验内置 7 个插件 dylib ====="
mkdir -p "$PLUGDIR"
EXPECT="AppLock.dylib AdBlock.dylib AuthGuard.dylib BrandKit.dylib AntiDebug.dylib AntiCrash.dylib SwipeBack.dylib"
MISSING=0
for f in $EXPECT; do
  if [ -f "$PLUGDIR/$f" ]; then
    printf '  ✓ %-18s %8s bytes  %s\n' "$f" "$(stat -f%z "$PLUGDIR/$f" 2>/dev/null || stat -c%s "$PLUGDIR/$f")" "$(file -b "$PLUGDIR/$f" | cut -c1-40)"
  else
    echo "  ✗ 缺失: $f"; MISSING=1
  fi
done
if [ "$MISSING" = "1" ]; then
  echo "❌ 内置插件不全，终止"; exit 1
fi

# ad-hoc 签名：未签名 dylib 被注入后 dyld 会拒绝加载
if command -v codesign >/dev/null 2>&1; then
  echo "对全部 dylib 做 ad-hoc 签名…"
  codesign -f -s - --preserve-metadata=entitlements "$RESOURCES/VerifyPlugin.dylib" || \
    echo "⚠️ VerifyPlugin ad-hoc 签名失败"
  for f in $EXPECT; do
    codesign -f -s - --preserve-metadata=entitlements "$PLUGDIR/$f" || \
      echo "⚠️ $f ad-hoc 签名失败"
  done
fi

echo "===== [3/6] 生成 Xcode 工程 (xcodegen) ====="
cd "$APPDIR"
if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate --spec project.yml
else
  echo "xcodegen 未安装，请先执行: brew install xcodegen"
  exit 1
fi

echo "===== [4/6] 编译归档（不签名）====="
rm -rf "$BUILD/IPAShell.xcarchive"
xcodebuild \
  -project "$APPDIR/IPAShell.xcodeproj" \
  -scheme IPAShell \
  -configuration Release \
  -sdk iphoneos \
  -archivePath "$BUILD/IPAShell.xcarchive" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGN_IDENTITY="" \
  clean archive

echo "===== [5/6] 打包为未签名 IPA ====="
rm -rf "$BUILD/Payload" "$BUILD/IPAShell.ipa"
mkdir -p "$BUILD/Payload"
cp -R "$BUILD/IPAShell.xcarchive/Products/Applications/IPAShell.app" "$BUILD/Payload/"
APP="$BUILD/Payload/IPAShell.app"

# 授权插件：Frameworks + 根目录 .dat 双份
mkdir -p "$APP/Frameworks"
cp -f "$RESOURCES/VerifyPlugin.dylib" "$APP/Frameworks/VerifyPlugin.dylib"
cp -f "$RESOURCES/VerifyPlugin.dylib" "$APP/VerifyPlugin.dat"

# 7 个插件：只放 .dat（避免重签工具扫描 Mach-O 后剔除），壳 App 按 .dat 解析
mkdir -p "$APP/Plugins"
rm -f "$APP/Plugins/"*.dylib
for f in $EXPECT; do
  base="${f%.dylib}"
  cp -f "$PLUGDIR/$f" "$APP/Plugins/$base.dat"
done

# 终极兜底：整包打成一个 zip 放根目录，重签工具不会动它
( cd "$PLUGDIR" && zip -qry "$APP/Plugins.zip" . -x '.*' )

echo "--- 内置清单 ---"
ls -lh "$APP/Plugins" | tail -n +2 | awk '{printf "  %-28s %s\n", $9, $5}'
echo "  Plugins.zip                 $(ls -lh "$APP/Plugins.zip" | awk '{print $5}')"
echo "  VerifyPlugin.dat            $(ls -lh "$APP/VerifyPlugin.dat" | awk '{print $5}')"

cd "$BUILD"
zip -qry IPAShell.ipa Payload

echo "===== [6/6] 完成 ====="
ls -lh "$BUILD/IPAShell.ipa"
echo "产物: $BUILD/IPAShell.ipa"
echo "下一步: 用全能签导入该 IPA，选择你的证书重签后安装到手机"
# rebuild trigger 2026-12-25 20:07:05
