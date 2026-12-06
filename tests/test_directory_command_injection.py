#!/usr/bin/env python3
"""Command injection from an unescaped path in keymaps.vim.

These tests drive the mappings in keymaps.vim. They fail while a directory or
file name can run a shell command, and pass once that name is only data.

    python3 tests/test_directory_command_injection.py

NERDTree is the plugin declared by vimrc (`Plug 'scrooloose/nerdtree'`). The
test checks out the same commit the plugin's default branch currently points
at and loads plugin/NERD_tree.vim, which is what vim-plug puts on the runtime
path. Ctrl-d is defined as `:NERDTree %:h`. NERDTree turns that into
`call g:NERDTreeCreator.CreateTabTree('<args>')` and Vim executes the result.
A single quote in the directory name ends that string, and a bar then starts
another editor command. Backslash-escaping the path (fnameescape) does not
stop that, because the quote is inside a single-quoted command string.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
KEYMAPS = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else REPO / "keymaps.vim"
NERDTREE_COMMIT = "690d061b591525890f1471c6675bcb5bdc8cdff9"
NERDTREE_URL = "https://github.com/scrooloose/nerdtree.git"

VIM_DRIVER = r"""
set nocompatible
set nomore
set shortmess+=A
set runtimepath^=$INJ_NERDTREE
runtime plugin/NERD_tree.vim
execute 'source' fnameescape($INJ_KEYMAPS)
execute 'edit' fnameescape($INJ_FILE)
let opened = expand('%:p')
if $INJ_MODE ==# 'ctrld'
  call feedkeys("\<C-d>", 'xt')
elseif $INJ_MODE ==# 'leadere'
  call feedkeys("\\e\<CR>", 'xt')
elseif $INJ_MODE ==# 'leaderte'
  call feedkeys("\\te\<CR>", 'xt')
elseif $INJ_MODE ==# 'ctrlp'
  call feedkeys(":e \<C-P>\<CR>", 'xt')
elseif $INJ_MODE ==# 'wbang'
  call feedkeys(":w!!\<CR>", 'xt')
else
  call writefile(['bad-mode'], $INJ_LOG)
  cquit
endif
let root = ''
if exists('b:NERDTree')
  let root = b:NERDTree.root.path.str()
endif
call writefile([
      \ 'opened=' . opened,
      \ 'buf=' . bufname('%'),
      \ 'err=' . v:errmsg,
      \ 'root=' . root,
      \ 'map_cd=' . maparg('<C-d>', 'n'),
      \ 'map_e=' . maparg('\e', 'n'),
      \ 'map_te=' . maparg('\te', 'n'),
      \ 'map_cp=' . maparg('<C-P>', 'c'),
      \ 'map_w=' . maparg('w!!', 'c'),
      \ 'nerd=' . exists(':NERDTree'),
      \ ], $INJ_LOG)
