#!/usr/bin/env bash
# INKHORN: self-test for inkhorn-rerun-capacity-cancelled.sh, a copy of Inkhorn's
# scripts/ci/test-rerun-capacity-cancelled.sh. A fake `gh` serves canned runs, jobs, and annotations. Run it before
# changing the retry script.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0
capacity='The job was not acquired by Runner of type hosted even after multiple attempts'

# The fake gh. Run state: each call takes the next line of states (the last line repeats). Jobs: jobs-<attempt>.json.
# Annotations: annotations-<job id>.txt. A rerun appends "rerun" to calls.
mkdir -p "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
dir="$FAKE_GH_DIR"
[ "$1" = api ] || exit 2
shift
if [ "$1" = -X ]; then
  [ "$2" = POST ] && [[ "$3" == */rerun-failed-jobs ]] || exit 2
  echo rerun >>"$dir/calls"
  exit 0
fi
case "$1" in
  */attempts/*/jobs*)
    attempt="${1#*/attempts/}"
    cat "$dir/jobs-${attempt%%/*}.json"
    ;;
  */check-runs/*/annotations)
    id="${1#*/check-runs/}"
    cat "$dir/annotations-${id%%/*}.txt" 2>/dev/null || true
    ;;
  */actions/runs/*)
    head -n 1 "$dir/states"
    if [ "$(wc -l <"$dir/states")" -gt 1 ]; then
      tail -n +2 "$dir/states" >"$dir/states.next"
      mv "$dir/states.next" "$dir/states"
    fi
    ;;
  *) exit 2 ;;
esac
FAKE
chmod +x "$work/bin/gh"

# job <id> <name> <status> <conclusion> <steps>
job() {
  local steps="[]"
  [ "$5" -gt 0 ] && steps='[{"name":"Set up job"}]'
  printf '{"id":%s,"name":"%s","status":"%s","conclusion":%s,"steps":%s}' "$1" "$2" "$3" "$4" "$steps"
}

# scenario <name> <attempt> <expected exit> <expected reruns>, with the files already in $dir.
check() {
  local name="$1" attempt="$2" expected_exit="$3" expected_reruns="$4" actual_exit=0 reruns
  FAKE_GH_DIR="$dir" PATH="$work/bin:$PATH" POLL_SECONDS=0 \
    "$here/inkhorn-rerun-capacity-cancelled.sh" nadcock/test 1 "$attempt" >"$dir/out" 2>&1 || actual_exit=$?
  reruns="$(grep -c rerun "$dir/calls" 2>/dev/null || true)"
  if [ "$actual_exit" = "$expected_exit" ] && [ "${reruns:-0}" = "$expected_reruns" ]; then
    echo "ok   $name: exit $actual_exit, $expected_reruns rerun(s)"
  else
    echo "FAIL $name: expected exit $expected_exit and $expected_reruns rerun(s), got exit $actual_exit and ${reruns:-0}"
    sed 's/^/     /' "$dir/out"
    failures=$((failures + 1))
  fi
}

new() {
  dir="$work/$1"
  mkdir -p "$dir"
  : >"$dir/calls"
}

new capacity-once
printf 'completed 1\nin_progress 2\n' >"$dir/states"
echo "[$(job 11 macOS completed '"cancelled"' 0),$(job 12 Linux completed '"success"' 3)]" >"$dir/jobs-1.json"
echo "$capacity" >"$dir/annotations-11.txt"
echo "[$(job 21 macOS in_progress null 2)]" >"$dir/jobs-2.json"
check "capacity cancellation is rerun once, then has a runner" 1 0 1

new capacity-twice
printf 'completed 1\ncompleted 2\ncompleted 2\nin_progress 3\n' >"$dir/states"
echo "[$(job 11 macOS completed '"cancelled"' 0)]" >"$dir/jobs-1.json"
echo "[$(job 21 macOS completed '"cancelled"' 0)]" >"$dir/jobs-2.json"
echo "[$(job 31 macOS in_progress null 1)]" >"$dir/jobs-3.json"
echo "$capacity" >"$dir/annotations-11.txt"
echo "$capacity" >"$dir/annotations-21.txt"
check "cancelled again before starting: rerun again" 1 0 2

new cap-reached
printf 'completed 4\n' >"$dir/states"
for attempt in 1 2 3 4; do
  echo "[$(job "${attempt}1" macOS completed '"cancelled"' 0)]" >"$dir/jobs-$attempt.json"
  echo "$capacity" >"$dir/annotations-${attempt}1.txt"
done
check "three reruns already: stop with an error" 4 1 0

new real-failure-too
printf 'completed 1\n' >"$dir/states"
echo "[$(job 11 macOS completed '"cancelled"' 0),$(job 12 Linux completed '"failure"' 5)]" >"$dir/jobs-1.json"
echo "$capacity" >"$dir/annotations-11.txt"
check "a real failure in the same attempt: nothing rerun" 1 0 0

new started-then-cancelled
printf 'completed 1\n' >"$dir/states"
echo "[$(job 11 macOS completed '"cancelled"' 4)]" >"$dir/jobs-1.json"
echo "$capacity" >"$dir/annotations-11.txt"
check "a job that ran steps: never rerun" 1 0 0

new cancelled-no-annotation
printf 'completed 1\n' >"$dir/states"
echo "[$(job 11 macOS completed '"cancelled"' 0)]" >"$dir/jobs-1.json"
check "cancelled before starting without the capacity annotation: not rerun" 1 0 0

new timed-out
printf 'completed 1\n' >"$dir/states"
echo "[$(job 11 macOS completed '"timed_out"' 0)]" >"$dir/jobs-1.json"
echo "$capacity" >"$dir/annotations-11.txt"
check "timed out: not rerun" 1 0 0

new all-green
printf 'completed 1\n' >"$dir/states"
echo "[$(job 11 macOS completed '"success"' 3),$(job 12 Mac completed '"skipped"' 0)]" >"$dir/jobs-1.json"
check "all green: nothing to do" 1 0 0

new not-latest
printf 'completed 2\n' >"$dir/states"
echo "[$(job 11 macOS completed '"cancelled"' 0)]" >"$dir/jobs-1.json"
echo "$capacity" >"$dir/annotations-11.txt"
check "an older attempt: left alone" 1 0 0

new in-progress-first
printf 'in_progress 1\nin_progress 1\ncompleted 1\nin_progress 2\n' >"$dir/states"
echo "[$(job 11 macOS completed '"cancelled"' 0)]" >"$dir/jobs-1.json"
echo "$capacity" >"$dir/annotations-11.txt"
echo "[$(job 21 macOS in_progress null 1)]" >"$dir/jobs-2.json"
check "waits for a run in progress, then reruns" 1 0 1

if [ "$failures" -ne 0 ]; then
  echo "$failures retry self-test case(s) failed"
  exit 1
fi
echo "All retry self-test cases passed"
