#!/bin/zsh
set -euo pipefail
export PATH="/opt/homebrew/opt/rustup/bin:$HOME/.cargo/bin:$PATH"
HERE=${0:A:h}
BASE=$HERE/../..
PROJECT="$BASE/Meloan.xcodeproj"
SCHEME="Meloan"
PRODUCT="Meloan"
NAME="Dues"
IDENTIFIER="com.tsubuzaki.AtelierScreenshots.$NAME"
DD=${DERIVED_DATA:-/tmp/${NAME}ScreenshotsDD}
[[ $DD == /* && ${DD:A} != / && ${DD:A} != ${BASE:A} && ${DD:A} != ${BASE:A}/* ]] || { echo "Use a derived data directory outside the checkout" >&2; exit 2; }
mkdir -p "$DD"
case ${1:-prepare} in
  build|prepare)
    deadline=$((SECONDS + 600))
    while [[ ${SLOT_CHECKED:-0} != 1 ]]; do
        builders=$(pgrep -x xcodebuild | wc -l | tr -d ' ' || true)
        load=$(uptime | awk -F 'load averages?: ' '{print $2}' | awk '{print $1}')
        if (( ${builders:-0} < 2 && ${load:-0} <= 30 )); then break; fi
        if (( SECONDS >= deadline )); then
            echo "Waited 10 minutes for a build slot" >&2
            break
        fi
        sleep 2
    done
    xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Debug \
      -destination "generic/platform=iOS Simulator" -derivedDataPath "$DD" -jobs 2 \
      -skipPackageUpdates ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO \
      'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) DEBUG ATELIER_SCREENSHOTS' build -quiet
    ;;
  install) ;;
  *) echo "Use build, prepare or install" >&2; exit 2 ;;
esac

SOURCE="$DD/Build/Products/Debug-iphonesimulator/$PRODUCT.app"
[[ -f "$SOURCE/Info.plist" ]] || { echo "Missing $SOURCE" >&2; exit 1; }
if [[ ${1:-prepare} != install ]]; then
    DEST=$(mktemp -d "$DD/Isolated.XXXXXX")
    APP="$DEST/$NAME.app"
    /usr/bin/rsync -a --exclude='/PlugIns' --exclude='/Watch' --exclude='/AppClips' "$SOURCE/" "$APP/"
    plutil -replace CFBundleIdentifier -string "$IDENTIFIER" "$APP/Info.plist"
    plutil -insert AtelierScreenshotBuild -bool YES "$APP/Info.plist"
    plutil -replace UIUserInterfaceStyle -string Light "$APP/Info.plist"
    for key in CFBundleURLTypes NSUbiquitousContainers NSUserActivityTypes; do
        plutil -remove "$key" "$APP/Info.plist" 2>/dev/null || true
    done
    codesign --force --sign - --timestamp=none "$APP"
    print -r -- "$APP" > "$DD/isolated-path"
    [[ ${1:-prepare} != build ]] || exit 0
fi

APP=$(<"$DD/isolated-path")
[[ "$APP" == "$DD"/Isolated.*/"$NAME.app" && $(plutil -extract CFBundleIdentifier raw "$APP/Info.plist") == "$IDENTIFIER" ]] || exit 1
[[ -n ${UDID:-} && -x ${AGENT_DEVICE:-} ]] || { echo "Set UDID and AGENT_DEVICE from device_open" >&2; exit 2; }
inventory=$(xcrun simctl listapps "$UDID")
if [[ $inventory == *"$IDENTIFIER"* ]]; then
    existing=$(xcrun simctl get_app_container "$UDID" "$IDENTIFIER" app)
    if [[ -z $existing || $(plutil -extract AtelierScreenshotBuild raw "$existing/Info.plist" 2>/dev/null) != true ]]; then
        echo "The bundle identifier is already in use" >&2
        exit 1
    fi
fi
xcrun simctl install "$UDID" "$APP"
