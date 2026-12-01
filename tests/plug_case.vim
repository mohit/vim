" Drive one vim-plug command against a case directory prepared by
" tests/remote_ref_shell_injection.sh. Options are read from files so ref
" names that contain quotes or metacharacters are not reparsed by Vim.
set nocompatible
set nomore
set shortmess+=A
let g:plug_threads = 1

let s:repo = $VIM_REPO
let s:home = $PLUG_HOME
let s:case = $PLUG_CASE
execute 'set rtp^=' . fnameescape(s:repo)

call plug#begin(s:home)
let s:uri = readfile(s:case . '/uri')[0]
let s:opt = {}
for s:key in ['tag', 'branch', 'commit']
  if filereadable(s:case . '/' . s:key)
    let s:opt[s:key] = readfile(s:case . '/' . s:key)[0]
  endif
endfor
call plug#(s:uri, s:opt)
call plug#end()

for s:cmd in readfile(s:case . '/commands')
  execute s:cmd
endfor
if filereadable(s:case . '/post.vim')
  execute 'source' fnameescape(s:case . '/post.vim')
endif
qa!
