#!/usr/bin/env bash
# SimplyDeck: Configurable terminal and graphical monitoring dashboard.
# Deliberately delegates to the installed control center rather than duplicating it.
set -Eeuo pipefail
if ! command -v simplydeck >/dev/null 2>&1; then
  printf '%s\n' 'SimplyDeck is not installed. Run the installer as your normal user:' \
    '  curl -fsSL https://scripts.simplyhost.org/sd-install.sh -o /tmp/sd-install.sh' \
    '  bash /tmp/sd-install.sh' >&2
  exit 1
fi
# When launched with curl | bash, restore terminal input for checkbox menus.
if [[ ! -t 0 ]] && ( : </dev/tty ) 2>/dev/null; then
  exec simplydeck dashboard "$@" </dev/tty
fi
exec simplydeck dashboard "$@"
