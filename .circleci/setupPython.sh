#!/usr/bin/env bash
set -euo pipefail

# CI uses Linux amd64 in both Wolfram images. Install a separate managed Python;
# the distribution's interpreter is not changed.
setReplaceRoot=$(cd "$(dirname "$0")/.." && pwd)
cd "${setReplaceRoot}"

# To update, set uvVersion, and required-version in pyproject.toml, to the latest version from
# https://github.com/astral-sh/uv/releases. Set uvSha256 to the hash from the .sha256 file of uvArchive in that release.
# Then run `uv lock`.
uvVersion=0.14.0
uvSha256=faea6f7a44be208b108a0356a889cad02491e558920276c8622cf8c9d2caca08
uvArchive=uv-x86_64-unknown-linux-musl.tar.gz
uvTemporary=$(mktemp -d)
trap 'rm -rf "${uvTemporary}"' EXIT
curl --fail --location --retry 3 \
  "https://github.com/astral-sh/uv/releases/download/${uvVersion}/${uvArchive}" \
  --output "${uvTemporary}/${uvArchive}"
printf '%s  %s\n' "${uvSha256}" "${uvTemporary}/${uvArchive}" | sha256sum --check
# Extract only after verifying the pinned release archive.
tar -xzf "${uvTemporary}/${uvArchive}" -C "${uvTemporary}"
"${uvTemporary}/uv-x86_64-unknown-linux-musl/uv" sync \
  --locked --managed-python --python "$(<.python-version)"
.venv/bin/python --version
