#!/usr/bin/env bash
# Requests a benchmark of the current status-go develop HEAD on the
# gha-benchmarks branch by updating benchmark-request.txt through the GitHub API.
# Scheduled workflows only run from the default branch, so run this from cron:
#   30 2 * * * /path/to/request_nightly.sh
set -o nounset -o errexit -o pipefail

repo=status-im/status-go-benchmarks
branch=gha-benchmarks
file=benchmark-request.txt
gh=$(command -v gh || echo /bin/gh)

sha=$("${gh}" api "repos/${repo}/contents/${file}?ref=${branch}" -q .sha)
content=$(printf -- '- - 3 nightly-%s\n' "$(date -u +%F)" | base64 -w0)
"${gh}" api -X PUT "repos/${repo}/contents/${file}" \
  -f message="Request nightly benchmark $(date -u +%F)" \
  -f content="${content}" -f sha="${sha}" -f branch="${branch}" -q .commit.sha
