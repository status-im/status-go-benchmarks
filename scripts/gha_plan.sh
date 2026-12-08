#!/usr/bin/env bash
# Prints the GitHub Actions benchmark matrix as JSON.
#
# Usage: gha_plan.sh <status-go-dir> <reps> [from-date to-date]
#
# Without dates, plans a single run of the status-go develop HEAD.
# With dates, plans one run per distinct develop commit that was HEAD at
# 02:00 UTC on each night in [from-date, to-date], timestamped with the
# first such night, as the nightly Jenkins job would have picked it.
set -o nounset -o errexit -o pipefail

sg_dir=$1
reps=$2
from=${3:-}
to=${4:-}

# First commit that selects the messaging backend at runtime.
RUNTIME_BACKEND_COMMIT=8e0fc3441
# First commit that builds liblogosdelivery into the image with the logos_delivery tag.
TAG_BACKEND_COMMIT=9747988cc

cd "${sg_dir}"

delivery_mode() {
  if git merge-base --is-ancestor "${RUNTIME_BACKEND_COMMIT}" "$1"; then
    echo runtime
  elif git merge-base --is-ancestor "${TAG_BACKEND_COMMIT}" "$1"; then
    echo build-tag
  else
    echo none
  fi
}

entries=()
if [[ -z "${from}" ]]; then
  commit=$(git rev-parse origin/develop)
  entries+=("$(date -u '+%Y%m%dT%H%M%S') ${commit}")
else
  day=${from}
  last=""
  while [[ ! "${day}" > "${to}" ]]; do
    commit=$(git rev-list -1 --first-parent --before="${day} 02:00 UTC" origin/develop)
    if [[ "${commit}" != "${last}" ]]; then
      entries+=("$(date -u -d "${day}" '+%Y%m%d')T030000 ${commit}")
      last=${commit}
    fi
    day=$(date -u -d "${day} + 1 day" '+%F')
  done
fi

for entry in "${entries[@]}"; do
  read -r night commit <<<"${entry}"
  mode=$(delivery_mode "${commit}")
  for rep in $(seq 1 "${reps}"); do
    printf '{"night":"%s","commit":"%s","short":"%s","delivery":"%s","rep":%d}\n' \
      "${night}" "${commit}" "${commit:0:9}" "${mode}" "${rep}"
  done
done | jq -s -c '{include: .}'
