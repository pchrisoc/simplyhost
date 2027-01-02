#!/usr/bin/env bash
# SimplyDeck: Arduino serial and development tools.
# Deliberately delegates to the installed control center rather than duplicating it.
set -Eeuo pipefail
if ! command -v simplydeck >/dev/null 2>&1; then
  printf '%s\n' 'SimplyDeck is not installed. Run the installer as your normal user:' \
    '  curl -fsSL https://scripts.simplyhost.org/simplydeck.sh -o /tmp/simplydeck.sh' \
    '  bash /tmp/simplydeck.sh' >&2
  exit 1
fi
# When launched with curl | bash, restore terminal input for checkbox menus.
if [[ ! -t 0 ]] && ( : </dev/tty ) 2>/dev/null; then
  exec simplydeck arduino "$@" </dev/tty
fi
exec simplydeck arduino "$@"