qa!
"""


def fail(message: str) -> None:
    print(f"FAIL {message}")
    raise AssertionError(message)


def ensure_nerdtree(cache: Path) -> Path:
    plugin = cache / "plugin" / "NERD_tree.vim"
    if plugin.is_file():
        return cache
    if cache.exists():
        shutil.rmtree(cache)
    cache.parent.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env["GIT_TERMINAL_PROMPT"] = "0"
    subprocess.run(
        ["git", "init", str(cache)],
        check=True,
        env=env,
        capture_output=True,
        text=True,
    )
    subprocess.run(
        ["git", "-C", str(cache), "fetch", "--depth", "1", NERDTREE_URL, NERDTREE_COMMIT],
        check=True,
        env=env,
        capture_output=True,
        text=True,
    )
    subprocess.run(
        ["git", "-C", str(cache), "checkout", "--detach", "FETCH_HEAD"],
        check=True,
        env=env,
        capture_output=True,
        text=True,
    )
    if not plugin.is_file():
        fail(f"NERDTree plugin file missing at {plugin}")
    return cache


def parse_log(path: Path) -> dict[str, str]:
    data: dict[str, str] = {}
    for line in path.read_text().splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            data[key] = value
    return data


def run_vim(mode: str, filepath: Path, nerdtree: Path, work: Path) -> dict[str, str]:
    log = work / f"log-{mode}-{os.getpid()}.txt"
    script = work / "driver.vim"
    script.write_text(VIM_DRIVER)
    env = os.environ.copy()
    env["HOME"] = str(work / "home")
    env["INJ_MODE"] = mode
    env["INJ_FILE"] = str(filepath)
    env["INJ_LOG"] = str(log)
    env["INJ_KEYMAPS"] = str(KEYMAPS)
    env["INJ_NERDTREE"] = str(nerdtree)
    (work / "home").mkdir(exist_ok=True)
    completed = subprocess.run(
        ["vim", "-Nu", "NONE", "-n", "--not-a-term", "-S", str(script)],
        cwd=str(filepath.parent),
        env=env,
        capture_output=True,
        text=True,
        stdin=subprocess.DEVNULL,
        timeout=20,
    )
    if completed.returncode != 0:
        fail(
            f"{mode} vim exited {completed.returncode}: {completed.stderr[-400:]}"
        )
    if not log.is_file():
        fail(f"{mode} produced no log")
    info = parse_log(log)
    if info.get("opened") != str(filepath):
        fail(f"{mode} opened {info.get('opened')!r}, want {filepath}")
    return info


def write_note(directory: Path, name: str = "note.txt") -> Path:
    directory.mkdir(parents=True, exist_ok=True)
    note = directory / name
    note.write_text("hi\n")
    return note


def shell_marker_command(marker: Path) -> str:
    return f'printf hit>{marker}'


def main() -> None:
    if not KEYMAPS.is_file():
        fail(f"missing keymaps: {KEYMAPS}")
    failures: list[str] = []

    def check(name: str, cond: bool, detail: str) -> None:
        if cond:
            print(f"PASS {name}")
        else:
            print(f"FAIL {name}: {detail}")
            failures.append(name)

    with tempfile.TemporaryDirectory(prefix="vim-keymap-inj-") as tmp:
        work = Path(tmp)
        nerdtree = ensure_nerdtree(Path("/tmp") / f"nerdtree-{NERDTREE_COMMIT}")

        safe_dir = work / "safe-project"
        safe_note = write_note(safe_dir)
        safe = run_vim("ctrld", safe_note, nerdtree, work)
        check(
            "ctrl_d_still_opens_tree_for_a_normal_directory",
            safe.get("buf", "").startswith("NERD_tree")
            and safe.get("root") == str(safe_dir)
            and "NERDTree" in safe.get("map_cd", ""),
            f"buf={safe.get('buf')!r} root={safe.get('root')!r} map={safe.get('map_cd')!r}",
        )

        def attack_dir(case: str, dirname: str, prefix: bool) -> tuple[Path, Path]:
            base = work / case / "tree"
            marker = work / f"marker-{case}"
            marker.unlink(missing_ok=True)
            note = write_note(base / dirname)
            if prefix:
                (base / "legit").mkdir(exist_ok=True)
            return note, marker

        quote = "legit')|call system(\"" + shell_marker_command(work / "marker-ctrl-d") + "\")|\""
        note, marker = attack_dir("ctrl-d", quote, prefix=True)
        info = run_vim("ctrld", note, nerdtree, work)
        check(
            "ctrl_d_directory_name_cannot_run_a_shell_command",
            not marker.exists() and "NERDTree" in info.get("map_cd", ""),
            f"marker={marker.exists()} err={info.get('err')!r} root={info.get('root')!r}",
        )

        quote_np = "legit')|call system(\"" + shell_marker_command(work / "marker-ctrl-d-noprefix") + "\")|\""
        note, marker = attack_dir("ctrl-d-noprefix", quote_np, prefix=False)
        info = run_vim("ctrld", note, nerdtree, work)
        check(
            "ctrl_d_runs_no_shell_command_when_the_text_before_the_quote_is_not_a_directory",
            not marker.exists(),
            f"marker={marker.exists()} err={info.get('err')!r}",
        )

        for case, mode, map_key in (
            ("leader-e", "leadere", "map_e"),
            ("leader-te", "leaderte", "map_te"),
            ("ctrl-p", "ctrlp", "map_cp"),
        ):
            marker = work / f"marker-{case}"
            dirname = "legit|call system(\"" + shell_marker_command(marker) + "\")|\""
            note, _ = attack_dir(case, dirname, prefix=True)
            info = run_vim(mode, note, nerdtree, work)
            check(
                f"{case.replace('-', '_')}_directory_name_cannot_run_a_shell_command",
                not marker.exists() and info.get(map_key, "") != "",
                f"marker={marker.exists()} map={info.get(map_key)!r} err={info.get('err')!r}",
            )

        # :w!! appends the current path to a shell command. A metacharacter in
        # the file name is interpreted by the shell. Command substitution runs
        # while the shell parses the line.
        wdir = work / "wbang"
        wdir.mkdir()
        marker = wdir / "shell-marker"
        note = write_note(wdir, "note$(printf hit>shell-marker)")
        info = run_vim("wbang", note, nerdtree, work)
        check(
            "w_bang_file_name_cannot_run_a_shell_command",
            not marker.exists() and "sudo tee" in info.get("map_w", ""),
            f"marker={marker.exists()} map={info.get('map_w')!r} err={info.get('err')!r}",
        )

    if failures:
        print(f"{len(failures)} test(s) failed: {', '.join(failures)}")
        sys.exit(1)
    print("all tests passed")


if __name__ == "__main__":
    try:
        main()
    except AssertionError:
        sys.exit(1)
    except subprocess.TimeoutExpired as exc:
        print(f"FAIL vim timed out: {exc.cmd}")
        sys.exit(1)
