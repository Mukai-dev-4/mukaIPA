#!/usr/bin/env bash
# mukaIPA: build the app for the iOS Simulator, run it, and capture screenshots + a video
# so the design can be reviewed without an iPhone. Output goes to ./preview/.
set -uo pipefail

OUT="preview"
DERIVED="build/sim"
mkdir -p "$OUT"

log() { echo "[preview] $*"; }

build_sim() {
    xcodebuild build \
        -project AltStore.xcodeproj \
        -scheme SideStore \
        -configuration Release \
        -sdk iphonesimulator \
        -destination "generic/platform=iOS Simulator" \
        -derivedDataPath "$DERIVED" \
        DEVELOPMENT_TEAM=XYZ0123456 \
        ARCHS=arm64 \
        EXCLUDED_ARCHS=x86_64 \
        ORG_IDENTIFIER=com.SideStore \
        "$@" 2>&1 | tee -a "$OUT/sim-build.log" | xcbeautify --renderer github-actions
    return "${PIPESTATUS[0]}"
}

log "Building for simulator (ad-hoc signed so app groups work)..."
if ! build_sim CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual CODE_SIGNING_REQUIRED=NO PROVISIONING_PROFILE_SPECIFIER=; then
    log "Signed simulator build failed, retrying unsigned..."
    build_sim CODE_SIGNING_ALLOWED=NO || { log "Simulator build failed"; exit 1; }
fi

APP=$(find "$DERIVED/Build/Products" -maxdepth 2 -name "SideStore.app" -type d | head -n 1)
[ -n "$APP" ] || { log "SideStore.app not found"; exit 1; }
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
log "App: $APP ($BUNDLE_ID)"

# SideStore reads its App Group from the code signature, but simulator builds only carry
# "simulated" entitlements. Re-sign ad-hoc with the App Group so the database can open.
ENTS="$OUT/sim-entitlements.plist"
cat > "$ENTS" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.application-groups</key>
    <array><string>group.${BUNDLE_ID}</string></array>
    <key>application-identifier</key>
    <string>XYZ0123456.${BUNDLE_ID}</string>
</dict>
</plist>
EOF
codesign --force --sign - --entitlements "$ENTS" --timestamp=none "$APP" && log "Re-signed with App Group group.${BUNDLE_ID}"
codesign -d --entitlements - "$APP" 2>/dev/null | head -n 20 || true

# Pick a simulator: prefer iPhone 17 Pro, else any available iPhone.
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devs = [d for rt, ds in json.load(sys.stdin)["devices"].items() if "iOS" in rt for d in ds]
iphones = [d for d in devs if d["name"].startswith("iPhone")]
pref = [d for d in iphones if d["name"] == "iPhone 17 Pro"] or [d for d in iphones if "Pro" in d["name"]] or iphones
print(pref[-1]["udid"] if pref else "")
')
[ -n "$UDID" ] || { log "No iPhone simulator available"; exit 1; }
log "Simulator: $UDID"

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl ui "$UDID" appearance dark || true
# Clean status bar for nicer screenshots
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true

xcrun simctl install "$UDID" "$APP"
# Preview mode: skips the notification permission prompt so it doesn't cover the screenshots.
xcrun simctl spawn "$UDID" defaults write "$BUNDLE_ID" mukaPreview -bool YES

shot() { sleep "$2"; xcrun simctl io "$UDID" screenshot "$OUT/$1.png" && log "screenshot $1"; }

xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/mukaIPA-preview.mp4" &
REC_PID=$!
sleep 2

# 1) First launch: splash + onboarding (several moments)
xcrun simctl launch "$UDID" "$BUNDLE_ID"
shot 01-first-launch-a 1.5
shot 01-first-launch-b 2.5
shot 01-first-launch-c 3
xcrun simctl terminate "$UDID" "$BUNDLE_ID" || true

# 2) Skip onboarding and visit each tab (splash + two moments of the animated background)
xcrun simctl spawn "$UDID" defaults write "$BUNDLE_ID" hasCompletedOnboarding -bool YES
names=(news sources browse my-apps settings)
for i in 0 1 2 3 4; do
    xcrun simctl spawn "$UDID" defaults write "$BUNDLE_ID" mukaPreviewTab -int "$i"
    xcrun simctl launch "$UDID" "$BUNDLE_ID"
    n=$((i + 2))
    [ "$i" = 0 ] && shot "0${n}-splash" 1.2
    shot "0${n}-tab-${names[$i]}-a" 6
    shot "0${n}-tab-${names[$i]}-b" 3.5
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" || true
done

# 3) "cute mmnt" window (fireworks + flowers made of characters): a burst of frames
xcrun simctl spawn "$UDID" defaults write "$BUNDLE_ID" mukaPreviewTab -int 0
xcrun simctl spawn "$UDID" defaults write "$BUNDLE_ID" mukaPreviewCute -bool YES
xcrun simctl launch "$UDID" "$BUNDLE_ID"
sleep 9
for k in 01 02 03 04 05 06 07 08 09 10 11 12; do shot "20-cute-mmnt-$k" 1.2; done
xcrun simctl terminate "$UDID" "$BUNDLE_ID" || true
xcrun simctl spawn "$UDID" defaults delete "$BUNDLE_ID" mukaPreviewCute || true
kill -INT "$REC_PID" 2>/dev/null || true
wait "$REC_PID" 2>/dev/null || true
ls -lh "$OUT"
