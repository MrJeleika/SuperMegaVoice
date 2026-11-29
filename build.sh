#!/bin/sh
set -eu
cd "$(dirname "$0")"

swift build -c release --only-use-versions-from-resolved-file
bin="$(swift build -c release --only-use-versions-from-resolved-file --show-bin-path)"

app="build/Super Mega Voice.app"
services="$app/Contents/XPCServices"
transcriber="$services/local.supermegavoice.app.transcriber.xpc"
updater="$services/local.supermegavoice.app.updater.xpc"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$transcriber/Contents/MacOS" "$updater/Contents/MacOS"
cp Support/Info.plist "$app/Contents/Info.plist"
if [ -n "${VERSION:-}" ]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" -c "Set :CFBundleVersion $VERSION" \
        "$app/Contents/Info.plist"
fi
cp Assets/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp "$bin/SuperMegaVoice" "$app/Contents/MacOS/SuperMegaVoice"
cp Support/SuperMegaVoiceTranscriber-Info.plist "$transcriber/Contents/Info.plist"
cp "$bin/SuperMegaVoiceTranscriber" "$transcriber/Contents/MacOS/SuperMegaVoiceTranscriber"
cp Support/SuperMegaVoiceUpdater-Info.plist "$updater/Contents/Info.plist"
cp "$bin/SuperMegaVoiceUpdater" "$updater/Contents/MacOS/SuperMegaVoiceUpdater"

# Inner bundles first: the app's signature seals the signed services.
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" \
    --entitlements Support/SuperMegaVoiceTranscriber.entitlements "$transcriber"
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" \
    --entitlements Support/SuperMegaVoiceUpdater.entitlements "$updater"
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" \
    --entitlements Support/SuperMegaVoice.entitlements "$app"
codesign -d --entitlements - "$transcriber"
codesign -d --entitlements - "$updater"
codesign -d --entitlements - "$app"
