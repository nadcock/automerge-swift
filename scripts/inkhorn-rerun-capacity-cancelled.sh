#!/usr/bin/env bash
# Reruns the jobs of a GitHub Actions run that GitHub cancelled before they started because no hosted runner picked
# them up. INKHORN: a copy of Inkhorn's scripts/ci/rerun-capacity-cancelled.sh (Inkhorn SPEC.md 18.8; Nick, 2026-12-10);
# keep the two the same.
#
# Usage: inkhorn-rerun-capacity-cancelled.sh <owner/repo> <run id> <run attempt>
# Needs GH_TOKEN with actions: write (read jobs, rerun) and checks: read (annotations). Runs the GitHub CLI only.
#
# Rules:
# - A job qualifies only if it was cancelled, ran no step, and carries GitHub's annotation "The job was not acquired
#   by Runner of type hosted even after multiple attempts".
# - If any other job in the attempt failed, timed out, or was cancelled for another reason, nothing is rerun. Real
#   failures and jobs that started running are never rerun.
# - At most MAX_RERUNS (3) reruns per job, counted as earlier attempts of the run in which the same job was cancelled
#   the same way (manual reruns count too). After that it stops with an error and leaves the run for Nick.
# - It acts only on the run's latest attempt. While the run is in progress it waits. After a rerun it waits until every
#   rerun job has a runner (and stops), or the new attempt finishes (and checks it again).
set -euo pipefail

repo="$1"
run="$2"
attempt="$3"
max_reruns="${MAX_RERUNS:-3}"
poll="${POLL_SECONDS:-60}"
capacity_message='The job was not acquired by Runner of type hosted even after multiple attempts'

run_state() {
  gh api "repos/$repo/actions/runs/$run" --jq '"\(.status) \(.run_attempt)"'
}

jobs_of() {
  gh api "repos/$repo/actions/runs/$run/attempts/$1/jobs?per_page=100" --jq '.jobs'
}

# Prints one line per unsuccessful job in an attempt: "capacity<TAB>name" or "other<TAB>name".
classify() {
  local id steps conclusion name
  jobs_of "$1" | jq -r '.[]
      | select(.status == "completed" and ((.conclusion // "") | IN("success", "skipped", "neutral") | not))
      | [.id, (.steps | length), (.conclusion // "none"), .name] | @tsv' |
    while IFS=$'\t' read -r id steps conclusion name; do
      if [ "$conclusion" = cancelled ] && [ "$steps" -eq 0 ] &&
        grep -qF "$capacity_message" <<<"$(gh api "repos/$repo/check-runs/$id/annotations" --jq '.[].message')"; then
        printf 'capacity\t%s\n' "$name"
      else
        printf 'other\t%s\n' "$name"
      fi
    done
}

# True when every named job in the attempt has a runner or finished after running (a job cancelled again before any
# step does not count; the run is then checked again when it finishes).
all_started() {
  local names="$1" jobs name state
  jobs="$(jobs_of "$attempt")"
  while IFS= read -r name; do
    state="$(jq -r --arg name "$name" '[.[] | select(.name == $name)
        | if .status == "completed" and .conclusion == "cancelled" and (.steps | length) == 0 then "unstarted"
          else .status end][0] // "missing"' <<<"$jobs")"
    case "$state" in
      in_progress | completed) ;;
      *) return 1 ;;
    esac
  done <<<"$names"
}

while :; do
  read -r status latest <<<"$(run_state)"
  if [ "$latest" != "$attempt" ]; then
    echo "Attempt $attempt is not the run's latest ($latest); leaving it."
    exit 0
  fi
  if [ "$status" != completed ]; then
    sleep "$poll"
    continue
  fi

  result="$(classify "$attempt")"
  if [ -z "$result" ]; then
    echo "Attempt $attempt has no unsuccessful jobs."
    exit 0
  fi
  if grep -q '^other' <<<"$result"; then
    echo "Attempt $attempt has failures that are not runner capacity; nothing rerun: $(grep '^other' <<<"$result" | cut -f2 | paste -sd, -)"
    exit 0
  fi
  names="$(cut -f2 <<<"$result")"

  earlier=""
  for ((previous = 1; previous < attempt; previous++)); do
    earlier+="$(classify "$previous" | grep '^capacity' | cut -f2 || true)"$'\n'
  done
  while IFS= read -r name; do
    count="$(grep -cxF -- "$name" <<<"$earlier" || true)"
    if [ "$count" -ge "$max_reruns" ]; then
      echo "::error::\"$name\" was not given a runner after $count reruns; stopping and leaving the run for Nick."
      exit 1
    fi
  done <<<"$names"

  echo "Rerunning jobs GitHub never gave a runner (attempt $attempt): $(paste -sd, - <<<"$names")"
  gh api -X POST "repos/$repo/actions/runs/$run/rerun-failed-jobs" >/dev/null
  attempt=$((attempt + 1))

  while :; do
    sleep "$poll"
    read -r status latest <<<"$(run_state)"
    if [ "$latest" -lt "$attempt" ]; then
      continue
    fi
    if [ "$latest" -gt "$attempt" ]; then
      echo "The run was rerun again elsewhere (attempt $latest); leaving it."
      exit 0
    fi
    if [ "$status" = completed ]; then
      break
    fi
    if all_started "$names"; then
      echo "Every rerun job has a runner (attempt $attempt)."
      exit 0
    fi
  done
done
