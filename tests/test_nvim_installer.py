"""Offline installer regressions using a restricted PATH and disposable HOME.

Run: python3 -m unittest discover -s tests -p test_nvim_installer.py -v
No packages are installed on the host; sudo, apt and downloads are mocked.
"""
import gzip
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/nvim.sh"
PLUGINS = ("colorscheme", "completion", "dashboard", "simplyhost-options",
           "markdown-view", "simplyhost-extras")


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.home = self.root / "home with spaces"
        self.bin = self.root / "bin"
        self.home.mkdir()
        self.bin.mkdir()
        self.script = self.root / "checkout/scripts/nvim.sh"
        self.script.parent.mkdir(parents=True)
        shutil.copyfile(SCRIPT, self.script)
        config = self.root / "checkout/config/nvim"
        (config / "lua/config").mkdir(parents=True)
        (config / "lua/plugins").mkdir()
        (config / "init.lua").write_text("-- fixture\n")
        (config / "lua/config/lazy.lua").write_text("-- LazyVim/LazyVim\n")
        for plugin in PLUGINS:
            (config / f"lua/plugins/{plugin}.lua").write_text("return {}\n")
        self.config = self.home / ".config/nvim"
        for name in ("dirname", "cp", "cmp", "grep", "mktemp", "rm", "mkdir",
                     "mv", "ln", "chmod", "tar", "gzip", "xz", "unzip", "python3",
                     "cc", "make"):
            self.bin.joinpath(name).symlink_to(shutil.which(name))
        for name in ("rg", "fd"):
            self.stub(name, "exit 0")
        self.stub("uname", 'case "$1" in -s) echo Linux;; -m) echo aarch64;; esac')
        self.stub("git", "echo 'git version 2.47.3'")
        self.stub("tree-sitter", "echo 'tree-sitter 0.26.1'")
        self.stub("nvim", 'if [[ "$1" == --version ]]; then printf "NVIM v0.11.5\\nLuaJIT 2.1\\n"; else echo unexpected-launch >> "$TEST_LOG"; exit 1; fi')
        self.stub("sudo", 'echo "sudo $*" >> "$TEST_LOG"; [[ "$1" != -n ]] || shift; exec "$@"')
        self.stub("apt-get", '''
echo "apt-get $*" >> "$TEST_LOG"
[[ "${APT_FAIL:-0}" != 1 ]] || exit 1
if [[ "$1" == install ]]; then
  printf '#!/bin/bash\\necho "git version 2.47.3"\\n' > "$TEST_BIN/git"
  chmod +x "$TEST_BIN/git"
  printf '#!/bin/bash\\nexit 0\\n' > "$TEST_BIN/fdfind"
  chmod +x "$TEST_BIN/fdfind"
fi
''')
        self.asset = self.root / "neovim.tar.gz"
        fake = self.root / "nvim-linux-arm64/bin"
        fake.mkdir(parents=True)
        shutil.copy(self.bin / "nvim", fake / "nvim")
        with tarfile.open(self.asset, "w:gz") as tar:
            tar.add(fake.parent, arcname=fake.parent.name)
        self.source = self.root / "source.tar.gz"
        with tarfile.open(self.source, "w:gz") as tar:
            tar.add(config, arcname="simplyhost-main/config/nvim")
        self.stub("curl", '''
echo "curl $*" >> "$TEST_LOG"
case "$2" in
  */nvim-linux-arm64.tar.gz) cp "$TEST_ASSET" "$4";;
  */main.tar.gz) cp "$TEST_SOURCE" "$4";;
  */tree-sitter-linux-arm64.gz) printf corrupt > "$4";;
  *) exit 1;;
esac
''')
        self.env = dict(os.environ, HOME=str(self.home), SHELL="/bin/bash",
                        PATH=str(self.bin), TEST_LOG=str(self.root / "log"),
                        TEST_BIN=str(self.bin), TEST_ASSET=str(self.asset),
                        TEST_SOURCE=str(self.source))
        for name in ("SUDO_USER", "XDG_CONFIG_HOME", "ZDOTDIR"):
            self.env.pop(name, None)

    def stub(self, name, body):
        path = self.bin / name
        if path.is_symlink():
            path.unlink()
        path.write_text("#!/bin/bash\n" + body + "\n")
        path.chmod(0o755)

    def run_installer(self, *args, piped=False, **env):
        command = ["/bin/bash", "-s", "--", *args] if piped else ["/bin/bash", str(self.script), *args]
        return subprocess.run(command, input=self.script.read_text() if piped else "",
                              cwd=self.root, env=dict(self.env, **env), text=True,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              start_new_session=True, timeout=20)

    def log(self):
        path = self.root / "log"
        return path.read_text() if path.exists() else ""

    def test_minimal_arm64_piped_install_and_repair(self):
        for cmd in ("git", "fd", "nvim"):
            (self.bin / cmd).unlink()
        first = self.run_installer("--no-launch", piped=True)
        self.assertEqual(first.returncode, 0, first.stdout)
        self.assertIn("apt-get update", self.log())
        self.assertIn("install -y --no-install-recommends git fd-find", self.log())
        self.assertIn("nvim-linux-arm64.tar.gz", self.log())
        self.assertTrue((self.home / ".local/bin/nvim").is_symlink())
        self.assertTrue((self.home / ".local/bin/fd").is_symlink())
        self.assertTrue((self.config / "init.lua").exists())
        self.assertNotIn("sudo ln", self.log())
        user_config = self.config / "lua/plugins/user.lua"
        user_config.write_text("-- custom\n")
        changed = self.config / "lua/plugins/colorscheme.lua"
        changed.write_text("-- original\n")
        old_log = self.log()
        second = self.run_installer("--no-launch")
        self.assertEqual(second.returncode, 0, second.stdout)
        self.assertEqual(old_log, self.log())
        self.assertEqual(user_config.read_text(), "-- custom\n")
        self.assertEqual(changed.with_suffix(".lua.bak").read_text(), "-- original\n")
        self.assertEqual((self.home / ".bashrc").read_text().count("# SimplyHost: Neovim command"), 1)

    def test_package_error_does_not_modify_config(self):
        (self.bin / "git").unlink()
        self.config.mkdir(parents=True)
        sentinel = self.config / "init.lua"
        sentinel.write_text("keep")
        result = self.run_installer("--no-launch", APT_FAIL="1")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual(sentinel.read_text(), "keep")
        self.assertFalse((self.home / ".bashrc").exists())

    def test_wrong_tree_sitter_checksum_does_not_modify_config(self):
        self.stub("tree-sitter", "echo 'tree-sitter 0.22.6'")
        result = self.run_installer("--no-launch")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("checksum mismatch", result.stdout)
        self.assertFalse(self.config.exists())

    def test_verified_tree_sitter_install(self):
        # Replace the pinned hash only in the disposable script so the successful
        # download path can run against a tiny deterministic offline fixture.
        payload = gzip.compress(b"#!/bin/bash\necho 'tree-sitter 0.26.1'\n", mtime=0)
        fixture = self.root / "tree-sitter.gz"
        fixture.write_bytes(payload)
        original = self.script.read_text()
        self.script.write_text(original.replace(
            "98a710e8ab9d502c50b02acd32d553c5fb5d00285cd458e5907af8a580c5a4ea",
            hashlib.sha256(payload).hexdigest()))
        self.stub("tree-sitter", "echo 'tree-sitter 0.22.6'")
        self.stub("curl", '[[ "$2" == */tree-sitter-linux-arm64.gz ]] && cp "$TEST_TREE" "$4"')
        result = self.run_installer("--no-launch", TEST_TREE=str(fixture))
        self.assertEqual(result.returncode, 0, result.stdout)
        installed = self.home / ".local/bin/tree-sitter"
        self.assertTrue(os.access(installed, os.X_OK))
        self.assertIn("0.26.1", subprocess.check_output([installed, "--version"], text=True))

    def test_old_git_does_not_change_config(self):
        self.stub("git", "echo 'git version 2.18.0'")
        result = self.run_installer("--no-launch")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("Git 2.19 or newer", result.stdout)
        self.assertFalse(self.config.exists())

    def test_old_system_neovim_left_intact(self):
        self.stub("nvim", "echo 'NVIM v0.10.4'")
        result = self.run_installer("--no-launch")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("nvim-linux-arm64.tar.gz", self.log())
        self.assertIn("0.10.4", (self.bin / "nvim").read_text())

    def test_no_terminal_skips_launch(self):
        result = self.run_installer()
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("Run nvim to initialize plugins", result.stdout)
        self.assertNotIn("unexpected-launch", self.log())

    def test_missing_sudo_stops_before_config(self):
        if os.geteuid() == 0:
            self.skipTest("requires non-root test runner")
        (self.bin / "git").unlink()
        (self.bin / "sudo").unlink()
        result = self.run_installer("--no-launch")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("Missing system dependencies and sudo", result.stdout)
        self.assertFalse(self.config.exists())


if __name__ == "__main__":
    unittest.main()
