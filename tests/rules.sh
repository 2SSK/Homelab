#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

readarray -t release < <(uv run python - <<'PY'
import yaml
from pathlib import Path

defaults = yaml.safe_load(Path("roles/prometheus/defaults/main.yml").read_text())
print(defaults["prometheus_version"])
print(defaults["prometheus_sha256"])
print(defaults["prometheus_arch"])
PY
)

version="${release[0]}"
sha256="${release[1]}"
arch="${release[2]}"
archive_name="prometheus-${version}.linux-${arch}.tar.gz"
url="https://github.com/prometheus/prometheus/releases/download/v${version}/${archive_name}"
cache_dir=".cache/prometheus-${version}-${arch}"
archive="${cache_dir}/${archive_name}"
promtool="${cache_dir}/promtool"

if [[ ! -x "${promtool}" ]]; then
	mkdir -p "${cache_dir}"

	if [[ ! -f "${archive}" ]] || ! echo "${sha256}  ${archive}" | sha256sum --check --status; then
		curl --fail --location --silent --show-error --output "${archive}.tmp" "${url}"
		echo "${sha256}  ${archive}.tmp" | sha256sum --check --status
		mv "${archive}.tmp" "${archive}"
	fi

	tar -xzf "${archive}" -C "${cache_dir}" --strip-components=1 \
		"prometheus-${version}.linux-${arch}/promtool"
	chmod +x "${promtool}"
fi

for rule in roles/prometheus/files/rules/*.yml; do
	"${promtool}" check rules "${rule}"
done

"${promtool}" test rules tests/rules/*_test.yml
