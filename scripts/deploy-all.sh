#!/usr/bin/env bash
# Deploy a project's services to one environment, in waves. Every repository in a wave is dispatched at once; the next
# wave starts when all of them succeeded. Each wave is one argument (repository names separated by spaces).
#
#   deploy-all.sh -e dev -o my-org [-w deploy.yml] "config-service" "orders payments" "gateway" "ui"
set -euo pipefail
env="" org="" wf="deploy.yml"
while getopts "e:o:w:" opt; do
  case $opt in e) env=$OPTARG ;; o) org=$OPTARG ;; w) wf=$OPTARG ;; *) exit 2 ;; esac
done
shift $((OPTIND - 1))
[ -n "$env" ] && [ -n "$org" ] && [ "$#" -gt 0 ] || { sed -n '2,5p' "$0"; exit 2; }
GH=${GH:-gh}

dispatch() {   # prints the run id of the dispatched run
  local r=$1 before id=""
  before=$("$GH" run list -R "$r" -w "$wf" -L 1 --json databaseId --jq '.[0].databaseId // 0')
  "$GH" workflow run "$wf" -R "$r" -f environment="$env" >/dev/null
  for _ in $(seq 1 30); do
    id=$("$GH" run list -R "$r" -w "$wf" -L 1 --json databaseId --jq '.[0].databaseId // 0')
    [ "$id" != "$before" ] && { echo "$id"; return; }
    sleep 3
  done
  echo "could not find the run for $r" >&2; return 1
}

wave=0
for group in "$@"; do
  wave=$((wave + 1)); declare -A runs=()
  for repo in $group; do
    runs[$repo]=$(dispatch "$org/$repo")
    echo "wave $wave: $repo -> https://github.com/$org/$repo/actions/runs/${runs[$repo]}"
  done
  failed=0
  for repo in "${!runs[@]}"; do
    if "$GH" run watch "${runs[$repo]}" -R "$org/$repo" --exit-status --interval 20 >/dev/null 2>&1; then
      echo "wave $wave: $repo OK"
    else
      echo "wave $wave: $repo FAILED (https://github.com/$org/$repo/actions/runs/${runs[$repo]})"; failed=1
    fi
  done
  unset runs
  [ "$failed" = 0 ] || { echo "Stopping after wave $wave."; exit 1; }
done
echo "All waves deployed to $env."
