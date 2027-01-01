# SimplyHost Neovim configuration

Saved from the local LazyVim configuration. Includes the navy, blue, cyan, and
teal theme, SimplyHost dashboard, completion bindings (Enter for newline,
Shift+Enter to accept when supported by the terminal), editor options, and
plugin version lockfile. The saved setup includes all 25 selected LazyVim extras
(18 language entries), including Ansible, CMake, Docker, Git, Go, Java, JSON,
Markdown, PHP, Python, Rust, SQL, Tailwind, TeX, TOML, TypeScript/VTSLS, and YAML.
It also includes Yanky, Dial, incremental rename, Neotest, dotfile support,
mini.hipatterns, and VS Code integration. LazyVim supplies its default plugins.

`scripts/nvim.sh` automatically detects Linux (including WSL) or macOS and installs this directory in
`${XDG_CONFIG_HOME:-~/.config}/nvim`. The installer checks for an existing Neovim
executable before installing Neovim and requires version 0.11.2+ with LuaJIT.
Linux and Mac downloads support x86_64 and ARM64; macOS uses Homebrew when
available. Archive installs use `~/.local/bin/nvim`. On apt-based systems
(including minimal DietPi/Debian 13 ARM64), the installer detects missing Git,
curl, certificate bundle, compiler/build tools, ripgrep, fd, tar/gzip, unzip,
xz and Python 3, and installs them through apt. It uses sudo only for package
installation when invoked as a non-root user. Run it as the intended user,
not via sudo; if sudo is unavailable, an administrator must install missing
system packages. Debian's `fdfind` is exposed as a user-local `fd` link.
Git 2.19+ is verified before config changes. Tree-sitter CLI 0.26.1+ is required;
when missing or outdated, a checksum-verified official 0.26.1 binary is
installed in the user's local bin directory (Debian 13's packaged CLI is older).
Other Linux distributions without apt should install missing system
dependencies with their own package manager. macOS can use Homebrew.
Language-specific SDKs and Mason-installed tools have additional requirements;
run `:LazyHealth` after first launch.

The installer saves executable directories in Bash or Zsh startup files,
without duplicate exports on repeat runs. It does not create system-wide links
to user-owned executables. If the current shell cannot find nvim after a piped
install, run `export PATH="$HOME/.local/bin:$PATH"` or open a new shell.
An older system Neovim is left untouched when a compatible user-local archive
can be installed; an existing conflicting local file is not overwritten.
Use `bash scripts/nvim.sh --no-launch` (or
`curl -fsSL https://scripts.simplyhost.org/nvim.sh | bash -s -- --no-launch`)
to install without opening Neovim. Without a controlling terminal the
installer also skips launch automatically.

If LazyVim is already configured, only `colorscheme.lua`, `completion.lua`,
`dashboard.lua`, `simplyhost-options.lua`, `markdown-view.lua`, and
`simplyhost-extras.lua` in `lua/plugins` are applied.
Changed files are moved to numbered `.bak` files; identical files are skipped.
Other configuration files, the existing plugin lockfile, data, state, and cache
are preserved. SimplyHost editor preferences are applied through a plugin spec
without replacing the existing `lua/config/options.lua`.
The saved extras are imported through `simplyhost-extras.lua` on updates, so
existing installations gain the same plugins and languages without replacing
their `lazyvim.json` or removing their other selected extras. These imports are
managed by the SimplyHost plugin file rather than toggled through `:LazyExtras`.

Markdown support is enabled automatically. Headings hide their `#` markers away
from the cursor line, and bullets and links render in the editor. Markdown
diagnostics are hidden to keep prose free of lint messages, signs, and underlines;
diagnostics in other file types are unaffected. Restart Neovim after updating
to load these settings.

For a fresh install the entire saved config is copied. An existing non-LazyVim
config is backed up as a directory first. Downloads are staged and validated
before configuration backups or changes. LazyVim installs plugins on first launch.

On native Windows use `scripts/nvim.ps1` from PowerShell, or select Windows on
the scripts website. It installs missing Neovim/Git through winget, persists their
executable directories in the user PATH, and installs this config in
`%LOCALAPPDATA%\nvim` (honoring `XDG_CONFIG_HOME` and `NVIM_APPNAME`). It uses
the same selective LazyVim updates and numbered backups described above. It
optionally saves `sh-nvim` in the PowerShell profile for repeat use. Neovim 0.11.2+ and Git 2.19+ are checked before changing config. Tree-sitter
needs tree-sitter-cli and a C compiler; search features can use ripgrep and fd.
These plugin dependencies are separate installations; run `:LazyHealth` to
inspect them. The Bash installer still requires macOS, Linux,
or WSL and does not execute PowerShell commands.

When run from this checkout, the installer uses this local directory. When piped
from a URL, it downloads this directory from the repository's `main` branch.
Commit and push this directory together with the installer before remote use.

Edit files here to change future installations. These files are a snapshot;
changes to a machine's `~/.config/nvim` are not automatically synchronized.
Swap files, logs, and inactive theme backups are not included.
