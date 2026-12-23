#!/usr/bin/env bash
# Hold-to-cycle eval: keeps the next-window key down with synthetic events and checks the steps AltTab logs.
#   tap / short hold  -> no repeat
#   long hold         -> repeat starts after the minimum hold, speeds up, never beats the max pace,
#                        and stops the moment the key goes up while the hold modifier stays down (REL-075)
#   shift mid-hold    -> direction flips to previous, and back
#   modifier-up       -> repeat stops when the hold modifier is released (SCENARIOS=modifier-up; switches window)
# The other scenarios end with `--hide` before the modifier is released, so no window gets focused.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=${ALTTAB_APP:-/Applications/AltTab.app/Contents/MacOS/AltTab}
POSTER=${POSTER:-/tmp/alttab-post-key-script}
LOG=${LOG:-/tmp/alttab/latest.log}
KEY=${KEY:-tab}
# modifier-up is opt-in: releasing the hold modifier focuses the selected window, as it should
SCENARIOS=${SCENARIOS:-"tap short hold shift"}
DOMAIN=com.lwouis.alt-tab-macos

if [ "${ALLOW_SYNTHETIC_HOTKEY_TESTS:-0}" != "1" ]; then
  echo "Refusing to post global hotkeys. Set ALLOW_SYNTHETIC_HOTKEY_TESTS=1 (the switcher opens for a few seconds per scenario)." >&2
  exit 2
fi
if [ ! -x "$POSTER" ] || [ ai/post-key-script.swift -nt "$POSTER" ]; then
  swiftc ai/post-key-script.swift -o "$POSTER"
fi

setting() { defaults read "$DOMAIN" "$1" 2>/dev/null || echo "$2"; }
MIN_HOLD_MS=$(setting holdToCycleMinHoldMs 250)
MAX_PER_SEC=$(setting holdToCycleMaxPerSec 10)

keys_for() {
  case "$1" in
    tap) echo "cmd+ 60 $KEY+ 60 $KEY- 1200" ;;
    short) echo "cmd+ 60 $KEY+ $((MIN_HOLD_MS * 3 / 5)) $KEY- 1200" ;;
    hold) echo "cmd+ 60 $KEY+ 3500 $KEY- 1500" ;;
    shift) echo "cmd+ 60 $KEY+ 1500 shift+ 1800 shift- 1500 $KEY- 300" ;;
    modifier-up) echo "cmd+ 60 $KEY+ 1500 cmd- 1200 $KEY- 100" ;;
    *) echo "unknown scenario $1" >&2; exit 2 ;;
  esac
}

failed=0
for scenario in $SCENARIOS; do
  bash ai/eval-user-idle-guard.sh "hold-to-cycle-$scenario"
  events="$(mktemp "${TMPDIR:-/tmp}/alttab-hold-to-cycle.XXXXXX")"
  # shellcheck disable=SC2046
  "$POSTER" $(keys_for "$scenario") > "$events"
  "$APP" --hide >/dev/null 2>&1 || true
  "$POSTER" "$KEY-" shift- cmd- >/dev/null
  sleep 0.3
  python3 - "$scenario" "$events" "$LOG" "$MIN_HOLD_MS" "$MAX_PER_SEC" "$KEY" <<'PY' || failed=1
import re, sys

scenario, events_path, log_path, min_hold_ms, max_per_sec, key = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), float(sys.argv[5]), sys.argv[6]
events = {name: int(ms) for ms, name in (line.split() for line in open(events_path))}
start, end = events["cmd+"], max(events.values()) + 2000
steps, stops, presses = [], [], 0
for line in open(log_path, errors="replace"):
    press = re.search(r"\[DIAG KEYEVENT\].*utcMs=(\d+).*hotkey nextWindowShortcut\d* down", line)
    if press and start <= int(press.group(1)) <= end: presses += 1
    match = re.search(r"\[DIAG HOLDCYCLE\].*utcMs=(\d+).*? (step=(\d+) direction=(\w+)|stop reason=(.*?) steps=(\d+))", line)
    if not match or not start <= int(match.group(1)) <= end: continue
    if match.group(3): steps.append((int(match.group(1)), match.group(4)))
    else: stops.append((int(match.group(1)), match.group(5), int(match.group(6))))
problems = []
def expect(ok, message):
    if not ok: problems.append(message)
slack = 40
expect(presses > 0, "AltTab logged no next-window hotkey press: the synthetic keys did not reach it")
if scenario in ("tap", "short"):
    expect(not steps, f"{len(steps)} repeat steps without a long enough hold")
if scenario == "hold":
    times = [ms for ms, _ in steps]
    gaps = [b - a for a, b in zip(times, times[1:])]
    ended_early = any(reason == "end of list" for _, reason, _ in stops)
    expect(len(steps) >= (2 if ended_early else 6), f"only {len(steps)} steps in a 3.5s hold")
    expect(all(direction == "next" for _, direction in steps), "a step went backwards")
    expect(not times or times[0] - events[f"{key}+"] >= min_hold_ms - slack, "repeat started before the minimum hold")
    expect(all(later <= earlier + slack for earlier, later in zip(gaps, gaps[1:])), f"pace slowed down: gaps={gaps}")
    expect(all(gap >= 1000 / max_per_sec - slack for gap in gaps), f"faster than {max_per_sec}/s: gaps={gaps}")
    expect(all(ms <= events[f"{key}-"] + slack for ms in times), "kept cycling after the key went up (REL-075)")
    print(f"  gaps(ms)={gaps}")
if scenario == "shift":
    during = [d for ms, d in steps if events["shift+"] + slack < ms < events["shift-"]]
    after = [d for ms, d in steps if ms > events["shift-"] + slack]
    expect(during and all(d == "previous" for d in during), f"steps while shift was down: {during}")
    expect(after and all(d == "next" for d in after), f"steps after shift went up: {after}")
if scenario == "modifier-up":
    expect(steps, "no repeat before the modifier went up")
    expect(all(ms <= events["cmd-"] + slack for ms, _ in steps), "kept cycling after the hold modifier went up")
print(f"{'FAIL' if problems else 'PASS'}: {scenario} steps={len(steps)} stops={[(reason, count) for _, reason, count in stops]}")
for problem in problems: print(f"  - {problem}")
sys.exit(1 if problems else 0)
PY
  rm -f "$events"
done
exit "$failed"
