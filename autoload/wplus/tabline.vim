" wplus/tabline.vim — custom tabline showing buffer list (replaces airline tabline)
" Shows all listed buffers; active buffer is highlighted.

if exists('g:autoloaded_wplus_tabline') | finish | endif
let g:autoloaded_wplus_tabline = 1


function! wplus#tabline#render() abort
    let l:current = bufnr('%')
    let l:bufs    = filter(range(1, bufnr('$')), 'buflisted(v:val)')
    if empty(l:bufs)
        return '%#WplusTabFill#%T'
    endif

    let l:entries = []
    let l:cur_idx = 0
    for l:i in range(len(l:bufs))
        let l:bufnum = l:bufs[l:i]
        if l:bufnum == l:current
            let l:cur_idx = l:i
        endif
        let l:name = fnamemodify(bufname(l:bufnum), ':t')
        if empty(l:name) | let l:name = '[No Name]' | endif
        let l:escaped = substitute(l:name, '\m%', '%%', 'g')
        let l:modified = getbufvar(l:bufnum, '&modified')
        if l:bufnum == l:current
            let l:hl = l:modified ? 'WplusTabModSel' : 'WplusTabSel'
        else
            let l:hl = l:modified ? 'WplusTabModNorm' : 'WplusTabNormal'
        endif
        let l:label = ' ' . l:name . (l:modified ? ' ●' : '') . ' '
        let l:disp_label = ' ' . l:escaped . (l:modified ? ' ●' : '') . ' '
        let l:seg = '%#' . l:hl . '#'
        if has('nvim')
            let l:seg .= '%' . l:bufnum . '@wplus#tabline#click@'
        endif
        let l:seg .= l:disp_label
        call add(l:entries, {
            \ 'seg': l:seg,
            \ 'width': strdisplaywidth(l:label),
            \ })
    endfor

    " Window around the active buffer so narrow terminals never clip it away
    let l:max_w = max([20, &columns])
    let l:left = l:cur_idx
    let l:right = l:cur_idx
    let l:used = l:entries[l:cur_idx].width
    while l:left > 0 || l:right < len(l:entries) - 1
        let l:expanded = 0
        if l:right + 1 < len(l:entries)
            let l:reserve = (l:left > 0 ? 3 : 0) + (l:right + 1 < len(l:entries) - 1 ? 3 : 0)
            if l:used + l:entries[l:right + 1].width + l:reserve <= l:max_w
                let l:right += 1
                let l:used += l:entries[l:right].width
                let l:expanded = 1
            endif
        endif
        if l:left > 0
            let l:reserve = (l:left - 1 > 0 ? 3 : 0) + (l:right < len(l:entries) - 1 ? 3 : 0)
            if l:used + l:entries[l:left - 1].width + l:reserve <= l:max_w
                let l:left -= 1
                let l:used += l:entries[l:left].width
                let l:expanded = 1
            endif
        endif
        if !l:expanded | break | endif
    endwhile

    let l:out = l:left > 0 ? '%#WplusTabFill# « ' : ''
    for l:i in range(l:left, l:right)
        let l:out .= l:entries[l:i].seg
    endfor
    if l:right < len(l:entries) - 1
        let l:out .= '%#WplusTabFill# » '
    endif
    let l:out .= '%#WplusTabFill#%T'
    return l:out
endfunction

" Click handler for mouse support
function! wplus#tabline#click(bufnum, ...) abort
    execute 'buffer ' . a:bufnum
endfunction

function! wplus#tabline#setup() abort
    set showtabline=2
    set tabline=%!wplus#tabline#render()
    augroup wplus_tabline
        autocmd!
        autocmd BufAdd,BufDelete,BufEnter,BufWipeout * set tabline=%!wplus#tabline#render()
    augroup END
endfunction
