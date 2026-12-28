" wplus/gitstatus.vim — Lightweight Git status & staging popup

if exists('g:autoloaded_wplus_gitstatus') | finish | endif
let g:autoloaded_wplus_gitstatus = 1

let s:state = {'winid': -1, 'preview_winid': -1, 'show_preview': 0, 'root': '', 'entries': [], 'idx': 0}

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
        let l:s = substitute(l:s, '\m\\"', '"', 'g')
        let l:s = substitute(l:s, '\m\\\\', '\\', 'g')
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

function! wplus#gitstatus#discard(root, entry) abort
    if empty(a:root) || empty(a:entry) | return 0 | endif
    let l:x = get(a:entry, 'x', '')
    let l:path = a:root . '/' . a:entry.path
    if l:x ==# '?'
        return delete(l:path, 'rf') == 0
    endif
    if l:x ==# 'A'
        " A staged new file does not exist in HEAD: reset+checkout leaves it
        " untracked and reports failure. Remove it from the index and delete it.
        let l:removed = 0
        call s:git_cmd(a:root, ['rm', '--cached', '-f', '--', a:entry.path])
        if v:shell_error == 0
            let l:removed = 1
        endif
        if filereadable(l:path) || isdirectory(l:path)
            return delete(l:path, isdirectory(l:path) ? 'rf' : '') == 0 ? l:removed : 0
        endif
        return l:removed
    endif
    if get(a:entry, 'staged', 0)
        call s:git_cmd(a:root, ['reset', 'HEAD', '--', a:entry.path])
    endif
    call s:git_cmd(a:root, ['checkout', '--', a:entry.path])
    return v:shell_error == 0
endfunction

function! wplus#gitstatus#list_branches(root) abort
    if empty(a:root) || !executable('git') | return [] | endif
    let l:lines = s:git_cmd(a:root, ['branch', '--format=%(HEAD)|%(refname:short)'])
    if v:shell_error != 0 | return [] | endif
    let l:out = []
    for l:l in l:lines
        let l:parts = split(l:l, '\m|', 1)
        if len(l:parts) < 2 || empty(l:parts[1]) | continue | endif
        let l:cur = l:parts[0] ==# '*' ? 1 : 0
        call add(l:out, {
            \ 'current': l:cur,
            \ 'name': l:parts[1],
            \ 'text': (l:cur ? '* ' : '  ') . l:parts[1],
            \ })
    endfor
    return l:out
endfunction

function! wplus#gitstatus#checkout(root, branch, create) abort
    if empty(a:root) || empty(a:branch) || !executable('git')
        return {'ok': 0, 'output': 'Invalid git checkout request'}
    endif
    let l:args = a:create ? ['checkout', '-b', a:branch] : ['checkout', a:branch]
    let l:out = s:git_cmd(a:root, l:args)
    return {'ok': v:shell_error == 0, 'output': join(l:out, "\n")}
endfunction

function! s:on_branch_pick(root, item) abort
    if type(a:item) != v:t_dict | return | endif
    let l:create = get(a:item, 'action', '') ==# 'create'
    let l:name = l:create ? trim(input('New branch name: ')) : get(a:item, 'name', '')
    if empty(l:name) | return | endif
    let l:res = wplus#gitstatus#checkout(a:root, l:name, l:create)
    if l:res.ok
        unlet! b:wplus_git_branch b:wplus_sl_branch
        redrawstatus
        call wplus#util#info_msg('gitstatus', 'Switched to branch ' . l:name)
    else
        call wplus#util#warn_msg('gitstatus', empty(l:res.output) ? 'Branch checkout failed' : l:res.output)
    endif
endfunction

function! wplus#gitstatus#branches() abort
    let l:reason = wplus#gitstatus#action_unavailable()
    if !empty(l:reason) | call wplus#util#warn_msg('gitstatus', l:reason) | return | endif
    let l:root = s:current_root()
    let l:items = wplus#gitstatus#list_branches(l:root)
    call add(l:items, {'name': '', 'action': 'create', 'text': '+ Create new branch...'})
    if has('popupwin') && exists('*wplus#finder#open')
        call wplus#finder#open(l:items, function('s:on_branch_pick', [l:root]), 'Git Branches', {'preview': 0})
    else
        call wplus#util#info_msg('gitstatus', join(map(copy(l:items), 'v:val.name'), ', '))
    endif
endfunction

