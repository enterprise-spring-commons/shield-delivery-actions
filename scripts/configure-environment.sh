#!/usr/bin/env bash
# Store one environment's deployment settings in a set of GitHub repositories (uses the gh CLI, already logged in).
#
#   configure-environment.sh -e dev -o my-org -t target.json -c cloud-credentials.json [-k deploy-keys] repo1 repo2 ...
#
#   -t  target JSON          -> repository variable K8S_TARGET_<ENV>
#   -c  cloud credentials    -> secret CLOUD_CREDENTIALS_<ENV>
#   -k  deploy keys file     -> secret GIT_DEPLOY_KEYS (private keys, concatenated; not per environment)
# Secret values are read from files and never printed. Re-run it whenever a value changes (e.g. a new lab subscription).
set -euo pipefail
env="" org="" target="" creds="" keys=""
while getopts "e:o:t:c:k:" opt; do
  case $opt in e) env=$OPTARG ;; o) org=$OPTARG ;; t) target=$OPTARG ;; c) creds=$OPTARG ;; k) keys=$OPTARG ;; *) exit 2 ;; esac
done
shift $((OPTIND - 1))
[ -n "$env" ] && [ -n "$org" ] && [ "$#" -gt 0 ] || { sed -n '2,10p' "$0"; exit 2; }
ENV_UPPER=$(tr '[:lower:]-' '[:upper:]_' <<<"$env")
GH=${GH:-gh}
if [ -n "$target" ]; then jq -e 'type == "object"' "$target" >/dev/null || { echo "$target is not a JSON object" >&2; exit 1; }; fi
if [ -n "$creds" ]; then jq -e 'type == "object"' "$creds" >/dev/null || { echo "$creds is not a JSON object" >&2; exit 1; }; fi
for repo in "$@"; do
  r="$org/$repo"
  [ -n "$target" ] && "$GH" variable set "K8S_TARGET_$ENV_UPPER" -R "$r" --body "$(jq -c . "$target")"
  [ -n "$creds" ] && "$GH" secret set "CLOUD_CREDENTIALS_$ENV_UPPER" -R "$r" < "$creds"
  [ -n "$keys" ] && "$GH" secret set GIT_DEPLOY_KEYS -R "$r" < "$keys"
  echo "configured $r ($env)"
done
