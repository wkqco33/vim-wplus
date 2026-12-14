" wplus/explorer.vim — Minimal file explorer sidebar with tree view

if exists('g:autoloaded_wplus_explorer') | finish | endif
let g:autoloaded_wplus_explorer = 1

let s:explorer_buf = -1
let s:expanded = {} " path -> 1 (expanded)
let s:tree_data = [] " List of {path, level, is_dir, name}
let g:wplus_explorer_max_entries = get(g:, 'wplus_explorer_max_entries', 1000)
let g:wplus_explorer_max_depth = get(g:, 'wplus_explorer_max_depth', 8)
let g:wplus_explorer_width = get(g:, 'wplus_explorer_width', 35)
let g:wplus_explorer_ignore = get(g:, 'wplus_explorer_ignore', [])
let s:truncated = 0
let s:entry_count = 0
let s:dir_cache = {}
let s:visited_paths = {} " Track visited realpath to detect symlink loops
let s:git_map = {}
let s:diag_map = {}
let s:filter = ''

function! s:normalize_dir(path) abort
    let l:path = simplify(fnamemodify(a:path, ':p'))
    if l:path !=# '/'
        let l:path = substitute(l:path, '/\+$', '', '')
    endif
    return l:path
endfunction

function! s:get_dir_entries(path) abort
    if has_key(s:dir_cache, a:path)
        return copy(s:dir_cache[a:path])
    endif

    try
        let l:files = readdir(a:path)
    catch
        return []
    endtry

    let l:p = a:path
    let l:files = filter(l:files, {_, v -> index(g:wplus_explorer_ignore, v) < 0})
    call sort(l:files, {a, b -> isdirectory(l:p . '/' . a) == isdirectory(l:p . '/' . b) ? (a ==# b ? 0 : (a ># b ? 1 : -1)) : (isdirectory(l:p . '/' . a) ? -1 : 1)})
    let s:dir_cache[a:path] = copy(l:files)
    return l:files
endfunction

function! s:inside_root(path) abort
    let l:root = resolve(s:normalize_dir(s:current_root))
    let l:path = fnamemodify(a:path, ':p')
    let l:parent = resolve(fnamemodify(l:path, ':h'))
    let l:target = (filereadable(l:path) || isdirectory(l:path)) ? resolve(l:path) : l:parent . '/' . fnamemodify(l:path, ':t')
    return l:target ==# l:root || l:target[: len(l:root)] ==# l:root . '/'
endfunction

function! s:invalidate_cache(path) abort
    let l:prefix = s:normalize_dir(a:path)
    for l:key in keys(copy(s:dir_cache))
        if l:key ==# l:prefix || l:key[: len(l:prefix)] ==# l:prefix . '/'
            unlet s:dir_cache[l:key]
        endif
    endfor
endfunction

function! wplus#explorer#toggle() abort
    let l:winid = bufwinid(s:explorer_buf)
    if l:winid != -1
        let l:cur_win = win_getid()
        if win_gotoid(l:winid)
            close
            if l:cur_win != l:winid
                call win_gotoid(l:cur_win)
            endif
        endif
    else
        call s:open_explorer()
    endif
endfunction

function! s:open_explorer(...) abort
    let l:path = a:0 > 0 && !empty(a:1) ? a:1 : getcwd()
    let l:buf = bufnr('^WplusExplorer$')
    if l:buf != -1 && bufexists(l:buf)
        execute 'topleft ' . max([1, g:wplus_explorer_width]) . 'vsplit'
        execute 'buffer' l:buf
    else
        execute 'topleft ' . max([1, g:wplus_explorer_width]) . 'vsplit'
        enew
        silent! file WplusExplorer
    endif
    let s:explorer_buf = bufnr('%')
    setfiletype wplus-explorer
    call s:init_buffer()
    call s:render(l:path)
    call wplus#explorer#meta#refresh_git(s:current_root, function('s:on_git_refreshed'))
endfunction

function! s:on_git_refreshed(git_map) abort
    let s:git_map = wplus#explorer#meta#normalize_map(a:git_map)
    let l:winid = bufwinid(s:explorer_buf)
    if l:winid == -1
        return
    endif
    let l:cur_win = win_getid()
    call win_gotoid(l:winid)
    let l:pos = getpos('.')
    call s:render(s:current_root)
    call setpos('.', l:pos)
    if l:cur_win != l:winid && win_id2win(l:cur_win) > 0
        call win_gotoid(l:cur_win)
    endif
endfunction

function! s:init_buffer() abort
    setlocal buftype=nofile bufhidden=hide noswapfile
    setlocal nobuflisted nomodifiable nonumber norelativenumber
    setlocal cursorline winfixwidth nowrap

    " Syntax highlighting
    syntax clear
    syntax match WplusExplorerRoot /^\%(\a:[\\\/]\|\/\).*$/
    syntax match WplusExplorerDir /^ \+▸.*/
    syntax match WplusExplorerDirOpen /^ \+▾.*/
    syntax match WplusExplorerBadge /\[[^\]]\+\]$/

    highlight default link WplusExplorerRoot Title
    highlight default link WplusExplorerDir  Directory
    highlight default link WplusExplorerDirOpen Directory
    highlight default link WplusExplorerBadge Comment

    nnoremap <buffer> <CR>  :call <SID>on_open('edit')<CR>
    nnoremap <buffer> s     :call <SID>on_open('split')<CR>
    nnoremap <buffer> v     :call <SID>on_open('vsplit')<CR>
    nnoremap <buffer> t     :call <SID>on_open('tabedit')<CR>
    nnoremap <buffer> a     :call <SID>on_add()<CR>
    " dd, not d: a single keypress should not start a delete, and bare 'd' would
    " also swallow every d{motion} inside the sidebar.
    nnoremap <buffer> dd    :call <SID>on_delete()<CR>
    nnoremap <buffer> r     :call <SID>on_rename()<CR>
    nnoremap <buffer> /     :call <SID>on_filter()<CR>
    nnoremap <buffer> <Esc> :call <SID>clear_filter()<CR>
    nnoremap <buffer> q     :close<CR>
    nnoremap <buffer> R     :call <SID>refresh()<CR>
endfunction

function! s:on_session_load() abort
    " Give Vim a moment to settle after session load
    call timer_start(50, {-> s:do_restore_explorer()})
endfunction

function! s:do_restore_explorer() abort
    let l:cur_win = win_getid()
    for l:w in range(1, winnr('$'))
        let l:buf = winbufnr(l:w)
        " Find explorer window by name
        if bufname(l:buf) =~# 'WplusExplorer'
            let s:explorer_buf = l:buf
            call win_gotoid(win_getid(l:w))
            setfiletype wplus-explorer
            call s:init_buffer()
            call s:render(getcwd())
            call win_gotoid(l:cur_win)
            redraw!
            return
        endif
    endfor
endfunction

function! s:is_expanded(path) abort
    return get(s:expanded, a:path, 0) || get(s:expanded, resolve(s:normalize_dir(a:path)), 0)
endfunction

function! s:render(root) abort
    let s:current_root = s:normalize_dir(a:root)
    let s:tree_data = []
    let s:truncated = 0
    let s:entry_count = 0
    let s:visited_paths = {}
    let s:diag_map = wplus#explorer#meta#collect_diag_map(s:current_root)
    if empty(s:filter)
        call s:build_tree(s:current_root, 0)
    else
        call s:build_filtered_tree(s:current_root, 0, s:filter)
    endif

    let l:winw = winwidth(bufwinid(s:explorer_buf))
    let l:header = s:current_root . (empty(s:filter) ? '' : ' [filter: ' . s:filter . ']')
    let l:lines = [l:header]
    for l:item in s:tree_data
        let l:indent = repeat('  ', l:item.level + 1)
        let l:prefix = l:item.is_dir ? (empty(s:filter) && !s:is_expanded(l:item.path) ? '▸ ' : '▾ ') : '  '
        let l:badge = wplus#explorer#meta#format_badge(l:item.path, s:git_map, s:diag_map)
        let l:prefix_w = strdisplaywidth(l:indent) + strdisplaywidth(l:prefix)
        let l:badge_w = strdisplaywidth(l:badge)
        if l:badge_w > 0 && l:prefix_w + l:badge_w + 2 > l:winw
            let l:badge = ''
            let l:badge_w = 0
        endif
        let l:avail = max([2, l:winw - l:prefix_w - l:badge_w])
        let l:name = wplus#util#fit_display(l:item.name, l:avail)
        call add(l:lines, l:indent . l:prefix . l:name . l:badge)
    endfor
    if s:truncated
        call add(l:lines, '  ... truncated ...')
    endif

    setlocal modifiable
    silent %delete _
    call setline(1, l:lines)
    setlocal nomodifiable
endfunction

function! s:build_filtered_tree(path, level, query) abort
    if s:entry_count >= g:wplus_explorer_max_entries || a:level >= g:wplus_explorer_max_depth
        let s:truncated = 1
        return 0
    endif
    let l:realpath = resolve(a:path)
    if has_key(s:visited_paths, l:realpath)
        return 0
    endif
    let s:visited_paths[l:realpath] = 1

    let l:matched_any = 0
    for l:f in s:get_dir_entries(a:path)
        if l:f ==# '.git' | continue | endif
        if s:entry_count >= g:wplus_explorer_max_entries
            let s:truncated = 1
            break
        endif
        let l:full = a:path . '/' . l:f
        let l:is_dir = isdirectory(l:full)
        let l:self_match = stridx(tolower(l:f), tolower(a:query)) >= 0
        if l:is_dir
            let l:idx = len(s:tree_data)
            call add(s:tree_data, {'path': l:full, 'level': a:level, 'is_dir': 1, 'name': l:f})
            let s:entry_count += 1
            let l:child_match = s:build_filtered_tree(l:full, a:level + 1, a:query)
            if !l:self_match && !l:child_match
                call remove(s:tree_data, l:idx)
                let s:entry_count -= 1
            else
                let l:matched_any = 1
            endif
        elseif l:self_match
            call add(s:tree_data, {'path': l:full, 'level': a:level, 'is_dir': 0, 'name': l:f})
            let s:entry_count += 1
            let l:matched_any = 1
        endif
    endfor
    return l:matched_any
endfunction

function! s:build_tree(path, level) abort
    if s:entry_count >= g:wplus_explorer_max_entries || a:level >= g:wplus_explorer_max_depth
        let s:truncated = 1
        return
    endif

    let l:realpath = resolve(a:path)
    " Detect symlink loops
    if has_key(s:visited_paths, l:realpath)
        return
    endif
    let s:visited_paths[l:realpath] = 1

    let l:files = s:get_dir_entries(a:path)
    
    for l:f in l:files
        if l:f ==# '.git' | continue | endif
        if s:entry_count >= g:wplus_explorer_max_entries
            let s:truncated = 1
            return
        endif
        let l:full = a:path . '/' . l:f
        let l:is_dir = isdirectory(l:full)
        call add(s:tree_data, {'path': l:full, 'level': a:level, 'is_dir': l:is_dir, 'name': l:f})
        let s:entry_count += 1
        
        if l:is_dir && s:is_expanded(l:full)
            call s:build_tree(l:full, a:level + 1)
        endif
    endfor
endfunction

" The tree entry on a given line, or {} if the line does not hold one.
"
" Line 1 is the root header, so entry N lives on line N+2. Callers used to index
" s:tree_data[lnum - 2] directly, which throws E684 on the trailing
" "... truncated ..." line and on any line of a stale window whose tree data has
" since shrunk.
function! s:item_at(lnum) abort
    let l:idx = a:lnum - 2
    if l:idx < 0 || l:idx >= len(s:tree_data)
        return {}
    endif
    return s:tree_data[l:idx]
endfunction

function! s:open_file_in_edit_win(path, ...) abort
    let l:cmd = a:0 > 0 ? a:1 : 'edit'
    if l:cmd ==# 'tabedit'
        execute 'tabedit' fnameescape(a:path)
        return
    endif

    if l:cmd !=# 'tabedit'
        call wplus#util#goto_edit_window()
        if l:cmd ==# 'split'
            split
        elseif l:cmd ==# 'vsplit'
            vsplit
        endif
    endif
    
    execute 'edit' fnameescape(a:path)
endfunction

function! s:on_open(cmd) abort
    let l:lnum = line('.')
    if l:lnum == 1 | return | endif
    let l:item = s:item_at(l:lnum)
    if empty(l:item) | return | endif

    if l:item.is_dir
        let l:resolved = resolve(s:normalize_dir(l:item.path))
        if s:is_expanded(l:item.path)
            silent! unlet s:expanded[l:item.path]
            silent! unlet s:expanded[l:resolved]
        else
            let s:expanded[l:item.path] = 1
        endif
        call s:render(s:current_root)
        execute l:lnum
    else
        call s:open_file_in_edit_win(l:item.path, a:cmd)
    endif
endfunction

function! wplus#explorer#reveal(...) abort
    let l:file = a:0 > 0 ? a:1 : expand('%:p')
    if empty(l:file) | return | endif
    let l:norm_file = resolve(s:normalize_dir(l:file))
    
    let l:root = wplus#root#find_root()
    if empty(l:root) | let l:root = getcwd() | endif
    let l:root = resolve(s:normalize_dir(l:root))

    let l:parent = resolve(fnamemodify(l:norm_file, ':h'))
    while l:parent !=# l:root && len(l:parent) >= len(l:root)
        let s:expanded[l:parent] = 1
        let l:parent = resolve(fnamemodify(l:parent, ':h'))
    endwhile

    let l:winid = bufwinid(s:explorer_buf)
    if l:winid == -1
        call s:open_explorer(l:root)
    else
        call win_gotoid(l:winid)
        call s:render(l:root)
    endif

    for l:i in range(len(s:tree_data))
        if resolve(s:normalize_dir(s:tree_data[l:i].path)) ==# l:norm_file
            execute (l:i + 2)
            normal! zz
            return
        endif
    endfor
endfunction

function! s:create_entry(parent, name) abort
    if empty(a:name) | return 0 | endif
    if a:name =~# '^/' || a:name =~# '^\a:\\' || a:name =~# '\.\.'
        call wplus#util#warn_msg('explorer', 'path must stay inside the project root')
        return 0
    endif
    let l:full_path = a:parent . '/' . a:name
    if !s:inside_root(l:full_path)
        call wplus#util#warn_msg('explorer', 'path must stay inside the project root')
        return 0
    endif
    if filereadable(l:full_path) || isdirectory(l:full_path)
        call wplus#util#warn_msg('explorer', 'already exists: ' . a:name)
        return 0
    endif
    if a:name =~# '/$'
        call mkdir(l:full_path, 'p')
    else
        let l:dir = fnamemodify(l:full_path, ':h')
        if !isdirectory(l:dir)
            call mkdir(l:dir, 'p')
        endif
        if writefile([], l:full_path) != 0
            call wplus#util#error_msg('explorer', 'Failed to create: ' . a:name)
            return 0
        endif
    endif
    return 1
endfunction

function! s:dir_is_nonempty(path) abort
    try
        return !empty(readdir(a:path))
    catch
        return 1
    endtry
endfunction

function! s:on_add() abort
    let l:lnum = line('.')
    let l:item = s:item_at(l:lnum)
    let l:parent = (l:lnum == 1 || empty(l:item)) ? s:current_root : l:item.path
    if !isdirectory(l:parent) | let l:parent = fnamemodify(l:parent, ':h') | endif
    
    let l:name = input('New file/dir: ')
    if !s:create_entry(l:parent, l:name)
        return
    endif
    call s:invalidate_cache(l:parent)
    call s:refresh()
endfunction

function! s:on_delete() abort
    let l:lnum = line('.')
    if l:lnum == 1 | return | endif
    let l:item = s:item_at(l:lnum)
    if empty(l:item) | return | endif

    " A non-empty directory is deleted recursively and is not recoverable, so it
    " takes more than a keypress: the name has to be typed. Plain files and empty
    " directories keep the yes/no prompt, but defaulting to No.
    let l:recursive = l:item.is_dir && s:dir_is_nonempty(l:item.path)
    if l:recursive
        let l:answer = input(printf('Recursively delete "%s" and everything in it? Type the name to confirm: ', l:item.name))
        if l:answer !=# l:item.name
            call wplus#util#info_msg('explorer', 'Delete cancelled')
            return
        endif
    elseif confirm('Delete ' . l:item.name . '?', "&No\n&Yes", 1) != 2
        return
    endif

    if delete(l:item.path, l:item.is_dir ? 'rf' : '') != 0
        call wplus#util#error_msg('explorer', 'Failed to delete ' . l:item.name)
        return
    endif
    call s:invalidate_cache(fnamemodify(l:item.path, ':h'))
    call s:refresh()
endfunction

function! s:on_rename() abort
    let l:lnum = line('.')
    if l:lnum == 1 | return | endif
    let l:item = s:item_at(l:lnum)
    if empty(l:item) | return | endif
    let l:new_name = input('Rename to: ', l:item.name)
    if empty(l:new_name) || l:new_name == l:item.name | return | endif
    if l:new_name =~# '^/' || l:new_name =~# '^\a:\\' || l:new_name =~# '\.\.'
        call wplus#util#warn_msg('explorer', 'path must stay inside the project root')
        return
    endif
    let l:destination = fnamemodify(l:item.path, ':h') . '/' . l:new_name
    if !s:inside_root(l:destination)
        call wplus#util#warn_msg('explorer', 'path must stay inside the project root')
        return
    endif
    if rename(l:item.path, l:destination) != 0
        call wplus#util#error_msg('explorer', 'Failed to rename ' . l:item.name)
        return
    endif
    call s:invalidate_cache(fnamemodify(l:item.path, ':h'))
    call s:refresh()
endfunction

function! s:on_filter() abort
    let l:q = input('Explorer filter: ', s:filter)
    let s:filter = trim(l:q)
    call s:render(s:current_root)
endfunction

function! s:clear_filter() abort
    if empty(s:filter)
        return
    endif
    let s:filter = ''
    call s:render(s:current_root)
endfunction

function! s:refresh() abort
    call s:invalidate_cache(s:current_root)
    call s:render(s:current_root)
    call wplus#explorer#meta#refresh_git(s:current_root, function('s:on_git_refreshed'))
endfunction

function! wplus#explorer#_test_create_entry(parent, name) abort
    return s:create_entry(a:parent, a:name)
endfunction

function! wplus#explorer#_test_dir_is_nonempty(path) abort
    return s:dir_is_nonempty(a:path)
endfunction

function! wplus#explorer#_test_set_filter(query) abort
    let s:filter = a:query
    if bufwinid(s:explorer_buf) != -1
        let l:cur = win_getid()
        call win_gotoid(bufwinid(s:explorer_buf))
        call s:render(s:current_root)
        if l:cur != bufwinid(s:explorer_buf) && win_id2win(l:cur) > 0
            call win_gotoid(l:cur)
        endif
    endif
endfunction

function! wplus#explorer#_test_set_git_map(map) abort
    let s:git_map = wplus#explorer#meta#normalize_map(a:map)
    if bufwinid(s:explorer_buf) != -1
        let l:cur = win_getid()
        call win_gotoid(bufwinid(s:explorer_buf))
        call s:render(s:current_root)
        if l:cur != bufwinid(s:explorer_buf) && win_id2win(l:cur) > 0
            call win_gotoid(l:cur)
        endif
    endif
endfunction

function! wplus#explorer#setup() abort
    command! WexplorerToggle call wplus#explorer#toggle()
    command! WexplorerFind   call wplus#explorer#reveal()
    nnoremap <silent> <leader>e :WexplorerToggle<CR>

    augroup WplusExplorer
        autocmd!
        autocmd SessionLoadPost * call s:on_session_load()
    augroup END
endfunction
