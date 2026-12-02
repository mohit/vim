"""""""""""""""""""""""""""MAPPINGS"""""""""""""""""""""""""""

"specialized leader key
let mapleader="\\"

imap jj <Esc>

"Trick if forgot to sudo
" The file name must reach the shell as one quoted argument; the special flag
" of shellescape() also stops :write ! from expanding %, # and ! in it again.
function! s:SudoWrite() abort
  let l:path = expand('%:p')
  if empty(l:path)
    echoerr 'SudoWrite: buffer has no file name'
    return
  endif
  execute 'write !sudo tee -- ' . shellescape(l:path, 1) . ' >/dev/null'
  if !v:shell_error
    edit!
  endif
endfunction
command! -bar SudoWrite call s:SudoWrite()
cnoremap <expr> w!! getcmdtype() ==# ':' && getcmdline() ==# '' ? 'SudoWrite' : 'w!!'

"removes highlighting from search after space
:noremap <silent> <Space> :silent noh<Bar>echo<CR>

" Shortcut to rapidly toggle `set list`
" Use the same symbols as TextMate for tabstops and EOLs
nmap <leader>c :set list!<CR>
set listchars=tab:▸\ ,eol:¬

nnoremap <leader>u :MundoToggle<CR>

" ZoomWinTab configuration
map <Leader><Leader> :ZoomWinTabToggle<CR>

" Directory of the current file, for pasting into a command line. Every
" character outside a portable set is backslash-escaped, so the text stays
" literal both as an Ex file argument (no backtick, wildcard, %, # expansion)
" and as a shell word in :! commands.
function! s:CmdlineDir() abort
  let l:dir = expand('%:p:h') . '/'
  if l:dir =~# '[[:cntrl:]]'
    echohl ErrorMsg | echomsg 'Path contains a control character' | echohl None
    return ''
  endif
  return substitute(l:dir, '[^A-Za-z0-9_./+,@:=-]', '\\&', 'g')
endfunction

" Opens an edit command with the path of the currently edited file filled in
" Normal mode: <Leader>e
map <Leader>e :e <C-R>=<SID>CmdlineDir()<CR>

" Opens a tab edit command with the path of the currently edited file filled in
" Normal mode: <Leader>t
map <Leader>te :tabe <C-R>=<SID>CmdlineDir()<CR>

" Inserts the path of the currently edited file into a command
" Command mode: Ctrl+P
cmap <C-P> <C-R>=<SID>CmdlineDir()<CR>

" pasting
set pastetoggle=<leader>sp


"change to next and previous buffers
noremap <silent> <C-h> :bp<CR>
noremap <silent> <C-l> :bn<CR>

"change to next quickfix error
noremap <silent><leader>h :cp<CR>
noremap <silent><leader>l :cn<CR>

"caps to escape
map! <C-j> <Esc>
map <C-j> <Esc>

"NERDTree Ctrl-n for nerdtree
nnoremap <silent> <C-n> :NERDTreeToggle<CR>
map <Leader>n :NERDTreeToggle<CR>

"change nerdtree directory to directory containing current file Ctr-d goto dir
nnoremap <silent> <C-d> :NERDTree %:h<CR>

