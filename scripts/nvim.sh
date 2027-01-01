#!/bin/bash
set -euo pipefail

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

launch=1
case "${1:-}" in
  '') ;;
  --no-launch) launch=0 ;;
  --help|-h) printf 'Usage: nvim.sh [--no-launch]\nInstall Neovim and SimplyHost LazyVim for the current user.\n'; exit 0 ;;
  *) fail "Unknown argument: $1" ;;
esac
[[ $# -le 1 ]] || fail 'Too many arguments.'
if [[ $EUID -eq 0 && -n ${SUDO_USER:-} && $SUDO_USER != root ]]; then
  fail 'Run this installer without sudo; it requests sudo only for system packages.'
fi
export PATH="$HOME/.local/bin:$PATH"

logo() {
  printf '\033[2J\033[H'
  echo "   _____ _                 _       "
  echo "  / ____(_)               | |      "
  echo " | (___  _ _ __ ___  _ __ | |_   _ "
  echo "  \\___ \\| | '_ \` _ \\| '_ \\| | | | |"
  echo "  ____) | | | | | | | |_) | | |_| |"
  echo " |_____/|_|_| |_| |_| .__/|_|\\__, |"
  echo "    _    _          | |       __/ |"
  echo "   | |  | |         | |      |___/ "
  echo "   | |__| | ___  ___| |_           "
  echo "   |  __  |/ _ \\/ __| __|          "
  echo "   | |  | | (_) \\__ \\ |_           "
  echo "   |_|  |_|\\___/|___/\\__|          "
  echo "                                   "
  echo "                                   "
}

logo

detect_os() {
  case "$(uname -s)" in
    Linux) printf 'linux\n' ;;
    Darwin) printf 'macos\n' ;;
    MINGW*|MSYS*|CYGWIN*)
      printf 'Native Windows is not supported by this Bash installer. Run it inside WSL instead.\n' >&2
      return 1
      ;;
    *)
      printf 'Unsupported operating system: %s\n' "$(uname -s)" >&2
      return 1
      ;;
  esac
}

backup_path() {
  local original="$1" backup="${1}.bak" suffix=1
  while [[ -e "$backup" || -L "$backup" ]]; do
    backup="${original}.bak.${suffix}"
    suffix=$((suffix + 1))
  done
  mv -- "$original" "$backup"
  printf 'Backed up %s to %s\n' "$original" "$backup"
}

