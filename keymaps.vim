"""""""""""""""""""""""""""MAPPINGS"""""""""""""""""""""""""""

"specialized leader key
let mapleader="\\"

imap jj <Esc>

" File names are attacker-controlled data (e.g. paths from an extracted
" archive). Mappings below must never replay them as keys (<C-R>=, <expr>)
" or splice them unescaped into Ex or shell commands.
function! s:HasControlChars(name) abort
  return a:name =~# '[\x01-\x1f\x7f]'
endfunction

function! s:Refuse(what) abort
  echohl ErrorMsg
  echomsg 'keymaps: refusing ' . a:what . ' containing control characters'
  echohl None
  return ''
endfunction

" Directory of the current file, escaped as a single Ex file argument.
function! s:CurrentDirArg() abort
  let dir = expand('%:p:h')
  if s:HasControlChars(dir)
    return s:Refuse('directory name')
  endif
  return fnameescape(dir . '/')
endfunction

" For use with c_CTRL-\_e: sets the command-line text directly, so the
" inserted text is never interpreted as typed keys.
function! s:InsertInCmdline(text) abort
  let line = getcmdline()
  let pos = getcmdpos() - 1
  call setcmdpos(pos + strlen(a:text) + 1)
  return strpart(line, 0, pos) . a:text . strpart(line, pos)
endfunction

function! s:SudoWriteCmd() abort
  let file = expand('%:p')
  if file ==# ''
    return ''
  endif
  if s:HasControlChars(file)
    return s:Refuse('file name')
  endif
  return '%!sudo tee > /dev/null ' . shellescape(file, 1)
endfunction

"Trick if forgot to sudo
cnoremap w!! <C-\>e<SID>InsertInCmdline(<SID>SudoWriteCmd())<CR>

"removes highlighting from search after space
:noremap <silent> <Space> :silent noh<Bar>echo<CR>

" Shortcut to rapidly toggle `set list`
" Use the same symbols as TextMate for tabstops and EOLs
nmap <leader>c :set list!<CR>
set listchars=tab:▸\ ,eol:¬

nnoremap <leader>u :MundoToggle<CR>

" ZoomWinTab configuration
map <Leader><Leader> :ZoomWinTabToggle<CR>

" Opens an edit command with the path of the currently edited file filled in
" Normal mode: <Leader>e
nnoremap <Leader>e :<C-\>e'e ' . <SID>CurrentDirArg()<CR>

" Opens a tab edit command with the path of the currently edited file filled in
" Normal mode: <Leader>t
nnoremap <Leader>te :<C-\>e'tabe ' . <SID>CurrentDirArg()<CR>

" Inserts the path of the currently edited file into a command
" Command mode: Ctrl+P
cnoremap <C-P> <C-\>e<SID>InsertInCmdline(<SID>CurrentDirArg())<CR>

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
" :NERDTree splices its argument into a quoted Vim string ('<args>'), so pass
" the directory to NERDTree's creator as a value instead.
function! s:NERDTreeCurrentDir() abort
  call g:NERDTreeCreator.CreateTabTree(expand('%:p:h'))
endfunction
nnoremap <silent> <C-d> :call <SID>NERDTreeCurrentDir()<CR>

