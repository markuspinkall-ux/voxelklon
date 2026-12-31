#!/bin/bash
set -euo pipefail
mode="${1:?encrypt or decrypt}" dir="${2:?package directory}"
[[ -n "${HS_EARLY_ARTIFACT_KEY:-}" && ${#HS_EARLY_ARTIFACT_KEY} -ge 32 ]] || { echo "HS_EARLY_ARTIFACT_KEY fehlt oder ist zu kurz." >&2; exit 1; }
shopt -s nullglob
if [[ "$mode" == encrypt ]]; then
  for f in "$dir"/*; do
    openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:HS_EARLY_ARTIFACT_KEY -in "$f" -out "$f.enc"
    rm "$f"
  done
elif [[ "$mode" == decrypt ]]; then
  files=("$dir"/*.enc)
  [[ ${#files[@]} -gt 0 ]] || { echo "Verschlüsselte Pakete fehlen." >&2; exit 1; }
  for f in "${files[@]}"; do
    openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:HS_EARLY_ARTIFACT_KEY -in "$f" -out "${f%.enc}"
    rm "$f"
  done
  (cd "$dir" && sha256sum -c SHA256SUMS)
else exit 2
fi
