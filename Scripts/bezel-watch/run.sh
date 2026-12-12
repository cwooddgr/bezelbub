#!/bin/bash
# Weekly bezel watch on dgrhub (asked for by Charlie 2026-12-12: check weekly, build new Apple
# bezels into Bezelbub, and tell leo only when there's something new).
# Scheduled by house: deploy/dgrhub-jobs/bezel-watch.{service,timer}. Log: journalctl -u bezel-watch.
#
# 1. check.py compares Apple's bezel downloads with known-packs.json (no model involved).
# 2. Nothing new: exit quietly.
# 3. Something new: a headless Claude session (prompt.md) downloads, integrates, tests, commits, and
#    pushes, then writes $WORK/result.md. This script passes the result to leo's inbox, unless the
#    result is "nothing-new" (a re-upload with unchanged art).
# A failed check is retried once after 10 minutes. Leo hears about failures only when the check has
# failed two weeks running, so a broken watcher doesn't go unnoticed for long.
#
# Test without the schedule: BEZEL_WATCH_STATE=/path/to/edited-known-packs.json run.sh
# (the model then sees whatever that file is missing as new; point it at a copy, not the real one).
set -uo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
LEO="$HOME/projects/leo"
WORK="$HOME/.cache/bezel-watch"
STATE="${BEZEL_WATCH_STATE:-$REPO/Scripts/bezel-watch/known-packs.json}"
FAILS="$WORK/consecutive-failures"
MODEL=claude-opus-5-5
cd "$REPO"
mkdir -p "$WORK"
[ -r /etc/claude-oauth/token.env ] && { set -a; . /etc/claude-oauth/token.env; set +a; }
# Command Line Tools has no XCTest; swift test needs Xcode's toolchain.
[ -d /Applications/Xcode.app ] && export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

log() { echo "$(date -u +%FT%TZ) $*"; }

# Append an Open item to leo's inbox, then commit and push leo.
tell_leo() {
  local body="$1" status="$2"
  git -C "$LEO" pull -q --rebase || { log "leo pull failed; not writing to leo's inbox"; return 1; }
  python3 -I - "$LEO/inbox/leo.md" "$body" "$status" "$(date +%F)" <<'PY'
import sys
path, body, status, day = sys.argv[1:5]
text = open(path).read()
item = (f"- **{day}: bezel watch (bezelbub, weekly on dgrhub).** {body}\n"
        f"  > **Author:** Claude Code (bezelbub bezel watch) · **Date:** {day} · **Status:** {status}\n\n")
marker = "## Open\n\n"
if marker not in text:
    sys.exit("no '## Open' section in leo's inbox")
open(path, "w").write(text.replace(marker, marker + item, 1))
PY
  git -C "$LEO" add inbox/leo.md &&
    git -C "$LEO" commit -q -m "inbox: bezel watch note from bezelbub" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" &&
    { git -C "$LEO" push -q || { git -C "$LEO" pull -q --rebase && git -C "$LEO" push -q; }; }
}

fail_week() {
  local why="$1" n
  n=$(( $(cat "$FAILS" 2>/dev/null || echo 0) + 1 ))
  echo "$n" > "$FAILS"
  log "check failed ($why); $n week(s) running"
  if [ "$n" -ge 2 ]; then
    tell_leo "The weekly check of Apple's bezel downloads has failed $n weeks running, so new bezels could be going unnoticed. Last error: $why. Log: \`journalctl -u bezel-watch\` on dgrhub. Please route to a bezelbub session." "proposed-by-agent"
  fi
  exit 1
}

log "bezel watch starting"
git pull -q --ff-only || fail_week "git pull of the bezelbub clone failed"

python3 -I Scripts/bezel-watch/check.py --state "$STATE" --out "$WORK/changes.json"; rc=$?
if [ "$rc" -eq 2 ]; then
  log "check failed; retrying in 600s"
  sleep 600
  python3 -I Scripts/bezel-watch/check.py --state "$STATE" --out "$WORK/changes.json"; rc=$?
fi
[ "$rc" -eq 2 ] && fail_week "check.py could not read Apple's Design Resources page"
rm -f "$FAILS"
[ "$rc" -eq 0 ] && { log "nothing new"; exit 0; }

log "new or re-uploaded packs; starting the integration session"
rm -rf "$WORK/dl" "$WORK/mnt" "$WORK/result.md"; mkdir -p "$WORK/dl" "$WORK/mnt"
PROMPT="$(cat Scripts/bezel-watch/prompt.md)

WORK=$WORK
changes.json: $WORK/changes.json
State file this run compares against: $STATE"
claude -p "$PROMPT" --model "$MODEL" \
  --setting-sources project --strict-mcp-config --add-dir "$WORK" \
  --allowedTools Read Write Edit Glob Grep \
    "Bash(curl *)" "Bash(echo *)" "Bash(hdiutil *)" "Bash(sips *)" "Bash(cmp *)" "Bash(shasum *)" \
    "Bash(file *)" "Bash(ls *)" "Bash(find *)" "Bash(mkdir *)" "Bash(cp *)" "Bash(mv *)" "Bash(cd *)" \
    "Bash(swift *)" "Bash(git *)" "Bash(python3 *)" "Bash(.build/*)" "Bash(BezelbubKit/.build/*)" \
    "Bash(jq *)" "Bash(head *)" "Bash(tail *)" "Bash(wc *)" "Bash(date *)" \
  | tail -c 4000
crc=${PIPESTATUS[0]}

# Detach anything the session left mounted, and drop the downloads (they can be 450 MB each).
for m in "$WORK"/mnt/*; do [ -d "$m" ] && hdiutil detach -quiet "$m" 2>/dev/null; done
rm -rf "$WORK/dl"

result="$(head -1 "$WORK/result.md" 2>/dev/null)"
note="$(tail -n +2 "$WORK/result.md" 2>/dev/null | tr '\n' ' ' | sed 's/  */ /g; s/^ //; s/ $//')"
log "session exit $crc, $result"
case "$result" in
  "RESULT: nothing-new") log "re-upload only; leo not told" ;;
  "RESULT: built") tell_leo "$note" "Charlie asked for this job on 2026-12-12 (decided-by-user); the integration is proposed-by-agent" ;;
  "RESULT: needs-charlie") tell_leo "Needs Charlie. $note" "proposed-by-agent" ;;
  "RESULT: failed") tell_leo "Apple posted new or changed bezels, but building them in failed. $note Please route to a bezelbub session." "proposed-by-agent" ;;
  *) tell_leo "Apple posted new or changed bezels ($(python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(", ".join(x["url"].rsplit("/",1)[1] for x in d["new"]+d["changed"]))' "$WORK/changes.json")), but the integration session ended without a result (exit $crc). Log: \`journalctl -u bezel-watch\` on dgrhub. Please route to a bezelbub session." "proposed-by-agent" ;;
esac
log "bezel watch done"
