#!/usr/bin/env bash
# Pack the code into dist/. It calls no AWS. Needs uv and zip.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf dist
mkdir -p dist
root=$PWD

curl -fsSL -o dist/rds-certificates.pem https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem
for folder in functions/*/; do
  name=$(basename "$folder")
  [ "$name" = common ] && continue
  build=$(mktemp -d)
  cp "$folder"*.py functions/common/*.py "$build"
  if [ -f "${folder}requirements.txt" ]; then
    uv pip install --quiet --target "$build" --python-version 3.14 --python-platform aarch64-manylinux_2_28 --only-binary :all: -r "${folder}requirements.txt"
    cp dist/rds-certificates.pem "$build"
  fi
  (cd "$build" && zip -qr "$root/dist/${name//_/-}.zip" .)
  rm -r "$build"
done
(cd canaries/home && zip -qr "$root/dist/home.zip" .)
rm dist/rds-certificates.pem
ls dist
