#!/usr/bin/env python3
"""Fail while the sudo-save mapping injects the buffer name into a shell.

keymaps.vim maps the command-line sequence w!! to a :%! filter that appends
the current file name with no shell quoting. Vim expands "%" in a shell
command and escapes only "!". A file name containing shell syntax therefore
runs as part of that filter.

These tests open such a file, type the mapped sequence, and require that the
shell does not act on the name: no extra file is created, and the opened file
is not replaced by a different path. They pass once the name is passed as one
quoted shell argument, or the mapping no longer sends the name to a shell.

Run:
    python3 tests/test_sudo_save_injection.py
"""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[1]
KEYMAPS = Path(os.environ.get("KEYMAPS_PATH", REPO_ROOT / "keymaps.vim"))
ORIGINAL = b"hello buffer\n"
VIM_TIMEOUT_SECONDS = 20


class SudoSaveInjectionTest(unittest.TestCase):
    def exercise(self, basename, extra_env=None):
        """Open basename read-only and type the documented sudo-save sequence.

        Returns (extra_files, original_content). extra_files maps each new
        path's name to its contents. original_content is None if the opened
        file disappeared.
        """
        self.assertTrue(KEYMAPS.is_file(), f"missing keymap file: {KEYMAPS}")
        case = Path(tempfile.mkdtemp(prefix="sudo-save-"))
        script = Path(tempfile.mkdtemp(prefix="sudo-save-script-")) / "invoke.vim"
        script.write_text('call feedkeys(":w!!\\<CR>", "xt")\nqa!\n', encoding="utf-8")
        target = case / basename
        target.write_bytes(ORIGINAL)
        os.chmod(target, 0o444)
        env = os.environ.copy()
        if extra_env:
            env.update(extra_env)
        command = [
            "vim",
            "-n",
            "-u",
            "NONE",
            "-N",
            "-i",
            "NONE",
            "--not-a-term",
            "--cmd",
            "set nomore noswapfile nobackup nowritebackup noundofile nomodeline shortmess+=A",
            "--cmd",
            f"source {KEYMAPS}",
            str(target),
            "-S",
            str(script),
        ]
        try:
            try:
                completed = subprocess.run(
                    command,
                    cwd=case,
                    env=env,
                    stdin=subprocess.DEVNULL,
                    capture_output=True,
                    timeout=VIM_TIMEOUT_SECONDS,
                )
            except subprocess.TimeoutExpired as exc:
                self.fail(
                    "vim did not finish after typing w!!. The sudo-save filter "
                    f"is still running for {basename!r}. stdout={exc.stdout!r} "
                    f"stderr={exc.stderr!r}"
                )
            extras = {}
            original_content = None
            for entry in case.iterdir():
                if entry.name == basename:
                    try:
                        original_content = entry.read_bytes()
                    except OSError as exc:
                        original_content = f"<unreadable: {exc}>".encode()
                    continue
                try:
                    extras[entry.name] = entry.read_bytes()
                except OSError as exc:
                    extras[entry.name] = f"<unreadable: {exc}>".encode()
            if completed.returncode != 0 and extras:
                extras["<vim-status>"] = (
                    f"exit {completed.returncode}\n"
                    f"{completed.stdout.decode(errors='replace')[-500:]}\n"
                    f"{completed.stderr.decode(errors='replace')[-500:]}"
                ).encode()
            return extras, original_content
        finally:
            shutil.rmtree(script.parent, ignore_errors=True)
            subprocess.run(
                ["sudo", "-n", "rm", "-rf", str(case)],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
            shutil.rmtree(case, ignore_errors=True)

    def assert_name_is_data(self, basename, extra_env=None):
        extras, original_content = self.exercise(basename, extra_env=extra_env)
        rendered = {name: blob.decode(errors="replace") for name, blob in extras.items()}
        self.assertFalse(
            extras,
            f"filename {basename!r} was interpreted as a shell command; "
            f"new files: {rendered}",
        )
        self.assertEqual(
            original_content,
            ORIGINAL,
            f"opened file {basename!r} was replaced or removed: {original_content!r}",
        )

    def test_semicolon_does_not_run_a_second_command(self):
        self.assert_name_is_data("note.txt;echo injected>MARKER_SEMI;")

    def test_command_substitution_does_not_run(self):
        self.assert_name_is_data("note.$(echo injected>MARKER_DOLLAR).txt")

    def test_backtick_substitution_does_not_run(self):
        self.assert_name_is_data("note.`echo injected>MARKER_BT`.txt")

    def test_pipe_does_not_run_a_second_command(self):
        self.assert_name_is_data("note.txt|echo injected>MARKER_PIPE")

    def test_ampersand_does_not_run_a_second_command(self):
        self.assert_name_is_data("note.txt&echo injected>MARKER_AMP&")

    def test_space_does_not_select_other_paths(self):
        self.assert_name_is_data("my note.txt")

    def test_newline_does_not_start_a_second_command(self):
        self.assert_name_is_data("note.txt\necho injected>MARKER_NL")

    def test_quote_does_not_select_another_path(self):
        self.assert_name_is_data("note.txt';echo injected>MARKER_QUOTE;'")

    def test_dollar_parameter_is_not_expanded(self):
        self.assert_name_is_data(
            "pre-$VIM_SUDO_SAVE_PROBE-post.txt",
            extra_env={"VIM_SUDO_SAVE_PROBE": "expanded-name"},
        )

    def test_percent_and_hash_do_not_bypass_quoting(self):
        # "%" and "#" are expanded again when a later :execute rebuilds a :! command.
        self.assert_name_is_data("100%note#2.txt;echo injected>MARKER_PCT;")

    def test_bang_does_not_select_other_paths(self):
        # Vim backslash-escapes "!" and then the shell still splits on the space.
        self.assert_name_is_data("note!echo injected>MARKER_BANG")

    def test_second_sudo_in_the_name_does_not_run(self):
        self.assert_name_is_data("note.txt;sudo -n id -u >WHO;")


if __name__ == "__main__":
    unittest.main(verbosity=2)
