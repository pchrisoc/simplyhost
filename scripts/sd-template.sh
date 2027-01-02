#!/usr/bin/env bash
# SimplyDeck starter template — standalone on DietPi/Linux (Bash 4.3+).
# Copy this file, rename it sd-<feature>.sh, customize the section below.
if [[ "${BASH_SOURCE[0]:-}" == "$0" || -z "${BASH_SOURCE[0]:-}" ]]; then
  set -Eeuo pipefail
fi

# ========== CUSTOMIZE HERE ==========
TITLE="SimplyDeck template"
ACTION_IDS=(system storage network)
ACTION_LABELS=("Show system information" "Show storage information" "Show network interfaces")
DEFAULT_IDS=(system)

# Replace these example actions with your own functions.
# Keep side effects here, never in the menu or planning stage.
run_action() {
  case "$1" in
    system) uname -a ;;
    storage) df -h / ;;
    network)
      if command -v ip >/dev/null 2>&1; then ip -brief address
      else printf '%s\n' 'ip is not installed; no network changes made.' >&2; return 1; fi ;;
    *) printf 'Unknown action: %s\n' "$1" >&2; return 2 ;;
  esac
}
# ========== END CUSTOMIZATION ==========

die() { printf 'Error: %s\n' "$*" >&2; exit 2; }

logo() {
  # Identical visible artwork to SimplyHost's template/Neovim installer.
  cat <<'LOGO'
   _____ _                 _
  / ____(_)               | |
 | (___  _ _ __ ___  _ __ | |_   _
  \___ \| | '_ ` _ \| '_ \| | | | |
  ____) | | | | | | | |_) | | |_| |
 |_____/|_|_| |_| |_| .__/|_|\__, |
    _    _          | |       __/ |
   | |  | |         | |      |___/
   | |__| | ___  ___| |_
   |  __  |/ _ \/ __| __|
   | |  | | (_) \__ \ |_
   |_|  |_|\___/|___/\__|
LOGO
}

