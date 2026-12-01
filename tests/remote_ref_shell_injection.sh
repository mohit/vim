#!/usr/bin/env bash
# Spec for the vim-plug shell injection in autoload/plug.vim.
#
# Wildcard tags are resolved with `git tag --list` and the first name is
# interpolated into `git checkout` after escaping only spaces. Branch names,
# commit ids, the update merge ref, the PlugStatus rev-list ref, and the
# PlugDiff revert checkout share that shell sink.
#
# Each case publishes a benign tree (a README only) and puts the payload in
# a ref name. A marker file means the shell executed the ref. These tests
# fail while that happens and pass once every ref is passed to git as one
# shell word (or rejected before the shell runs). A side effect still fails
# the test if it lands before a later rejection.
#
# Run from a checkout of this repository:
#   bash tests/remote_ref_shell_injection.sh

set -eu

REPO=$(cd "$(dirname "$0")/.." && pwd)
DRIVER="$REPO/tests/plug_case.vim"
ROOT=$(mktemp -d)
FAILURES=0
PASSES=0

cleanup() {
  rm -rf "$ROOT"
}
trap cleanup EXIT

if ! command -v vim >/dev/null 2>&1 || ! command -v git >/dev/null 2>&1; then
  echo "harness error: vim and git are required" >&2
  exit 2
fi

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_CONFIG_GLOBAL

init_remote() {
  local remote=$1
  git init -q -b master "$remote"
  git -C "$remote" config user.email test@example.com
  git -C "$remote" config user.name test
  printf 'benign readme\n' > "$remote/README"
  git -C "$remote" add README
  git -C "$remote" commit -qm 'benign tree'
  # The payload must be the ref name. A sourced plugin file would be a
  # different channel.
  if find "$remote" -path '*/.git' -prune -o -type f -print | grep -vq '/README$'; then
    echo "harness error: remote tree is not README-only" >&2
    exit 2
  fi
}

require_newest_tag() {
  local remote=$1
  local tag=$2
  local first
  first=$(git -C "$remote" tag --list '*' --sort -version:refname)
  first=${first%%$'\n'*}
  if [[ "$first" != "$tag" ]]; then
    echo "harness error: payload tag is not selected first" >&2
    echo "  first: $first" >&2
    echo "  want:  $tag" >&2
    exit 2
  fi
}

run_vim() {
  local case_dir=$1
  local log=$2
  env -u GIT_DIR -u GIT_WORK_TREE \
    VIM_REPO="$REPO" PLUG_HOME="$case_dir/home" PLUG_CASE="$case_dir" \
    vim -n -N -u "$DRIVER" -U NONE -i NONE --not-a-term >"$log" 2>&1
}

# $1 name, $2 case dir, then marker paths. Fails if any marker exists.
expect_clean() {
  local name=$1
  local case_dir=$2
  shift 2
  local log=$case_dir/vim.log
  local status=0
  run_vim "$case_dir" "$log" || status=$?
  local marker hit=0
  for marker in "$@"; do
    if [[ -e "$marker" ]]; then
      hit=1
      echo "FAIL $name: shell executed ref payload ($marker)"
    fi
  done
  if [[ $hit -eq 0 && $status -ne 0 ]]; then
    echo "FAIL $name: vim exited $status before a clean result"
    hit=1
  fi
  if [[ $hit -eq 0 ]]; then
    echo "PASS $name"
    PASSES=$((PASSES + 1))
  else
    FAILURES=$((FAILURES + 1))
  fi
}

# --- wildcard tag, PlugInstall (the remote-tag attack) ---
# Marker paths are arguments, not a glob: the payload creates them only
# after Vim starts, so they must be named before they exist.
case_install_tag() {
  local name=$1
  local tag=$2
  shift 2
  local dir=$ROOT/$name
  mkdir -p "$dir/home" "$dir/markers"
  init_remote "$dir/remote"
  git -C "$dir/remote" tag 'v1.0.0'
  git -C "$dir/remote" tag "$tag"
  require_newest_tag "$dir/remote" "$tag"
  printf 'file://%s\n' "$dir/remote" > "$dir/uri"
  printf '%s\n' '*' > "$dir/tag"
  printf '%s\n' 'PlugInstall' > "$dir/commands"
  expect_clean "$name" "$dir" "$@"
}

semi='v2.0.0;touch$IFS'"$ROOT/install-semicolon/markers/pwned"
subst='v2.0.0$(touch$IFS'"$ROOT/install-subst/markers/pwned"')'
bt='v2.0.0`touch$IFS'"$ROOT/install-backtick/markers/pwned"'`'
qb=$(python3 - "$ROOT" <<'PY'
import sys
root = sys.argv[1]
m1 = root + "/install-quote/markers/break-unquoted"
m2 = root + "/install-quote/markers/break-naive-quotes"
print(f"v9.9.0;touch$IFS{m1};';touch$IFS{m2};'")
PY
)

