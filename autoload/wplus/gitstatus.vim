" wplus/gitstatus.vim — Lightweight Git status & staging popup

if exists('g:autoloaded_wplus_gitstatus') | finish | endif
let g:autoloaded_wplus_gitstatus = 1

let s:state = {'winid': -1, 'root': '', 'entries': [], 'idx': 0}

function! s:git_cmd(root, args) abort
    let l:cmd = ['git', '-c', 'core.quotePath=false', '-C', a:root] + a:args
    return systemlist(join(map(copy(l:cmd), 'shellescape(v:val)'), ' '))
endfunction

function! s:current_root() abort
    let l:file = expand('%:p')
    let l:dir = (!empty(l:file) && &buftype ==# '') ? fnamemodify(l:file, ':h') : getcwd()
    return wplus#util#find_git_root(l:dir)
endfunction

function! wplus#gitstatus#action_unavailable() abort
    if !executable('git')
        return 'Git required'
    endif
    if empty(s:current_root())
        return 'Git repository required'
    endif
    return ''
endfunction

function! s:unquote_git_path(path) abort
    if strlen(a:path) >= 2 && a:path[0] ==# '"' && a:path[-1:] ==# '"'
        let l:s = a:path[1:-2]
        let l:s = substitute(l:s, '\\"', '"', 'g')
        let l:s = substitute(l:s, '\\\\', '\\', 'g')
        return l:s
    endif
    return a:path
endfunction

function! wplus#gitstatus#collect(root) abort
    if empty(a:root) || !executable('git')
        return []
    endif
    let l:lines = s:git_cmd(a:root, ['status', '--porcelain=v1'])
    if v:shell_error != 0
        return []
    endif
    let l:entries = []
    for l:line in l:lines
        if len(l:line) < 4 | continue | endif
        let l:x = l:line[0]
        let l:y = l:line[1]
        let l:path = l:line[3:]
        " Handle renamed paths: "old -> new"
        if l:path =~# '\m -> '
            let l:path = split(l:path, '\m -> ')[-1]
        endif
        let l:path = s:unquote_git_path(l:path)
        let l:staged = (l:x !=# ' ' && l:x !=# '?') ? 1 : 0
        let l:badge = l:x ==# '?' ? '??' : (l:x . l:y)
        call add(l:entries, {
            \ 'x': l:x,
            \ 'y': l:y,
            \ 'badge': l:badge,
            \ 'staged': l:staged,
            \ 'path': l:path,
            \ })
    endfor
    return l:entries
endfunction

function! wplus#gitstatus#toggle_stage(root, entry) abort
    if empty(a:root) || empty(a:entry) | return 0 | endif
    if a:entry.staged
        call s:git_cmd(a:root, ['reset', 'HEAD', '--', a:entry.path])
        if v:shell_error != 0
            " Unborn HEAD (no commits yet) rejects `git reset HEAD`; remove from index instead.
            call s:git_cmd(a:root, ['rm', '--cached', '--', a:entry.path])
        endif
    else
        call s:git_cmd(a:root, ['add', '--', a:entry.path])
    endif
    return v:shell_error == 0
endfunction

function! s:render() abort
    if s:state.winid == -1 || empty(popup_getpos(s:state.winid)) | return | endif
    let l:lines = [' Git Status  (s/Space stage, d diff, Enter open, c AI commit, q close)']
    call add(l:lines, ' ' . repeat('─', 68))
    if empty(s:state.entries)
        call add(l:lines, '   Working tree clean.')
        call popup_settext(s:state.winid, l:lines)
        return
    endif
    let s:state.idx = max([0, min([s:state.idx, len(s:state.entries) - 1])])
    let l:max_rows = min([len(s:state.entries), 18])
    let l:offset = max([0, min([s:state.idx - l:max_rows / 2, len(s:state.entries) - l:max_rows])])
    for l:i in range(l:offset, l:offset + l:max_rows - 1)
        let l:e = s:state.entries[l:i]
        let l:prefix = l:i == s:state.idx ? ' > ' : '   '
        let l:mark = l:e.staged ? '[S]' : '[ ]'
        call add(l:lines, printf('%s%s %-2s  %s', l:prefix, l:mark, l:e.badge, l:e.path))
    endfor
    call popup_settext(s:state.winid, l:lines)
    call win_execute(s:state.winid, 'call cursor(' . (3 + s:state.idx - l:offset) . ', 1)')
endfunction

function! wplus#gitstatus#close() abort
    if s:state.winid != -1 && !empty(popup_getpos(s:state.winid))
        call popup_close(s:state.winid)
    endif
    let s:state.winid = -1
endfunction

function! wplus#gitstatus#_filter(winid, key) abort
    if a:winid != s:state.winid | return 0 | endif
    if a:key ==# "\<Esc>" || a:key ==# 'q' || a:key ==# "\<C-c>"
        call wplus#gitstatus#close()
        return 1
    elseif a:key ==# 'r'
        let s:state.entries = wplus#gitstatus#collect(s:state.root)
        call s:render()
        return 1
    elseif a:key ==# 'j' || a:key ==# "\<Down>" || a:key ==# "\<C-n>"
        if !empty(s:state.entries)
            let s:state.idx = min([s:state.idx + 1, len(s:state.entries) - 1])
            call s:render()
        endif
        return 1
    elseif a:key ==# 'k' || a:key ==# "\<Up>" || a:key ==# "\<C-p>"
        if !empty(s:state.entries)
            let s:state.idx = max([s:state.idx - 1, 0])
            call s:render()
        endif
        return 1
    elseif a:key ==# 's' || a:key ==# ' '
        let l:e = get(s:state.entries, s:state.idx, {})
        if !empty(l:e)
            call wplus#gitstatus#toggle_stage(s:state.root, l:e)
            let s:state.entries = wplus#gitstatus#collect(s:state.root)
            call s:render()
        endif
        return 1
    elseif a:key ==# "\<CR>"
        let l:e = get(s:state.entries, s:state.idx, {})
        let l:root = s:state.root
        call wplus#gitstatus#close()
        if !empty(l:e)
            call wplus#util#goto_edit_window()
            execute 'edit ' . fnameescape(l:root . '/' . l:e.path)
        endif
        return 1
    elseif a:key ==# 'd'
        let l:e = get(s:state.entries, s:state.idx, {})
        let l:root = s:state.root
        call wplus#gitstatus#close()
        if !empty(l:e)
            call wplus#util#goto_edit_window()
            execute 'edit ' . fnameescape(l:root . '/' . l:e.path)
            if exists(':WdiffviewFile') == 2
                WdiffviewFile
            endif
        endif
        return 1
    elseif a:key ==# 'c'
        call wplus#gitstatus#close()
        if exists(':WaiCommitMsg') == 2
            call feedkeys(":WaiCommitMsg\<CR>", 'ni')
        else
            call wplus#util#info_msg('gitstatus', 'AI commit module not enabled.')
        endif
        return 1
    endif
    return 1
endfunction

function! wplus#gitstatus#open() abort
    let l:reason = wplus#gitstatus#action_unavailable()
    if !empty(l:reason)
        call wplus#util#warn_msg('gitstatus', l:reason)
        return -1
    endif
    if !exists('*popup_create')
        call wplus#util#warn_msg('gitstatus', 'Popup window support required.')
        return -1
    endif
    call wplus#gitstatus#close()
    let l:root = s:current_root()
    let l:entries = wplus#gitstatus#collect(l:root)
    let s:state = {
        \ 'winid': -1,
        \ 'root': l:root,
        \ 'entries': l:entries,
        \ 'idx': 0,
        \ }
    let l:max_w = max([20, &columns - 4])
    let l:min_w = min([72, l:max_w])
    let l:max_h = max([5, &lines - 4])
    let l:min_h = min([max([min([len(l:entries), 18]), 3]) + 2, l:max_h])
    let s:state.winid = popup_create([], wplus#util#popup_options({
        \ 'title': ' wplus git status ',
        \ 'pos': 'center',
        \ 'minwidth': l:min_w,
        \ 'maxwidth': min([90, l:max_w]),
        \ 'minheight': l:min_h,
        \ 'maxheight': l:max_h,
        \ 'cursorline': 1,
        \ 'filter': 'wplus#gitstatus#_filter',
        \ 'mapping': 0,
        \ }))
    call s:render()
    return s:state.winid
endfunction

function! wplus#gitstatus#setup() abort
    command! WgitStatus call wplus#gitstatus#open()
endfunction