# Print stable selected IDs on stdout, render on /dev/tty.
# Escape or q returns 130, empty Enter returns success with no selected IDs.
choose_multi() {
  local row col i selected=0 key sequence marker first visible header lines all
  local -a checked=()
  for i in "${!ACTION_IDS[@]}"; do
    checked[$i]=0
    local id
    for id in "${DEFAULT_IDS[@]}"; do
      [[ "$id" != "${ACTION_IDS[i]}" ]] || checked[$i]=1
    done
  done

  # Do not read piped shell source as keyboard input.
  if ! { exec 3<>/dev/tty; } 2>/dev/null; then
    printf 'Interactive terminal required. Use --select ID[,ID...] --dry-run or --apply.\n' >&2
    return 2
  fi

  while :; do
    row=24 col=80
    if lines=$(stty size <&3 2>/dev/null); then
      read -r row col <<<"$lines"
    fi
    [[ "$row" =~ ^[0-9]+$ && "$col" =~ ^[0-9]+$ && "$row" -ge 7 && "$col" -ge 15 ]] || {
      printf 'Terminal is too small. Enlarge it or use --select.\n' >&2
      exec 3>&-
      return 2
    }

    printf '\033[2J\033[H' >&3
    if (( row >= 21 && col >= 36 )); then logo >&3; header=12
    else printf ' SIMPLYHOST\n' >&3; header=1; fi

    printf '%.*s\n' "$((col - 1))" " SIMPLYDECK / $TITLE" >&3
    printf '%.*s\n' "$((col - 1))" ' Up/Down: move | Space: toggle | Enter: confirm' >&3
    printf '%.*s\n' "$((col - 1))" ' A: all/clear | Esc/q: back' >&3
    visible=$((row - header - 4))
    (( visible >= 1 )) || visible=1
    first=$((selected - visible + 1))
    (( first >= 0 )) || first=0
    for ((i=first; i<${#ACTION_IDS[@]} && i<first+visible; i++)); do
      marker=' '
      [[ "${checked[i]}" -eq 0 ]] || marker=x
      if (( i == selected )); then
        printf '\033[7m%.*s\033[0m\n' "$((col - 1))" " > [$marker] ${ACTION_LABELS[i]}" >&3
      else
        printf '%.*s\n' "$((col - 1))" "   [$marker] ${ACTION_LABELS[i]}" >&3
      fi
    done
    printf '%.*s' "$((col - 1))" " Option $((selected+1))/${#ACTION_IDS[@]}" >&3

    if ! IFS= read -r -s -n 1 key <&3; then exec 3>&-; return 130; fi
    case "$key" in
      $'\033')
        sequence=''
        IFS= read -r -s -n 2 -t 0.15 sequence <&3 || true
        case "$sequence" in
          '[A'|'OA') selected=$(((selected + ${#ACTION_IDS[@]} - 1) % ${#ACTION_IDS[@]})) ;;
          '[B'|'OB') selected=$(((selected + 1) % ${#ACTION_IDS[@]})) ;;
          *) printf '\n' >&3; exec 3>&-; return 130 ;;
        esac ;;
      k) selected=$(((selected + ${#ACTION_IDS[@]} - 1) % ${#ACTION_IDS[@]})) ;;
      j) selected=$(((selected + 1) % ${#ACTION_IDS[@]})) ;;
      ' ') checked[$selected]=$((1 - checked[selected])) ;;
      a|A)
        all=1
        for i in "${!ACTION_IDS[@]}"; do
          if (( checked[i] == 0 )); then all=0; break; fi
        done
        for i in "${!ACTION_IDS[@]}"; do checked[$i]=$((1-all)); done ;;
      q) printf '\n' >&3; exec 3>&-; return 130 ;;
      ''|$'\r'|$'\n')
        printf '\n' >&3; exec 3>&-
        for i in "${!ACTION_IDS[@]}"; do
          if (( checked[i] )); then printf '%s\n' "${ACTION_IDS[i]}"; fi
        done
        return 0 ;;
    esac
  done
}

usage() {
  cat <<'HELP'
Usage: sd-template.sh [--list] [--select ID[,ID...]] [--dry-run | --apply]
Run without --select to open the keyboard checkbox menu.
Space toggles boxes; Enter confirms selections; Esc cancels.
Default: preview only. --apply explicitly runs selected action functions.
Copy and customize TITLE, ACTION_IDS, ACTION_LABELS, DEFAULT_IDS and run_action.
HELP
}

has_action() {
  local needle="$1" action
  for action in "${ACTION_IDS[@]}"; do [[ "$action" != "$needle" ]] || return 0; done
  return 1
}

main() {
  local arg picked='' apply=0 dry=0 list=0 explicit=0 id action i status=0
  local -a wanted=() ordered=()
  (( ${#ACTION_IDS[@]} > 0 && ${#ACTION_IDS[@]} == ${#ACTION_LABELS[@]} )) || die 'Action IDs and labels must match.'
  local -A seen=()
  for id in "${ACTION_IDS[@]}"; do
    [[ "$id" =~ ^[a-z][a-z0-9_-]*$ && ! -v seen[$id] ]] || die "Invalid or duplicate action ID: $id"
    seen[$id]=1
  done
  for id in "${DEFAULT_IDS[@]}"; do has_action "$id" || die "Unknown default ID: $id"; done
  while (($#)); do
    arg="$1"; shift
    case "$arg" in
      --help|-h) usage; return 0 ;;
      --list) list=1 ;;
      --apply) apply=1 ;;
      --dry-run) dry=1 ;;
      --select)
        (($#)) || die '--select requires comma-separated action IDs.'
        [[ -n "$1" && "$1" != ,* && "$1" != *, && "$1" != *,,* ]] || die '--select requires nonempty IDs.'
        local -a batch=()
        IFS=, read -r -a batch <<<"$1"
        wanted+=("${batch[@]}"); explicit=1; shift ;;
      *) die "Unknown argument: $arg" ;;
    esac
  done
  (( apply == 0 || dry == 0 )) || die 'Choose --apply or --dry-run, not both.'
  if (( list )); then
    for i in "${!ACTION_IDS[@]}"; do printf '%s: %s\n' "${ACTION_IDS[i]}" "${ACTION_LABELS[i]}"; done
    return 0
  fi
  if (( ! explicit )); then
    if picked=$(choose_multi); then
      if [[ -n "$picked" ]]; then mapfile -t wanted <<<"$picked"; fi
    else
      status=$?
      if (( status == 130 )); then printf 'Cancelled; no actions run.\n' >&2; return 0; fi
      return "$status"
    fi
  fi

  # Validate every ID before invoking anything; deduplicate in catalogue order.
  for id in "${wanted[@]}"; do has_action "$id" || die "Unknown action: $id"; done
  for action in "${ACTION_IDS[@]}"; do
    for id in "${wanted[@]}"; do
      if [[ "$id" == "$action" ]]; then ordered+=("$action"); break; fi
    done
  done
  if (( ${#ordered[@]} == 0 )); then printf 'No actions selected.\n'; return 0; fi
  for action in "${ordered[@]}"; do
    if (( apply )); then
      printf '\nRunning: %s\n' "$action"
      if run_action "$action"; then :; else status=1; fi
    else
      printf 'PLAN: %s\n' "$action"
    fi
  done
  if (( ! apply )); then printf 'Dry run only. Add --apply to execute.\n'; fi
  return "$status"
}

# Source the template to reuse its functions without executing the example.
if [[ "${BASH_SOURCE[0]:-}" == "$0" || -z "${BASH_SOURCE[0]:-}" ]]; then
  main "$@"
fi
