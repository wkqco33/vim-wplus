" wplus/indent.vim — indent guide lines (replaces indentLine)
" Uses 'conceal' to overlay a guide character at each indent level.

if exists('g:autoloaded_wplus_indent') | finish | endif
let g:autoloaded_wplus_indent = 1

let g:wplus_indent_char          = get(g:, 'wplus_indent_char',          '▏')
let g:wplus_indent_ft_exclude    = get(g:, 'wplus_indent_ft_exclude',
            \ ['json', 'markdown', 'help', 'startify', 'NERDTree', 'tagbar', 'undotree',
            \  'wplusexplorer', 'wpluskeys', 'qf'])

" ── conceal-based guide ───────────────────────────────────────────────────
" We replace leading spaces at each tab stop with the guide character via
" syntax match + conceal.

" `syntax clear` raises E28 for a never-registered group, and `silent!` would
" still record it in v:errmsg.
function! s:clear_syntax() abort
    for l:group in ['WplusIndentLead', 'WplusIndentGuide']
        if hlexists(l:group)
            execute 'syntax clear' l:group
        endif
    endfor
endfunction

function! wplus#indent#enable() abort
    if get(b:, 'wplus_largefile', 0) | return | endif
    if !&modifiable || index(['quickfix', 'terminal', 'help', 'prompt', 'popup'], &buftype) >= 0
        return
    endif
    if index(g:wplus_indent_ft_exclude, &filetype) >= 0 | return | endif

    let l:sw = shiftwidth()
    if l:sw <= 0 | return | endif
    let l:char = type(g:wplus_indent_char) == v:t_string && strchars(g:wplus_indent_char) == 1
                \ ? g:wplus_indent_char : '▏'
    " Build a pattern that matches a guide-column space.
    " e.g. shiftwidth=4: match a space at columns 1,5,9,... (1-indexed)
    " We use \%1v, \%5v, … up to 80 columns.
    call s:clear_syntax()
    let l:cols = []
    let l:col = l:sw  " first guide is at column sw+1 (0-indexed: sw)
    while l:col <= 80
        call add(l:cols, printf('\%%%dv ', l:col + 1))
        let l:col += l:sw
    endwhile
    let l:pattern = '\m\(' . join(l:cols, '\|') . '\)'
    syntax match WplusIndentLead /\m^\s\+/ contains=WplusIndentGuide containedin=ALL
    execute 'syntax match WplusIndentGuide /' . l:pattern . '/ contained conceal cchar=' . l:char
    highlight default WplusIndentGuide ctermfg=238 guifg=#504945
    setlocal conceallevel=2
    setlocal concealcursor=niv
endfunction

function! wplus#indent#disable() abort
    call s:clear_syntax()
endfunction

function! wplus#indent#setup() abort
    augroup wplus_indent
        autocmd!
        autocmd FileType *            call wplus#indent#enable()
        autocmd BufWinEnter *         call wplus#indent#enable()
        autocmd OptionSet shiftwidth  call wplus#indent#enable()
    augroup END
endfunction
