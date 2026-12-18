#!/usr/bin/env bash
# Store one environment's secrets in a set of GitHub repositories (uses the gh CLI, already logged in).
# The environment itself (cluster, registry, namespace, sizes) is NOT set here: it lives in
# shield-delivery-pipeline/environments/<env>.yaml.
#
#   configure-environment.sh -e dev -o my-org [-c cloud-credentials.json] [-k deploy-keys] [-a app-secrets.json] repo1 repo2 ...
#
#   -c  cloud credentials JSON  -> secret CLOUD_CREDENTIALS_<ENV>
#         aks:        {"clientId","clientSecret","tenantId","subscriptionId"}
#         kubeconfig: {"kubeconfig":"<base64>","registry":{"server","username","password"}}
#   -k  deploy keys file        -> secret GIT_DEPLOY_KEYS (read-only private keys, concatenated; not per environment).
#                                  Include the key of shield-delivery-pipeline and of every private build dependency.
#   -a  app secrets JSON object -> secret APP_SECRETS_<ENV> (usually different per repository: run once per repo)
# Secret values are read from files and never printed. Re-run it whenever a value changes (e.g. a new lab subscription).
set -euo pipefail
env="" org="" creds="" keys="" app=""
while getopts "e:o:c:k:a:" opt; do
  case $opt in e) env=$OPTARG ;; o) org=$OPTARG ;; c) creds=$OPTARG ;; k) keys=$OPTARG ;; a) app=$OPTARG ;; *) exit 2 ;; esac
done
shift $((OPTIND - 1))
[ -n "$env" ] && [ -n "$org" ] && [ "$#" -gt 0 ] || { sed -n '2,16p' "$0"; exit 2; }
ENV_UPPER=$(tr '[:lower:]-' '[:upper:]_' <<<"$env")
GH=${GH:-gh}
for f in "$creds" "$app"; do
  [ -z "$f" ] || jq -e 'type == "object"' "$f" >/dev/null || { echo "$f is not a JSON object" >&2; exit 1; }
done
for repo in "$@"; do
  r="$org/$repo"
  [ -z "$creds" ] || "$GH" secret set "CLOUD_CREDENTIALS_$ENV_UPPER" -R "$r" < "$creds"
  [ -z "$keys" ]  || "$GH" secret set GIT_DEPLOY_KEYS -R "$r" < "$keys"
  [ -z "$app" ]   || "$GH" secret set "APP_SECRETS_$ENV_UPPER" -R "$r" < "$app"
  echo "configured $r ($env)"
done
