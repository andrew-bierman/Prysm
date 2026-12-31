#!/usr/bin/env bash
set -euo pipefail

# Captures Prysm's App Store screenshots on headless Simulators with sample chats
# (Prysm/Models/ScreenshotSeed.swift), frames them with frame_screenshots.py and
# checks them with the shared checker in andrew-bierman/.github. macOS only.
# Slides, captions and sizes are in screenshots.json.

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
# Agent sessions queue their builds behind this shim; harmless elsewhere.
export PATH="${HOME}/.local/share/agent-shims:${PATH}"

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

# A simulator of the script's own, so that it never touches one in use.
own_simulator() {
  local family="$1" name="Prysm-Shots-$1" type udid
  udid="$(xcrun simctl list devices available | sed -nE "s/^ *${name} \(([0-9A-F-]{36})\).*/\1/p" | head -1)"
  if [[ -z "${udid}" ]]; then
    type="iPhone-18-Pro-Max"
    [[ "${family}" == ipad ]] && type="iPad-Pro-13-inch-M5-12GB"
    udid="$(xcrun simctl create "${name}" "com.apple.CoreSimulator.SimDeviceType.${type}")"
  fi
  echo "${udid}"
}

mkdir -p "${TMPDIR}" "${RAW_DIR}" "${DERIVED_DATA}"
SHARED_SCRIPTS="$(shared_screenshot_scripts)"

IFS=',' read -r -a TARGET_LIST <<< "${TARGETS}"
for target in "${TARGET_LIST[@]}"; do
  family="iphone"
  [[ "${target}" == ipad* ]] && family="ipad"
  UDID="$(own_simulator "${family}")"
  echo "==> Prysm ${target} simulator: ${UDID}"

  cleanup_sim() {
    xcrun simctl shutdown "${UDID}" >/dev/null 2>&1 || true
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

  xcrun simctl boot "${UDID}" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "${UDID}" -b >/dev/null
  if [[ "${family}" == ipad ]]; then
    # Full-screen apps: no window handle or window title in the captures.
    for key in SBChamoisWindowingEnabled SBMedusaMultitaskingEnabled; do
      xcrun simctl spawn "${UDID}" defaults write com.apple.springboard "${key}" -bool false
    done
    xcrun simctl shutdown "${UDID}"
    xcrun simctl boot "${UDID}"
    xcrun simctl bootstatus "${UDID}" -b >/dev/null
    # The iPad's wide columns read small in the store at the default text size.
    xcrun simctl ui "${UDID}" content_size extra-extra-large
  fi
  xcrun simctl status_bar "${UDID}" override \
    --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100

  xcrun simctl uninstall "${UDID}" "${BUNDLE_ID}" >/dev/null 2>&1 || true
  xcrun simctl install "${UDID}" "${APP_BUNDLE}"

  OUT_DIR="${RAW_DIR}/${target}"
  mkdir -p "${OUT_DIR}"
  rm -f "${OUT_DIR}"/*.png

  # The first launch after an install is slow enough to be captured blank.
  xcrun simctl launch "${UDID}" "${BUNDLE_ID}" -hasSeenWelcome YES -uiTestModel reply -screenshotScene trip >/dev/null
  sleep "${SETTLE_SECONDS:-12}"

  while IFS=$'\t' read -r scene filename tab appearance; do
    xcrun simctl terminate "${UDID}" "${BUNDLE_ID}" >/dev/null 2>&1 || true
    xcrun simctl ui "${UDID}" appearance "${appearance}"
    sleep 1
    xcrun simctl launch "${UDID}" "${BUNDLE_ID}" \
      -hasSeenWelcome YES \
      -uiTestModel reply \
      -uiTestInitialTab "${tab}" \
      -screenshotScene "${scene}" >/dev/null
    sleep "${SETTLE_SECONDS:-12}"
    xcrun simctl io "${UDID}" screenshot --type=png "${OUT_DIR}/${filename}" >/dev/null
    echo "  Captured ${target}/${filename}"
  done < <(python3 -c '
import json, sys
for s in json.load(open(sys.argv[1]))["slides"]:
    print(s["id"], s["filename"], s["tab"], s.get("appearance", "light"), sep="\t")
' "${SPEC_PATH}")

  cleanup_sim
  trap - EXIT
done

PYTHON=python3
if ! "${PYTHON}" -c 'import PIL' 2>/dev/null; then
  [[ -x "${CACHE_ROOT}/venv/bin/python" ]] || python3 -m venv "${CACHE_ROOT}/venv"
  PYTHON="${CACHE_ROOT}/venv/bin/python"
  "${PYTHON}" -m pip install -q pillow
fi
"${PYTHON}" "${SCRIPT_DIR}/frame_screenshots.py" "${SPEC_PATH}" --input-dir "${RAW_DIR}" --targets "${TARGETS}"
"${PYTHON}" "${SHARED_SCRIPTS}/check_screenshot_quality.py" --asc "${SPEC_PATH%/*}/../docs/app-store/screenshots"
