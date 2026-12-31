#!/bin/bash
# Takes README screenshots in English and Spanish on the simulator.
set -e
read -ra SIMCTL_CMD <<< "${SIMCTL:-xcrun simctl}"
U=${SIM_UDID:?Set SIM_UDID to the simulator UDID}
B=org.usefulailab.GreenCardHelper
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/docs/screenshots"
"${SIMCTL_CMD[@]}" install "$U" "$ROOT/DerivedData/Build/Products/Debug-iphonesimulator/GreenCardHelper.app"
"${SIMCTL_CMD[@]}" status_bar "$U" override --time 9:41 --batteryLevel 100 --cellularBars 4 >/dev/null 2>&1 || true
shot() {
  local name=$1 lang=$2; shift 2
  "${SIMCTL_CMD[@]}" terminate "$U" "$B" >/dev/null 2>&1 || true
  "${SIMCTL_CMD[@]}" launch "$U" "$B" -AppleLanguages "($lang)" -AppleLocale "${lang}_US" "$@" >/dev/null
  sleep 3
  "${SIMCTL_CMD[@]}" io "$U" screenshot "$OUT/$lang-$name.png" >/dev/null 2>&1
}
for L in en es; do
  shot 1-setup "$L"
  shot 2-today "$L" -demo -tab 0
  shot 3-citizenship "$L" -demo -tab 1
  shot 4-trips "$L" -demo -tab 2
  shot 5-rules "$L" -demo -tab 3
  shot 6-rule-address "$L" -demo -tab 3 -rule address-change
  shot 7-help "$L" -demo -tab 4
done
ls "$OUT"
