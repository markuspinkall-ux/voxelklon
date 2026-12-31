#!/bin/bash
# Called only by the validated main-branch release job. No access keys in artifacts.
set -euo pipefail
v="${1:?version}" packages="${2:?package directory}"
notes="Windows: hijacked-ship-windows.zip entpacken und HijackedShip.exe starten. Linux: hijacked-ship-linux.tar.gz entpacken und HijackedShip.x86_64 starten. destroy-all-linux.tar.gz ist für den Spielserver, hijacked-ship-forum.tar.gz für das Forum."
[[ "$v" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
(cd "$packages" && sha256sum -c SHA256SUMS)
if [[ "${HS_EARLY_ACCESS:-}" != true ]]; then
  if gh release view "$v" >/dev/null 2>&1; then echo "$v gibt es schon."; exit 0; fi
  gh release create "$v" "$packages"/* --target "$GITHUB_SHA" --title "Hijacked Ship $v" --notes "$notes"
  exit 0
fi
# Existing published releases are never replaced. A rerun resumes the original timer.
if gh release view "$v" >/dev/null 2>&1; then
  [[ "$(gh release view "$v" --json isDraft --jq .isDraft)" == true ]] || exit 0
else
  gh release create "$v" --draft --target "$GITHUB_SHA" --title "Hijacked Ship $v" --notes "$notes"
fi
until_at="$(gh release view "$v" --json body --jq .body | sed -n 's/.*HS_EARLY_READY=\([0-9]\{10\}\).*/\1/p' | head -1)"
if [[ -z "$until_at" ]]; then
  gh release upload "$v" "$packages"/* --clobber
  # The two hours start only after all assets are present.
  until_at="$(($(date +%s) + 7200))"
  gh release edit "$v" --notes "$notes"$'\n\n'"<!-- HS_EARLY_READY=$until_at -->"
fi
echo "Vorabzugang bis $(date -u -d "@$until_at" +%FT%TZ)."
delay=$((until_at - $(date +%s)))
if (( delay > 0 )); then sleep "$delay"; fi
# If a newer public release already exists, do not mark this one as latest.
latest="$(gh release list --limit 30 --json tagName,isDraft,isPrerelease --jq '.[] | select(.isDraft == false and .isPrerelease == false) | .tagName' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1 || true)"
if [[ -z "$latest" || "$(printf '%s\n' "$latest" "$v" | sort -V | tail -1)" == "$v" ]]; then
  gh release edit "$v" --draft=false --latest
else
  gh release edit "$v" --draft=false --latest=false
fi
