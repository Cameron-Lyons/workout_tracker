#!/usr/bin/env bash
set -euo pipefail

PREFERRED_NAME="${1:?preferred simulator name required}"
FALLBACK_FAMILY="${2:-iPhone}"
BOOT_SIMULATOR="${3:-}"

resolve_udid() {
  python3 - "$PREFERRED_NAME" "$FALLBACK_FAMILY" <<'PY'
import json, re, subprocess, sys

preferred, family = sys.argv[1], sys.argv[2]
try:
    raw = subprocess.check_output(
        ["xcrun", "simctl", "list", "devices", "available", "-j"],
        stderr=subprocess.DEVNULL,
        text=True,
    )
    data = json.loads(raw)
except Exception:
    sys.exit(1)

devices_by_runtime = data.get("devices") or {}
ios_runtimes = []
for runtime, devs in devices_by_runtime.items():
    m = re.search(r"SimRuntime\.iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    avail = [d for d in devs if d.get("isAvailable", True)]
    if avail:
        ios_runtimes.append(((int(m.group(1)), int(m.group(2))), runtime, avail))

ios_runtimes.sort(key=lambda item: item[0], reverse=True)
if not ios_runtimes:
    sys.exit(1)

for _, _, devs in ios_runtimes:
    for d in devs:
        if d.get("name") == preferred:
            print(d["udid"])
            sys.exit(0)

base_name = preferred.split("(")[0].strip()
for _, _, devs in ios_runtimes:
    for d in devs:
        if base_name and base_name in (d.get("name") or ""):
            print(d["udid"])
            sys.exit(0)

for _, _, devs in ios_runtimes:
    for d in devs:
        if family in (d.get("name") or ""):
            print(d["udid"])
            sys.exit(0)

print(ios_runtimes[0][2][0]["udid"])
PY
}

UDID=""
for attempt in $(seq 1 20); do
  if UDID="$(resolve_udid)" && [[ -n "$UDID" ]]; then
    break
  fi
  if [[ "$attempt" -eq 5 ]]; then
    killall -9 com.apple.CoreSimulator.CoreSimulatorService 2>/dev/null || true
    xcrun simctl list runtimes >/dev/null 2>&1 || true
  fi
  sleep 3
done

if [[ -z "$UDID" ]]; then
  echo "No available iOS Simulator found for '$PREFERRED_NAME' (family: $FALLBACK_FAMILY)" >&2
  xcrun simctl list runtimes >&2 || true
  xcrun simctl list devices >&2 || true
  exit 1
fi

if [[ "$BOOT_SIMULATOR" == "--boot" ]]; then
  xcrun simctl boot "$UDID" 2>/dev/null || true
  xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1 || true
fi

echo "platform=iOS Simulator,id=$UDID"