# Compare numeric version components without GNU sort -V (unavailable on macOS).
version_at_least() {
  local value="$1" major minor patch
  [[ $value =~ ([0-9]+)\.([0-9]+)\.([0-9]+) ]] || return 1
  major=${BASH_REMATCH[1]}; minor=${BASH_REMATCH[2]}; patch=${BASH_REMATCH[3]}
  (( 10#$major > $2 || (10#$major == $2 && (10#$minor > $3 || (10#$minor == $3 && 10#$patch >= $4))) ))
}

as_root() {
  if [[ $EUID -eq 0 ]]; then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    if ( : </dev/tty ) 2>/dev/null; then
      sudo "$@" </dev/tty
    else
      sudo -n "$@"
    fi
  else
    fail 'Missing system dependencies and sudo. Ask an administrator to install the packages listed above, then rerun as your own user.'
  fi
}

ensure_dependencies() {
  local platform="$1" i
  local commands=(git curl tar gzip cc make rg unzip xz python3)
  local apt_packages=(git curl tar gzip build-essential build-essential ripgrep unzip xz-utils python3)
  local brew_packages=(git curl gnu-tar gzip '' '' ripgrep unzip xz python)
  local missing=() packages=()
  for ((i=0; i<${#commands[@]}; i++)); do
    if ! command -v "${commands[i]}" >/dev/null 2>&1; then
      missing+=("${commands[i]}")
      if [[ $platform == linux ]]; then packages+=("${apt_packages[i]}")
      elif [[ -n ${brew_packages[i]} ]]; then packages+=("${brew_packages[i]}"); fi
    fi
  done
  if ! command -v fd >/dev/null 2>&1 && ! command -v fdfind >/dev/null 2>&1; then
    missing+=(fd)
    if [[ $platform == linux ]]; then packages+=(fd-find); else packages+=(fd); fi
  fi
  if [[ $platform == linux ]] && command -v apt-get >/dev/null 2>&1 && [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then
    missing+=(ca-certificates); packages+=(ca-certificates)
  fi
  if ((${#missing[@]})); then
    printf 'Missing dependencies: %s\n' "${missing[*]}"
    if [[ $platform == linux ]] && command -v apt-get >/dev/null 2>&1; then
      printf 'Installing Debian/Ubuntu packages: %s\n' "${packages[*]}"
      as_root apt-get update || fail 'apt-get update failed. Check network and administrator permissions.'
      as_root apt-get install -y --no-install-recommends "${packages[@]}" || fail 'Dependency installation failed; existing Neovim config was not changed.'
    elif [[ $platform == macos ]] && command -v brew >/dev/null 2>&1; then
      command -v cc >/dev/null 2>&1 && command -v make >/dev/null 2>&1 || fail 'Install Xcode Command Line Tools (xcode-select --install) first.'
      ((${#packages[@]})) && brew install "${packages[@]}"
    else
      fail "Install the missing dependencies with your system package manager: ${missing[*]}"
    fi
  fi
  hash -r
  for i in "${commands[@]}"; do command -v "$i" >/dev/null 2>&1 || fail "Dependency still unavailable: $i"; done
  version_at_least "$(git --version)" 2 19 0 || fail 'LazyVim requires Git 2.19 or newer. Upgrade Git and retry.'
  if ! command -v fd >/dev/null 2>&1; then
    command -v fdfind >/dev/null 2>&1 || fail 'fd/fdfind is still unavailable.'
    mkdir -p "$HOME/.local/bin"
    [[ ! -e $HOME/.local/bin/fd && ! -L $HOME/.local/bin/fd ]] || fail 'Existing ~/.local/bin/fd is not executable; inspect it before retrying.'
    ln -s "$(command -v fdfind)" "$HOME/.local/bin/fd"
  fi
}

# Debian 13 ships tree-sitter 0.22; current parser builds need >= 0.26.1.
# Use a versioned official binary, verified against its release SHA-256.
ensure_tree_sitter() (
  set -euo pipefail
  if command -v tree-sitter >/dev/null 2>&1 && version_at_least "$(tree-sitter --version)" 0 26 1; then return 0; fi
  local platform="$1" arch digest asset staging target actual
  case "$platform:$(uname -m)" in
    linux:aarch64|linux:arm64) arch=arm64; digest=98a710e8ab9d502c50b02acd32d553c5fb5d00285cd458e5907af8a580c5a4ea ;;
    linux:x86_64|linux:amd64) arch=x64; digest=d74182fffbf441f247371ad6af77d99b10ac9f788d7e068e4b44992d9d6d7c26 ;;
    macos:arm64|macos:aarch64) arch=arm64; digest=823254eac2a9d006ed03a74181265249cdaf597b17bd808adc63610c447bb0bf ;;
    macos:x86_64|macos:amd64) arch=x64; digest=2162760bd371b4157b26b363550d5dacbfefc359fa85e6e9ac4b31e9e717add8 ;;
    *) fail 'Install tree-sitter CLI >= 0.26.1 for your architecture, then retry.' ;;
  esac
  asset="tree-sitter-$platform-$arch.gz"
  staging=$(mktemp -d)
  trap 'rm -rf -- "$staging"' EXIT
  curl -fsSL "https://github.com/tree-sitter/tree-sitter/releases/download/v0.26.1/$asset" -o "$staging/$asset"
  actual=$(python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$staging/$asset")
  [[ $actual == "$digest" ]] || fail 'Tree-sitter checksum mismatch; refusing to install.'
  gzip -dc "$staging/$asset" > "$staging/tree-sitter"
  chmod +x "$staging/tree-sitter"
  version_at_least "$("$staging/tree-sitter" --version)" 0 26 1 || fail 'Downloaded tree-sitter failed version validation.'
  target="$HOME/.local/bin/tree-sitter"
  mkdir -p "$(dirname "$target")"
  if [[ -e $target || -L $target ]]; then backup_path "$target"; fi
  mv "$staging/tree-sitter" "$target"
  printf 'Installed tree-sitter CLI in ~/.local/bin.\n'
)

# Stage the saved SimplyHost config before moving any existing user files.
# A subshell keeps cleanup local to this function, including on failure.
install_lazyvim() (
  set -euo pipefail
  staging=$(mktemp -d)
  trap 'rm -rf -- "$staging"' EXIT
  script_path="${BASH_SOURCE[0]:-}"
  config_source=''
  if [[ -n "$script_path" && -f "$script_path" ]]; then
    config_source="$(dirname "$script_path")/../config/nvim"
  fi
  if [[ -n "$config_source" && -f "$config_source/init.lua" ]]; then
    cp -R "$config_source" "$staging/nvim"
  else
    curl -fsSL https://github.com/pchrisoc/simplyhost/archive/refs/heads/main.tar.gz \
      -o "$staging/source.tar.gz"
    tar -xzf "$staging/source.tar.gz" -C "$staging" simplyhost-main/config/nvim
    cp -R "$staging/simplyhost-main/config/nvim" "$staging/nvim"
  fi
  [[ -f "$staging/nvim/init.lua" && -f "$staging/nvim/lua/config/lazy.lua" ]]
  for plugin in colorscheme completion dashboard simplyhost-options markdown-view simplyhost-extras; do
    if [[ ! -f "$staging/nvim/lua/plugins/$plugin.lua" ]]; then
      printf 'Downloaded config is missing %s.lua; existing config was not changed.\n' "$plugin" >&2
      exit 1
    fi
  done

  config_directory="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
  if [[ -f "$config_directory/lua/config/lazy.lua" ]] &&
    grep -q 'LazyVim/LazyVim' "$config_directory/lua/config/lazy.lua"; then
    printf 'Found LazyVim; updating SimplyHost settings and preserving other config files.\n'
    mkdir -p "$config_directory/lua/plugins"
    for plugin in colorscheme completion dashboard simplyhost-options markdown-view simplyhost-extras; do
      destination="$config_directory/lua/plugins/$plugin.lua"
      if [[ -f "$destination" ]] && cmp -s "$staging/nvim/lua/plugins/$plugin.lua" "$destination"; then
        printf 'Already up to date: %s\n' "$plugin"
        continue
      fi
      if [[ -e "$destination" || -L "$destination" ]]; then
        backup_path "$destination"
      fi
      cp "$staging/nvim/lua/plugins/$plugin.lua" "$destination"
      printf 'Applied: %s\n' "$plugin"
    done
  else
    if [[ -e "$config_directory" || -L "$config_directory" ]]; then
      backup_path "$config_directory"
    fi
    mkdir -p "$(dirname "$config_directory")"
    cp -R "$staging/nvim" "$config_directory"
  fi
  printf 'Installed SimplyHost Neovim configuration.\n'
)

# Download into a temporary directory before replacing a managed installation.
install_neovim_archive() (
  set -euo pipefail
  local asset="$1" staging target
  staging=$(mktemp -d)
  trap 'rm -rf -- "$staging"' EXIT
  curl -fsSL "https://github.com/neovim/neovim/releases/latest/download/${asset}.tar.gz" \
    -o "$staging/neovim.tar.gz"
  tar -xzf "$staging/neovim.tar.gz" -C "$staging"
  validate_neovim "$staging/$asset/bin/nvim"
  target="$HOME/.local/share/simplyhost/$asset"
  mkdir -p "$(dirname "$target")" "$HOME/.local/bin"
  if [[ -e "$target" || -L "$target" ]]; then backup_path "$target"; fi
  mv "$staging/$asset" "$target"
  ln -s "$target/bin/nvim" "$HOME/.local/bin/nvim"
)

persist_neovim_path() {
  local bin_directory="$1" login_shell="${2:-${SHELL:-/bin/bash}}"
  local path_line startup_file zsh_directory="${ZDOTDIR:-$HOME}"
  local startup_files=()
  case "$bin_directory" in
    /usr/bin|/bin) return 0 ;;
  esac
  # Quote paths containing spaces or shell metacharacters before saving them.
  printf -v path_line 'export PATH=%q:"$PATH"' "$bin_directory"
  case "${login_shell##*/}" in
    bash)
      startup_files=("$HOME/.bashrc" "$HOME/.profile")
      if [[ -f "$HOME/.bash_profile" ]]; then
        startup_files+=("$HOME/.bash_profile")
      elif [[ -f "$HOME/.bash_login" ]]; then
        startup_files+=("$HOME/.bash_login")
      fi
      ;;
    zsh) startup_files=("$zsh_directory/.zshrc" "$zsh_directory/.zprofile") ;;
    *)
      printf 'Add this to your shell startup configuration:\n%s\n' "$path_line"
      return 0
      ;;
  esac
  for startup_file in "${startup_files[@]}"; do
    mkdir -p "$(dirname "$startup_file")"
    if [[ ! -f "$startup_file" ]] || ! grep -Fqx -- "$path_line" "$startup_file"; then
      printf '\n# SimplyHost: Neovim command\n%s\n' "$path_line" >> "$startup_file"
      printf 'Saved Neovim PATH in %s\n' "$startup_file"
    fi
  done
}

neovim_compatible() {
  local output
  output=$("$1" --version) || return 1
  version_at_least "${output%%$'\n'*}" 0 11 2 && [[ $output == *LuaJIT* ]]
}

validate_neovim() {
  neovim_compatible "$1" || fail "LazyVim requires Neovim >= 0.11.2 with LuaJIT; incompatible executable: $1"
}

ensure_neovim() {
  local platform="$1" architecture candidate
  local existing=''
  if command -v nvim >/dev/null 2>&1; then
    existing=$(command -v nvim)
    if neovim_compatible "$existing"; then
      printf 'Neovim already installed: %s\n' "$existing"
      if [[ "$existing" == */* ]]; then persist_neovim_path "$(dirname "$existing")"; fi
      return 0
    fi
    printf 'Existing Neovim is incompatible: %s; looking for a user-local alternative.\n' "$existing"
  fi
  for candidate in "$HOME/.local/bin/nvim" /opt/nvim-linux-x86_64/bin/nvim /opt/nvim-linux-arm64/bin/nvim; do
    if [[ -x "$candidate" ]] && neovim_compatible "$candidate"; then
      export PATH="$(dirname "$candidate"):$PATH"
      printf 'Found existing Neovim: %s\n' "$candidate"
      persist_neovim_path "$(dirname "$candidate")"
      return 0
    fi
  done
  if [[ "$platform" == macos && -z $existing ]] && command -v brew >/dev/null 2>&1; then
    brew install neovim
  else
    case "$(uname -m)" in
      x86_64|amd64) architecture=x86_64 ;;
      arm64|aarch64) architecture=arm64 ;;
      *) printf 'Unsupported CPU architecture: %s\n' "$(uname -m)" >&2; return 1 ;;
    esac
    if [[ -e "$HOME/.local/bin/nvim" || -L "$HOME/.local/bin/nvim" ]]; then
      printf 'Cannot use existing ~/.local/bin/nvim; check this file before installing.\n' >&2
      return 1
    fi
    install_neovim_archive "nvim-${platform}-${architecture}"
    export PATH="$HOME/.local/bin:$PATH"
    printf 'Neovim installed in ~/.local/bin.\n'
  fi
  validate_neovim "$(command -v nvim)"
  persist_neovim_path "$(dirname "$(command -v nvim)")"
}

platform=$(detect_os)
printf 'Detected OS: %s · CPU: %s\n' "$platform" "$(uname -m)"
ensure_dependencies "$platform"
ensure_tree_sitter "$platform"
hash -r
ensure_neovim "$platform"
persist_neovim_path "$HOME/.local/bin"
install_lazyvim
printf 'Setup complete. For this shell, if needed: export PATH="$HOME/.local/bin:$PATH"\n'
if [[ $launch -eq 1 ]] && ( : </dev/tty ) 2>/dev/null; then
  nvim </dev/tty
else
  printf 'Run nvim to initialize plugins, then :LazyHealth to check the installation.\n'
fi