function! wplus#gitstatus#collect_log(root, limit) abort
    if empty(a:root) || !executable('git') | return [] | endif
    let l:n = max([1, a:limit])
    let l:lines = s:git_cmd(a:root, ['log', '-n', string(l:n), '--format=%h%x09%ad%x09%an%x09%s', '--date=short'])
    if v:shell_error != 0 | return [] | endif
    let l:out = []
    for l:l in l:lines
        let l:p = split(l:l, "\\m\t", 1)
        if len(l:p) < 4 | continue | endif
        call add(l:out, {
            \ 'hash': l:p[0],
            \ 'date': l:p[1],
            \ 'author': l:p[2],
            \ 'subject': l:p[3],
            \ 'text': printf('%s  %s  %-14s  %s', l:p[0], l:p[1], wplus#util#fit_display(l:p[2], 14), l:p[3]),
            \ })
    endfor
    return l:out
endfunction

function! s:on_log_pick(root, item) abort
    if type(a:item) != v:t_dict || empty(get(a:item, 'hash', '')) | return | endif
    call wplus#diffview#commit(a:root, a:item.hash)
endfunction

function! wplus#gitstatus#log(...) abort
    let l:reason = wplus#gitstatus#action_unavailable()
    if !empty(l:reason) | call wplus#util#warn_msg('gitstatus', l:reason) | return | endif
    let l:root = s:current_root()
    let l:limit = a:0 >= 1 && a:1 > 0 ? a:1 : 50
    let l:items = wplus#gitstatus#collect_log(l:root, l:limit)
    if empty(l:items)
        call wplus#util#info_msg('gitstatus', 'No commits yet')
        return
    endif
    if has('popupwin') && exists('*wplus#finder#open')
        call wplus#finder#open(l:items, function('s:on_log_pick', [l:root]), 'Git Log', {'preview': 0})
    else
        call setqflist(map(copy(l:items), "{'text': v:val.text}"))
        botright copen
    endif
endfunction

function! s:update_preview() abort
    if !s:state.show_preview || s:state.winid == -1 || empty(popup_getpos(s:state.winid))
        return
    endif
    let l:e = get(s:state.entries, s:state.idx, {})
    if empty(l:e)
        let l:lines = ['(No file selected)']
        let l:title = ' Diff Preview '
    else
        let l:title = ' ' . fnamemodify(l:e.path, ':t') . ' '
        if l:e.x ==# '?'
            let l:full = s:state.root . '/' . l:e.path
            let l:lines = filereadable(l:full) ? readfile(l:full, '', 80) : ['(Unreadable file)']
        elseif l:e.staged
            let l:lines = s:git_cmd(s:state.root, ['diff', '--cached', '--no-ext-diff', '--', l:e.path])
        else
            let l:lines = s:git_cmd(s:state.root, ['diff', '--no-ext-diff', '--', l:e.path])
        endif
        if empty(l:lines) | let l:lines = ['(No diff output)'] | endif
        let l:lines = l:lines[:119]
    endif

    let l:mpos = popup_getpos(s:state.winid)
    if s:state.preview_winid == -1 || empty(popup_getpos(s:state.preview_winid))
        let l:w = max([30, min([76, &columns - 6])])
        let l:h = max([6, min([14, &lines - 6])])
        let l:line = min([max([1, l:mpos.line + l:mpos.height + 1]), max([1, &lines - l:h - 1])])
        let l:col = max([1, min([l:mpos.col, &columns - l:w - 1])])
        let s:state.preview_winid = popup_create(l:lines, wplus#util#popup_options({
            \ 'title': l:title,
            \ 'line': l:line,
            \ 'col': l:col,
            \ 'minwidth': l:w,
            \ 'maxwidth': l:w,
            \ 'minheight': l:h,
            \ 'maxheight': l:h,
            \ 'wrap': 0,
            \ }))
        silent! call win_execute(s:state.preview_winid, 'setlocal syntax=diff')
    else
        call popup_setoptions(s:state.preview_winid, {'title': l:title})
        call popup_settext(s:state.preview_winid, l:lines)
    endif
endfunction

function! s:close_preview() abort
    if s:state.preview_winid != -1 && !empty(popup_getpos(s:state.preview_winid))
        call popup_close(s:state.preview_winid)
    endif
    let s:state.preview_winid = -1
endfunction

function! s:render() abort
    if s:state.winid == -1 || empty(popup_getpos(s:state.winid)) | return | endif
    let l:lines = [' Git Status  (s stage, p preview, d diff, X discard, Enter open, c commit, q close)']
    call add(l:lines, ' ' . repeat('─', 78))
    if empty(s:state.entries)
        call add(l:lines, '   Working tree clean.')
        call popup_settext(s:state.winid, l:lines)
        if s:state.show_preview | call s:update_preview() | endif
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
    if s:state.show_preview
        call s:update_preview()
    endif
endfunction

function! wplus#gitstatus#close() abort
    call s:close_preview()
    if s:state.winid != -1 && !empty(popup_getpos(s:state.winid))
        call popup_close(s:state.winid)
    endif
    let s:state.winid = -1
    let s:state.show_preview = 0
endfunction

function! wplus#gitstatus#_filter(winid, key) abort
    if a:winid != s:state.winid | return 0 | endif
    if a:key ==# "\<Esc>" || a:key ==# 'q' || a:key ==# "\<C-c>"
        call wplus#gitstatus#close()
        return 1
    elseif a:key ==# 'p'
        let s:state.show_preview = !s:state.show_preview
        if s:state.show_preview
            call s:update_preview()
        else
            call s:close_preview()
        endif
        return 1
    elseif a:key ==# 'r'
        let s:state.entries = wplus#gitstatus#collect(s:state.root)
        call s:render()
        return 1
    elseif a:key ==# 'X'
        let l:e = get(s:state.entries, s:state.idx, {})
        if !empty(l:e) && confirm('Discard changes to ' . l:e.path . '?', "&Yes\n&No", 2) == 1
            call wplus#gitstatus#discard(s:state.root, l:e)
            let s:state.entries = wplus#gitstatus#collect(s:state.root)
            call s:render()
            silent! checktime
        endif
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
        \ 'preview_winid': -1,
        \ 'show_preview': 0,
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
    command! WgitBranch call wplus#gitstatus#branches()
    command! -nargs=? WgitLog call wplus#gitstatus#log(<q-args> != '' ? str2nr(<q-args>) : 50)
endfunction
