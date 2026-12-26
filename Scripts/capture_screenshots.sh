#!/usr/bin/env bash
set -euo pipefail

# Captures Prysm iOS/iPadOS screenshots on Simulator with seeded demo data and
# frames them using the shared framer in andrew-bierman/.github.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SPEC_PATH="${SPEC_PATH:-${SCRIPT_DIR}/screenshots.json}"
BUNDLE_ID="andrewbierman.prysm"
CACHE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}/asc-screenshots/prysm"
RAW_DIR="${RAW_DIR:-${CACHE_ROOT}/raw}"
DERIVED_DATA="${CACHE_ROOT}/DerivedData"
TARGETS="${TARGETS:-iphone-6-9,ipad-13}"
SKIP_BUILD="${SKIP_BUILD:-0}"
export TMPDIR="${CACHE_ROOT}/tmp"

shared_screenshot_scripts() {
  if [[ -n "${ASC_SHARED_SCRIPTS:-}" ]]; then
    echo "${ASC_SHARED_SCRIPTS}"
    return 0
  fi
  local ref="${ASC_SHARED_REF:-main}"
  local dir="${XDG_CACHE_HOME:-$HOME/.cache}/asc-screenshots/shared"
  local url="https://github.com/andrew-bierman/.github"
  if [[ -d "${dir}/.git" ]]; then
    git -C "${dir}" fetch -q --depth 1 origin "${ref}" >&2 || true
    git -C "${dir}" checkout -q -f --detach FETCH_HEAD >&2 || true
  else
    mkdir -p "$(dirname "${dir}")"
    git clone -q --depth 1 --branch "${ref}" "${url}" "${dir}" >&2
  fi
  echo "${dir}/scripts"
}

pick_simulator() {
  local family="$1"
  python3 - "${family}" <<'PY'
import json, re, subprocess, sys
family = sys.argv[1]
raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"], text=True)
devices = json.loads(raw).get("devices", {})
candidates = []
for runtime, items in devices.items():
    if "iOS" not in runtime:
        continue
    for d in items:
        if not d.get("isAvailable"):
            continue
        name = d.get("name", "")
        if family == "iphone":
            m = re.match(r"^iPhone (\d+) Pro Max$", name)
            if m:
                candidates.append((runtime, int(m.group(1)), d.get("state", "") == "Booted", d["udid"], name))
        elif family == "ipad" and name.startswith("iPad Pro 13-inch"):
            candidates.append((runtime, 0, d.get("state", "") == "Booted", d["udid"], name))
if not candidates:
    raise SystemExit(f"ERROR: No available iOS Simulator for family '{family}'.")
candidates.sort(key=lambda x: (x[0], x[1], x[2]), reverse=True)
print(candidates[0][3])
PY
}

mkdir -p "${TMPDIR}" "${RAW_DIR}" "${DERIVED_DATA}"
SHARED_SCRIPTS="$(shared_screenshot_scripts)"

IFS=',' read -r -a TARGET_LIST <<< "${TARGETS}"
for target in "${TARGET_LIST[@]}"; do
  family="iphone"
  [[ "${target}" == ipad* ]] && family="ipad"
  UDID="$(pick_simulator "${family}")"
  echo "==> Prysm ${target} simulator: ${UDID}"

  WAS_BOOTED=0
  if xcrun simctl list devices | grep "${UDID}" | grep -q "(Booted)"; then
    WAS_BOOTED=1
  fi

  cleanup_sim() {
    xcrun simctl ui "${UDID}" appearance light >/dev/null 2>&1 || true
    xcrun simctl status_bar "${UDID}" clear >/dev/null 2>&1 || true
    xcrun simctl terminate "${UDID}" "${BUNDLE_ID}" >/dev/null 2>&1 || true
    if [[ "${WAS_BOOTED}" -eq 0 ]]; then
      xcrun simctl shutdown "${UDID}" >/dev/null 2>&1 || true
    fi
  }
  trap cleanup_sim EXIT

  APP_BUNDLE="${DERIVED_DATA}/Build/Products/Debug-iphonesimulator/Prysm.app"
  if [[ "${SKIP_BUILD}" -eq 0 || ! -d "${APP_BUNDLE}" ]]; then
    echo "==> Building Prysm for Simulator..."
    nice -n 10 xcodebuild \
      -project "${REPO_ROOT}/Prysm.xcodeproj" \
      -scheme Prysm \
      -configuration Debug \
      -destination "platform=iOS Simulator,id=${UDID}" \
      -derivedDataPath "${DERIVED_DATA}" \
      -jobs 3 \
      CODE_SIGNING_ALLOWED=NO \
      build >/dev/null
    SKIP_BUILD=1
  fi

  if [[ "${WAS_BOOTED}" -eq 0 ]]; then
    xcrun simctl boot "${UDID}"
  fi
  xcrun simctl bootstatus "${UDID}" -b >/dev/null
  xcrun simctl ui "${UDID}" appearance light >/dev/null 2>&1 || true
  xcrun simctl status_bar "${UDID}" override \
    --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100

  xcrun simctl uninstall "${UDID}" "${BUNDLE_ID}" >/dev/null 2>&1 || true
  xcrun simctl install "${UDID}" "${APP_BUNDLE}"

  OUT_DIR="${RAW_DIR}/${target}"
  mkdir -p "${OUT_DIR}"
  rm -f "${OUT_DIR}"/*.png

  capture_tab() {
    local filename="$1" tab="$2" appearance="${3:-light}"
    xcrun simctl terminate "${UDID}" "${BUNDLE_ID}" >/dev/null 2>&1 || true
    xcrun simctl ui "${UDID}" appearance "${appearance}" >/dev/null 2>&1 || true
    sleep 0.5
    xcrun simctl launch "${UDID}" "${BUNDLE_ID}" \
      -hasSeenWelcome YES \
      -uiTestSeedConversation YES \
      -uiTestConversationStore memory \
      -uiTestInitialTab "${tab}" >/dev/null
    sleep 3
    xcrun simctl io "${UDID}" screenshot --type=png "${OUT_DIR}/${filename}" >/dev/null
    echo "  Captured ${target}/${filename}"
  }

  capture_tab "01-chat.png" "chat" "light"
  capture_tab "02-assistant.png" "assistant" "light"
  capture_tab "03-model.png" "model" "light"
  capture_tab "04-settings.png" "settings" "light"
  capture_tab "05-dark-mode.png" "chat" "dark"

  cleanup_sim
  trap - EXIT
done

"${SHARED_SCRIPTS}/frame_screenshots.sh" "${SPEC_PATH}" --input-dir "${RAW_DIR}" --targets "${TARGETS}"
