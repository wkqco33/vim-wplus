" wplus/bufdelete.vim — close buffer without closing window
"
" :Bdelete  — delete current buffer, keep window (switch to alt/prev buffer)
" :Bwipeout — wipeout current buffer, keep window
" <leader>bd mapping

if exists('g:autoloaded_wplus_bufdelete') | finish | endif
let g:autoloaded_wplus_bufdelete = 1

function! wplus#bufdelete#setup() abort
    command! -bang Bdelete  call wplus#bufdelete#delete(<bang>0, 0)
    command! -bang Bwipeout call wplus#bufdelete#delete(<bang>0, 1)
    nnoremap <silent> <leader>bd :Bdelete<CR>
    nnoremap <silent> <leader>bD :Bwipeout<CR>
endfunction

function! wplus#bufdelete#delete(force, wipeout) abort
    let l:curbuf = bufnr('%')
    let l:bt = getbufvar(l:curbuf, '&buftype')

    if l:bt ==# 'quickfix'
        call wplus#util#warn_msg('bufdelete', 'cannot delete quickfix buffer')
        return
    endif

    if l:bt ==# 'terminal' && !a:force
                \ && exists('*wplus#terminal#is_running') && wplus#terminal#is_running(l:curbuf)
        call wplus#util#warn_msg('bufdelete', 'terminal is running (use ! to force)')
        return
    endif

    if !a:force && getbufvar(l:curbuf, '&modified')
        echohl WarningMsg
        echomsg '[wplus] buffer has unsaved changes (use ! to force, or :w first)'
        echohl None
        return
    endif

    " Find a suitable buffer to switch to in each window across all tabs
    let l:target = s:pick_altbuf(l:curbuf)
    let l:orig_tab = tabpagenr()
    let l:orig_win = win_getid()

    for l:w in getwininfo()
        if l:w.bufnr == l:curbuf && win_gotoid(l:w.winid)
            if l:target == -1
                enew
                let l:target = bufnr('%')
            else
                execute 'buffer ' . l:target
            endif
        endif
    endfor

    if l:orig_tab <= tabpagenr('$')
        silent! execute 'tabnext' l:orig_tab
    endif
    if win_id2tabwin(l:orig_win) != [0, 0]
        call win_gotoid(l:orig_win)
    endif

    " Now delete/wipeout the original buffer
    let l:cmd = a:wipeout ? 'bwipeout' : 'bdelete'
    if a:force
        let l:cmd .= '!'
    endif
    silent! execute l:cmd . ' ' . l:curbuf
endfunction

function! s:pick_altbuf(curbuf) abort
    " Prefer the alternate buffer (#)
    let l:alt = bufnr('#')
    if l:alt != -1 && l:alt != a:curbuf && buflisted(l:alt)
        return l:alt
    endif

    " Otherwise pick the previous listed buffer
    for l:buf in reverse(range(1, bufnr('$')))
        if l:buf != a:curbuf && buflisted(l:buf) && bufexists(l:buf)
            return l:buf
        endif
    endfor
    return -1
endfunction
