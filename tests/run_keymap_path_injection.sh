#!/bin/sh
# Runs the path-mapping injection cases against keymaps.vim.
# Exits 0 only when none of the cases can run a shell command.
# Exits 1 while the unsanitized expression-register insertion is present.

set -u

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root" || exit 1

fail=0
for case in \
  leader_e_bar \
  leader_te_bar \
  ctrl_p_bar \
  leader_e_backspace \
  leader_te_backspace \
  ctrl_p_backspace
do
  log=$(mktemp)
  echo "RUN $case"
  if CASE="$case" ROOT="$root" LOG="$log" \
      vim --clean --not-a-term -N -u NONE -i NONE -n \
        -S "$root/tests/keymap_path_injection.vim" </dev/null
  then
    echo "PASS $case $(cat "$log")"
  else
    echo "FAIL $case $(cat "$log")"
    fail=1
  fi
  rm -f "$log"
done

exit "$fail"
