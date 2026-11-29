#!/bin/sh
set -eu
cd "$(dirname "$0")"

swift build -c release --only-use-versions-from-resolved-file
bin="$(swift build -c release --only-use-versions-from-resolved-file --show-bin-path)"

app="build/Super Mega Voice.app"
xpc="$app/Contents/XPCServices/local.supermegavoice.app.transcriber.xpc"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$xpc/Contents/MacOS"
cp Support/Info.plist "$app/Contents/Info.plist"
cp Assets/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp "$bin/SuperMegaVoice" "$app/Contents/MacOS/SuperMegaVoice"
cp Support/SuperMegaVoiceTranscriber-Info.plist "$xpc/Contents/Info.plist"
cp "$bin/SuperMegaVoiceTranscriber" "$xpc/Contents/MacOS/SuperMegaVoiceTranscriber"

# Inner bundle first: the app's signature seals the signed service.
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" \
    --entitlements Support/SuperMegaVoiceTranscriber.entitlements "$xpc"
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" \
    --entitlements Support/SuperMegaVoice.entitlements "$app"
codesign -d --entitlements - "$xpc"
codesign -d --entitlements - "$app"
