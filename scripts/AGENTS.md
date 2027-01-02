# SimplyHost scripts — development conventions

- For new standalone SimplyDeck shell utilities, copy `sd-template.sh`. Edit the customization section rather than rewriting the terminal interface.
- Retain the original SimplyHost ASCII logo, compact fallback, and keyboard checkbox behavior: arrows navigate, Space toggles `[ ]` / `[x]`, Enter confirms, A selects/clears all, Esc cancels. Single mutually exclusive choices should use single-selection menus, not independent checkboxes.
- Keep the UI terminal-native, SSH-compatible, keyboard-accessible, lightweight, and usable without Google services. Interactive output must not pollute machine-readable output.
- Separate planning from side effects. Keep dry-run as the safe default and require explicit `--apply` for modifications; validate all selected action IDs before execution.
- For installed SimplyDeck commands, use its shared Python menu/action registry instead of duplicating it; expose both `sd` and `simplydeck` commands. Hosted launchers use the `sd-*.sh` naming scheme.
- Update the SimplyDeck category groups in `index.html`, the terminal menu in `menu.sh`, and the README when publishing a new hosted script.
- Test shell syntax, keyboard selection, cancellation, and unattended dry-run/apply behavior before committing. Preserve existing unrelated SimplyHost tools and backward-compatible redirects.
