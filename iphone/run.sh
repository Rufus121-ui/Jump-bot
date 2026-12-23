#!/usr/bin/env bash
# Starts a virtual iPhone, runs the tests in Tests/ with a film of each, then drive.py. Everything worth keeping lands in ../out; the long logs
# stay on GitHub's Mac.
set -uo pipefail
cd "$(dirname "$0")"
OUT="$(cd .. && pwd)/out"
LOGS="$(mktemp -d)"
mkdir -p "$OUT"
note() { echo "$(date +%H:%M:%S) $*" | tee -a "$OUT/run.txt"; }
note "$(sw_vers -productVersion) $(xcodebuild -version | tr '\n' ' ')"
xcrun simctl list runtimes | grep iOS >> "$OUT/run.txt"
read -r UDID IOS NAME < <(python3 pick.py)
note "phone: $NAME, iOS $IOS"

# The test is built before the phone starts: both at once take much longer.
HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew install --quiet xcodegen > "$LOGS/brew.log" 2>&1 || note "brew failed: $(tail -3 "$LOGS/brew.log")"
echo "let OUT = \"$OUT\"" > Tests/Out.swift
xcodegen generate --quiet > "$LOGS/xcodegen.log" 2>&1 || note "xcodegen failed: $(tail -3 "$LOGS/xcodegen.log")"
if ! xcodebuild build-for-testing -project Phone.xcodeproj -scheme Phone -destination "generic/platform=iOS Simulator" -derivedDataPath dd ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=NO > "$LOGS/build.log" 2>&1; then
  note "the test did not build"
  grep -E "error:" "$LOGS/build.log" | sort -u | head -40 >> "$OUT/run.txt"
  exit 1
fi
note "built"

xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl ui "$UDID" appearance dark
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
note "started"
xcrun simctl openurl "$UDID" "https://jump-bot.pages.dev/"      # Safari's very first page takes a minute or two on a new phone
sleep "${WARM:-100}"
note "warm"

# While a test runs: which apps the phone has open (the app on the Home Screen has a name of its own).
watch() { while true; do xcrun simctl spawn "$UDID" launchctl list 2> /dev/null | grep -i UIKitApplication | awk '{print $3}'; sleep 4; done; }
one() {
  local film="" seen
  case " ${OFFLINE:-} " in *" $1 "*)
    xcrun simctl terminate "$UDID" com.apple.webapp > /dev/null 2>&1 || pkill -f "Web.app/Web"
    printf '0.0.0.0 jump-bot.pages.dev\n0.0.0.0 ws.kraken.com\n0.0.0.0 api.kraken.com\n' | sudo tee -a /etc/hosts > /dev/null
    sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; sleep 4
    note "the site answers: $(curl -s -o /dev/null -m 8 -w '%{http_code}' https://jump-bot.pages.dev/version.json || true)";;
  esac
  case " ${LIGHT:-} " in *" $1 "*) xcrun simctl ui "$UDID" appearance light; sleep 5;; esac
  case " ${FILM:-} " in *" $1 "*) xcrun simctl io "$UDID" recordVideo --codec h264 --force "$OUT/$1.mov" > /dev/null 2>&1 & film=$!; sleep 2;; esac
  watch > "$LOGS/$1.apps" & seen=$!
  # (never longer than 8 minutes: a phone that hangs must not take the other results with it)
  perl -e 'alarm shift; exec @ARGV' 480 xcodebuild test-without-building -project Phone.xcodeproj -scheme Phone -destination "id=$UDID" -derivedDataPath dd \
    -only-testing "PhoneTests/PhoneTests/$1" > "$LOGS/$1.log" 2>&1
  note "$1: exit $?"
  if [ -n "$film" ]; then kill -INT "$film"; wait "$film" 2> /dev/null; fi
  kill "$seen"; wait "$seen" 2> /dev/null
  echo "apps: $(sort -u "$LOGS/$1.apps" | sed 's/UIKitApplication://' | cut -d'[' -f1 | sort -u | tr '\n' ' ')" >> "$OUT/run.txt"
  grep -E "error:|Assertion|crashed" "$LOGS/$1.log" | sort -u | cut -c1-300 | head -10 >> "$OUT/run.txt"
  tail -c 6000 "$LOGS/$1.log" > "$OUT/$1.end.log"
  # What the phone's own browser engine says about the part that keeps the page (the virtual phone's log, only these lines).
  case "$1" in test4App|testBOffline)
    xcrun simctl spawn "$UDID" log show --last 9m --info --style compact --predicate 'subsystem == "com.apple.WebKit"' 2> /dev/null \
      | grep -iE "service ?worker|SWServer|SWContext|Registration|fetch ?task" | cut -c1-420 | tail -500 > "$OUT/$1.webkit.txt";;
  esac
  xcrun simctl ui "$UDID" appearance dark
  case " ${OFFLINE:-} " in *" $1 "*) sudo sed -i '' '/^0\.0\.0\.0 /d' /etc/hosts; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; sleep 4;; esac
}
# A second phone colour: LIGHT="testName" runs that one with the phone in light colours.
BEGAN=$SECONDS
for test in ${TESTS:-$(grep -oE "func test[A-Za-z0-9]+" Tests/PhoneTests.swift | cut -c6-)}; do
  if [ $((SECONDS - BEGAN)) -gt 2100 ]; then note "no time left for $test"; else one "$test"; fi
done

# How Safari looks on an iPad and on this Mac (one picture each): where is Share there?
if [ -n "${OTHERS:-}" ]; then
  PAD=$(xcrun simctl list devices available | grep -A60 -E "iOS ${IOS_WANTED}\." | grep -E "iPad (\(A16\)|Air 11|Pro 11)" | tail -1 | grep -oE "[0-9A-F-]{36}")
  xcrun simctl shutdown "$UDID"
  note "iPad $PAD"
  xcrun simctl boot "$PAD" && xcrun simctl bootstatus "$PAD" -b > /dev/null
  xcrun simctl openurl "$PAD" "https://jump-bot.pages.dev/try/#get"
  sleep 150
  xcrun simctl io "$PAD" screenshot --type jpeg "$OUT/ipad.jpg" > /dev/null 2>&1
  open -a Safari "https://jump-bot.pages.dev/try/#get"
  sleep 40
  screencapture -x -t jpg "$OUT/mac.jpg"
  note "others done"
fi

if [ -n "${DRIVE:-}" ]; then
  safaridriver --version >> "$OUT/run.txt" 2>&1
  sudo safaridriver --enable >> "$OUT/run.txt" 2>&1
  python3 drive.py "$OUT" "$UDID" "$IOS" > "$OUT/drive.txt" 2>&1
  note "drive.py: exit $?"
fi
ls -la "$OUT" >> "$OUT/run.txt"
xcrun simctl shutdown all > /dev/null 2>&1      # or GitHub waits minutes for it
exit 0
