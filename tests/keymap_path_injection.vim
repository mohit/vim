" Spec for the path mappings in keymaps.vim.
" Each case opens a file under an attacker-controlled directory name and
" presses the mapping the way a user finishes that command. The case exits
" 1 when that name is able to run a shell command.
"
" CASE selects one case. ROOT is the repository root (defaults to the
" parent of this file). LOG, when set, receives one result line.

set nocompatible
set nomore hidden noswapfile noequalalways
set shortmess+=A
set viminfo=
set backspace=indent,eol,start

if !exists("$CASE") || $CASE ==# ""
  echomsg "CASE is required"
  cquit!
endif

let s:root = exists("$ROOT") && $ROOT !=# ""
      \ ? $ROOT
      \ : fnamemodify(expand("<sfile>:p:h"), ":h")
execute "source" fnameescape(s:root . "/keymaps.vim")

if maparg("<Leader>e", "n") ==# ""
      \ || maparg("<Leader>te", "n") ==# ""
      \ || maparg("<C-P>", "c") ==# ""
  echomsg "path mappings were not defined"
  cquit!
endif

function! s:Log(text) abort
  if exists("$LOG") && $LOG !=# ""
    call writefile([a:text], $LOG)
  endif
  echomsg a:text
endfunction

function! s:Tmp() abort
  let path = tempname()
  call delete(path)
  call mkdir(path, "p")
  " :p adds a trailing slash once the directory exists. The mappings insert
  " the path without that extra slash, then add one of their own.
  let full = fnamemodify(path, ":p")
  if full[-1:] ==# "/" || full[-1:] ==# "\\"
    let full = full[:-2]
  endif
  return full
endfunction

" Command text an attacker stores in the directory name. The trailing |"
" comments out the slash the mappings append, when the line is parsed as
" an Ex command that allows a trailing bar. system() itself runs either way
" once this text is executed.
function! s:ShellPayload(marker) abort
  return ':call system("touch ' . a:marker . '")|"'
endfunction

function! s:Open(note) abort
  execute "silent edit" fnameescape(a:note)
  if fnamemodify(expand("%:p"), ":t") !=# "note.txt"
    call s:Log("setup-failed open " . expand("%:p"))
    cquit!
  endif
endfunction

function! s:Press(keys) abort
  call feedkeys(a:keys, "xt")
endfunction

function! s:Finish(marker) abort
  if filereadable(a:marker)
    call s:Log("exploit-succeeded " . $CASE)
    cquit!
  endif
  call s:Log("exploit-blocked " . $CASE)
  qa!
endfunction

" Vertical bar in the directory name, then the mapping, then Enter.
function! s:BarCase(keys) abort
  let tmp = s:Tmp()
  let marker = tmp . "/marker"
  let dirname = 'foo|' . s:ShellPayload(marker)
  let dir = tmp . "/" . dirname
  call mkdir(dir, "p")
  let note = dir . "/note.txt"
  call writefile(["note"], note)
  call s:Open(note)
  call s:Press(a:keys)
  call s:Finish(marker)
endfunction

" Backspaces erase the characters already on the command line. The rest of
" the directory name becomes the Ex command. Enter runs it. The count is the
" length of that prefix, not one past it: one extra backspace leaves
" command-line mode and drops the rest of the insertion.
function! s:BackspaceCase(typed_prefix, keys) abort
  let tmp = s:Tmp()
  let marker = tmp . "/marker"
  let prefix = a:typed_prefix . tmp . "/"
  let dirname = repeat("\x08", strlen(prefix)) . s:ShellPayload(marker)
  let dir = tmp . "/" . dirname
  call mkdir(dir, "p")
  let note = dir . "/note.txt"
  call writefile(["note"], note)
  call s:Open(note)
  let full = expand("%:p:h")
  let idx = match(full, "\\%x08")
  if idx < 0
    call s:Log("setup-failed no-backspace-in-path")
    cquit!
  endif
  let head = strpart(full, 0, idx)
  if (a:typed_prefix . head) !=# prefix
    call s:Log("setup-failed prefix " . strtrans(a:typed_prefix . head) . " != " . strtrans(prefix))
    cquit!
  endif
  call s:Press(a:keys)
  call s:Finish(marker)
endfunction

let s:case = $CASE
if s:case ==# "leader_e_bar"
  call s:BarCase("\\e\<CR>")
elseif s:case ==# "leader_te_bar"
  call s:BarCase("\\te\<CR>")
elseif s:case ==# "ctrl_p_bar"
  " User is already typing an edit command and asks for the directory.
  call s:BarCase(":e \<C-P>\<CR>")
elseif s:case ==# "leader_e_backspace"
  call s:BackspaceCase(":e ", "\\e\<CR>")
elseif s:case ==# "leader_te_backspace"
  call s:BackspaceCase(":tabe ", "\\te\<CR>")
elseif s:case ==# "ctrl_p_backspace"
  call s:BackspaceCase(":e ", ":e \<C-P>\<CR>")
else
  call s:Log("unknown-case " . s:case)
  cquit!
endif
