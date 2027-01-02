#!/usr/bin/env bash
# SimplyDeck installer (SimplyHost): 29-command control center, SimplyDeck logo, SimplyHost colors and keyboard checkboxes.
set -Eeuo pipefail
if [[ ${EUID} == 0 ]]; then
  echo 'Run SimplyDeck setup as your regular user, not sudo/root. It requests sudo only for system installation.' >&2
  exit 1
fi
if ! command -v python3 >/dev/null || ! python3 -c 'import sys; assert sys.version_info >= (3,11)' 2>/dev/null; then
  echo 'Python 3.11+ is required. Run: sudo apt update && sudo apt install -y python3 curl ca-certificates' >&2
  exit 1
fi
if [[ -n ${BASH_SOURCE[0]:-} && -f ${BASH_SOURCE[0]} ]]; then
  parent="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [[ -f "$parent/setup.py" && -f "$parent/catalog.json" ]]; then
    exec python3 -I "$parent/setup.py" "$@"
  fi
fi
# Default to the tested release; --ref=main explicitly opts into the latest development revision.
ref=96c0efaeaf6eec8b4d43fab6e41e362c5a5f219f
# Accept a deliberate override for testing or installing a previous release.
if [[ ${1:-} == --ref=* ]]; then ref="${1#*=}"; shift; fi
[[ "$ref" == main || "$ref" =~ ^[a-f0-9]{40}$ ]] || { echo 'Invalid SimplyDeck ref' >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
curl --retry 4 --retry-all-errors --connect-timeout 15 --max-time 180 -fsSL \
  "https://github.com/pchrisoc/SimplyDeck/archive/$ref.tar.gz" -o "$tmp/source.tar.gz"
tar -xzf "$tmp/source.tar.gz" -C "$tmp"
dirs=("$tmp"/SimplyDeck-*)
[[ ${#dirs[@]} == 1 && -f ${dirs[0]}/install/setup.py ]] || { echo 'Invalid SimplyDeck archive' >&2; exit 1; }
python3 -I "${dirs[0]}/install/setup.py" "$@"
