#!/bin/bash
# 构建 PlayerX.app（无需 Xcode，使用 Swift Package + 手工组装 app bundle）
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="PlayerX"
CONFIG="release"
DIST="../dist"
APP="$DIST/$APP_NAME.app"

MAKE_DMG=0
UNIVERSAL=0
for arg in "$@"; do
    case "$arg" in
        --dmg) MAKE_DMG=1 ;;
        --universal) UNIVERSAL=1 ;;
        *) echo "未知参数：$arg（可用：--dmg --universal）" >&2; exit 2 ;;
    esac
done

echo "==> 编译"
if [ "$UNIVERSAL" = 1 ]; then
    swift build -c "$CONFIG" --arch arm64 --arch x86_64 --disable-sandbox --scratch-path .build-universal
    BIN=".build-universal/out/Products/Release/$APP_NAME"
else
    swift build -c "$CONFIG" --disable-sandbox
    BIN=".build/$CONFIG/$APP_NAME"
fi
lipo -info "$BIN"

echo "==> 生成图标"
mkdir -p Resources
if [ ! -f "Resources/AppIcon.icns" ] || [ "Tools/make_icon.swift" -nt "Resources/AppIcon.icns" ]; then
    swift Tools/make_icon.swift Resources/AppIcon.icns
fi

echo "==> 组装 app bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "Info.plist" "$APP/Contents/Info.plist"
cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> 签名"
SIGN_IDENTITY="PlayerX Local Signing"
SIGN_KEYCHAIN="$HOME/Library/Keychains/playerx-signing.keychain-db"
if [ -f "$SIGN_KEYCHAIN" ] && security find-identity -p codesigning "$SIGN_KEYCHAIN" 2>/dev/null | grep -qF "$SIGN_IDENTITY"; then
    security unlock-keychain -p "playerx" "$SIGN_KEYCHAIN" >/dev/null 2>&1 || true
    codesign --force --sign "$SIGN_IDENTITY" --identifier "com.playerx.app" --timestamp=none "$APP"
    echo "  -> 固定证书：$SIGN_IDENTITY"
else
    codesign --force --sign - --identifier "com.playerx.app" --timestamp=none "$APP"
    echo "  -> 未找到证书「${SIGN_IDENTITY}」，退回 ad-hoc（更新后系统授权会重新询问）" >&2
fi
codesign --verify --verbose=1 "$APP" 2>&1 | tail -2

# 验收：DR 必须是证书指纹，不能是 cdhash（否则更新后系统权限会重新询问）
DR="$(codesign -dr - "$APP" 2>&1 | grep designated || true)"
echo "  DR: $DR"
case "$DR" in
    *cdhash*) echo "  !! 警告：签名仍是 ad-hoc，更新后系统授权会失效" >&2 ;;
esac

echo "==> 完成：$APP"

if [ "$MAKE_DMG" = 1 ]; then
    echo "==> 打包 DMG"
    STAGE="$DIST/dmg-stage"
    rm -rf "$STAGE" "$DIST/$APP_NAME.dmg"
    mkdir -p "$STAGE"
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DIST/$APP_NAME.dmg" >/dev/null
    rm -rf "$STAGE"
    echo "==> DMG：$DIST/$APP_NAME.dmg"
fi
