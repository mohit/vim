"""""""""""""""""""""""""""MAPPINGS"""""""""""""""""""""""""""

"specialized leader key
let mapleader="\\"

imap jj <Esc>

"Trick if forgot to sudo
cmap w!! %!sudo tee > /dev/null %:S

"removes highlighting from search after space
:noremap <silent> <Space> :silent noh<Bar>echo<CR>

" Shortcut to rapidly toggle `set list`
" Use the same symbols as TextMate for tabstops and EOLs
nmap <leader>c :set list!<CR>
set listchars=tab:▸\ ,eol:¬

nnoremap <leader>u :MundoToggle<CR>

" ZoomWinTab configuration
map <Leader><Leader> :ZoomWinTabToggle<CR>

" Directory of the current file, escaped so the command line parses it as one
" file name argument (and as one word if the command is passed to a shell)
" instead of splitting it on characters such as | ; or $.
function! s:CurrentDirArg() abort
  return escape(fnameescape(expand('%:p:h') . '/'), ';&()>^~=')
endfunction

" Opens an edit command with the path of the currently edited file filled in
" Normal mode: <Leader>e
map <Leader>e :e <C-R><C-R>=<SID>CurrentDirArg()<CR>

" Opens a tab edit command with the path of the currently edited file filled in
" Normal mode: <Leader>t
map <Leader>te :tabe <C-R><C-R>=<SID>CurrentDirArg()<CR>

" Inserts the path of the currently edited file into a command
" Command mode: Ctrl+P
cmap <C-P> <C-R><C-R>=<SID>CurrentDirArg()<CR>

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
" :NERDTree pastes its argument into a quoted command string, so pass the
" directory to NERDTree's creator as a value instead.
nnoremap <silent> <C-d> :call g:NERDTreeCreator.CreateTabTree(expand('%:p:h'))<CR>

