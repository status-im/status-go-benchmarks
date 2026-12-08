#!/usr/bin/env bash
# Runs the status-go benchmark suite for one commit on a GitHub Actions runner.
#
# Usage: gha_bench.sh <status-go-dir> <delivery-mode> <out-dir>
#
# delivery-mode is one of:
#   runtime   - the commit selects the messaging backend at runtime; go-waku and
#               logos-delivery run against one image.
#   build-tag - logos-delivery needs a second image built with the logos_delivery tag.
#   none      - go-waku only.
#
# go-waku results are written to <out-dir>, logos-delivery results to
# <out-dir>/logos-delivery, matching the layout of the benchmarks repo.
set -o nounset -o pipefail

sg_dir=$1
mode=$2
out_dir=$(realpath -m "$3")

# Benchmark harness that runs both backends (status-im/status-go#8167).
HARNESS_COMMIT=92fbd26855a054933e9d63a422dfa869b3b0f2b0
HARNESS_FILES=(
  scripts/run_benchmark.sh
  test/functional/conftest.py
  test/functional/utils/config.py
  test/functional/clients/status_backend.py
)

cd "${sg_dir}"
results="test/functional/.results/benchmarks"
mkdir -p "${out_dir}"
export FUNCTIONAL_TESTS_DOCKER_UID
FUNCTIONAL_TESTS_DOCKER_UID=$(id -u)

# harbor.status.im is not reachable from GitHub-hosted runners.
if grep -q 'harbor.status.im/wakuorg/nwaku:v0.39.2' test/functional/docker-compose.waku.yml; then
  export WAKU_IMAGE=wakuorg/nwaku:v0.39.2
fi

if [[ "${mode}" == "runtime" ]] && ! grep -q -- '--messaging-backend' scripts/run_benchmark.sh; then
  git fetch -q --depth 1 origin "${HARNESS_COMMIT}"
  git checkout -q "${HARNESS_COMMIT}" -- "${HARNESS_FILES[@]}"
fi

./scripts/run_benchmark.sh
exit_code=$?
cp -r "${results}/." "${out_dir}/" || true

if [[ "${mode}" == "build-tag" ]]; then
  sed -i 's|^docker build \. \\$|docker build . --build-arg "build_tags=gowaku_no_rln logos_delivery" \\|' scripts/run_benchmark.sh
  grep -q 'build_tags=gowaku_no_rln logos_delivery' scripts/run_benchmark.sh || {
    echo "Failed to add the logos_delivery build tag to run_benchmark.sh" >&2
    exit 1
  }
  BUILD_ID="${BUILD_ID}-ld" ./scripts/run_benchmark.sh || echo "Benchmark failed on logos-delivery" >&2
  mkdir -p "${out_dir}/logos-delivery"
  cp -r "${results}/." "${out_dir}/logos-delivery/" || true
fi

exit ${exit_code}