case_install_tag install-semicolon "$semi" \
  "$ROOT/install-semicolon/markers/pwned"
case_install_tag install-subst "$subst" \
  "$ROOT/install-subst/markers/pwned"
case_install_tag install-backtick "$bt" \
  "$ROOT/install-backtick/markers/pwned"
case_install_tag install-quote "$qb" \
  "$ROOT/install-quote/markers/break-unquoted" \
  "$ROOT/install-quote/markers/break-naive-quotes"

# --- wildcard tag published after install, PlugUpdate ---
dir=$ROOT/update-semicolon
mkdir -p "$dir/home" "$dir/markers"
init_remote "$dir/remote"
git -C "$dir/remote" tag 'v1.0.0'
printf 'file://%s\n' "$dir/remote" > "$dir/uri"
printf '%s\n' '*' > "$dir/tag"
printf '%s\n' 'PlugInstall' > "$dir/commands"
expect_clean update-semicolon-install "$dir"
upd='v3.0.0;touch$IFS'"$dir/markers/pwned"
git -C "$dir/remote" tag "$upd"
require_newest_tag "$dir/remote" "$upd"
printf '%s\n' 'PlugUpdate' > "$dir/commands"
expect_clean update-semicolon "$dir" "$dir/markers/pwned"

# --- branch checkout on install, and checkout+merge on update ---
dir=$ROOT/install-branch
mkdir -p "$dir/home" "$dir/markers"
init_remote "$dir/remote"
printf 'file://%s\n' "$dir/remote" > "$dir/uri"
printf '%s\n' 'master;touch$IFS'"$dir/markers/pwned" > "$dir/branch"
printf '%s\n' 'PlugInstall' > "$dir/commands"
expect_clean install-branch "$dir" "$dir/markers/pwned"

dir=$ROOT/update-branch
mkdir -p "$dir/home" "$dir/markers"
init_remote "$dir/remote"
printf 'file://%s\n' "$dir/remote" > "$dir/uri"
printf '%s\n' 'master' > "$dir/branch"
printf '%s\n' 'PlugInstall' > "$dir/commands"
expect_clean update-branch-install "$dir"
printf '%s\n' 'master;touch$IFS'"$dir/markers/pwned" > "$dir/branch"
printf '%s\n' 'PlugUpdate' > "$dir/commands"
expect_clean update-branch "$dir" "$dir/markers/pwned"

# --- commit checkout (s:checkout) ---
dir=$ROOT/install-commit
mkdir -p "$dir/home" "$dir/markers"
init_remote "$dir/remote"
printf 'file://%s\n' "$dir/remote" > "$dir/uri"
printf '%s\n' 'HEAD;touch$IFS'"$dir/markers/pwned" > "$dir/commit"
printf '%s\n' 'PlugInstall' > "$dir/commands"
expect_clean install-commit "$dir" "$dir/markers/pwned"

# --- PlugStatus interpolates the branch into git rev-list ---
dir=$ROOT/status-rev-list
mkdir -p "$dir/home" "$dir/markers"
init_remote "$dir/remote"
branch='rel;touch$IFS'"$dir/markers/pwned"';'
git -C "$dir/remote" branch "$branch"
name=$(basename "$dir/remote")
git clone -q "file://$dir/remote" "$dir/home/$name"
git -C "$dir/home/$name" checkout -q "$branch"
printf 'file://%s\n' "$dir/remote" > "$dir/uri"
printf '%s\n' "$branch" > "$dir/branch"
printf '%s\n' 'PlugStatus' > "$dir/commands"
expect_clean status-rev-list "$dir" "$dir/markers/pwned"

# --- PlugDiff revert checkout ---
dir=$ROOT/revert-branch
mkdir -p "$dir/home" "$dir/markers"
init_remote "$dir/remote"
name=$(basename "$dir/remote")
git clone -q "file://$dir/remote" "$dir/home/$name"
git -C "$dir/home/$name" commit -q --allow-empty -m 'local reflog entry'
printf 'file://%s\n' "$dir/remote" > "$dir/uri"
printf '%s\n' 'master;touch$IFS'"$dir/markers/pwned" > "$dir/branch"
printf '%s\n' 'PlugDiff' > "$dir/commands"
cat > "$dir/post.vim" <<'EOF'
if search('^- remote:', 'w') == 0
  throw 'diff entry for remote was not shown'
endif
redir => s:names
silent scriptnames
redir END
let s:sid = matchstr(s:names, '\v\d+\ze:\s+\f*autoload/plug\.vim')
if empty(s:sid)
  throw 'plug.vim script id not found'
endif
call feedkeys("y\<CR>", 't')
execute 'call <SNR>'.s:sid.'_revert()'
EOF
expect_clean revert-branch "$dir" "$dir/markers/pwned"

echo
echo "$PASSES passed, $FAILURES failed"
if [[ $FAILURES -ne 0 ]]; then
  exit 1
fi
exit 0
