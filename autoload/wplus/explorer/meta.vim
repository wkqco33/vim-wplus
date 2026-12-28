" wplus/explorer/meta.vim — Git status and LSP diagnostics rollup for Explorer

if exists('g:autoloaded_wplus_explorer_meta') | finish | endif
let g:autoloaded_wplus_explorer_meta = 1

let s:GIT_PRIO = {'D': 4, 'M': 3, 'A': 2, '?': 1}
let s:DIAG_PRIO = {'E': 2, 'W': 1}
let s:git_job = v:null
let s:git_request_id = 0

function! s:unquote_git_path(path) abort
    if strlen(a:path) < 2 || a:path[0] !=# '"' || a:path[-1:] !=# '"'
        return a:path
    endif
    let l:path = a:path[1:-2]
    let l:out = ''
    let l:i = 0
    let l:n = strlen(l:path)
    while l:i < l:n
        let l:c = l:path[l:i]
        if l:c ==# "\\" && l:i + 1 < l:n
            let l:next = l:path[l:i + 1]
            if l:next ==# "\\" || l:next ==# '"' || l:next ==# 't'
                \ || l:next ==# 'n' || l:next ==# 'r'
                let l:out .= l:next ==# 't' ? "\t" : l:next ==# 'n' ? "\n" : l:next ==# 'r' ? "\r" : l:next
                let l:i += 2
                continue
            endif
        endif
        let l:out .= l:c
        let l:i += 1
    endwhile
    return l:out
endfunction

function! s:norm(path) abort
    let l:p = simplify(fnamemodify(a:path, ':p'))
    return l:p ==# '/' ? l:p : substitute(l:p, '\m/\+$', '', '')
endfunction

function! s:set_max_badge(map, key, val, prio_table) abort
    let l:cur = get(a:map, a:key, '')
    if empty(l:cur) || get(a:prio_table, a:val, 0) > get(a:prio_table, l:cur, 0)
        let a:map[a:key] = a:val
    endif
endfunction

function! s:rollup_ancestors(map, path, root, val, prio_table) abort
    let l:curr = fnamemodify(a:path, ':h')
    while !empty(l:curr) && l:curr !=# a:root && len(l:curr) > len(a:root)
        call s:set_max_badge(a:map, l:curr, a:val, a:prio_table)
        let l:next = fnamemodify(l:curr, ':h')
        if l:next ==# l:curr | break | endif
        let l:curr = l:next
    endwhile
endfunction

function! s:git_code(xy) abort
    if a:xy ==# '??'
        return '?'
    endif
    let l:x = a:xy[0]
    let l:y = strlen(a:xy) > 1 ? a:xy[1] : ' '
    if l:x ==# 'D' || l:y ==# 'D'
        return 'D'
    elseif l:x ==# 'M' || l:y ==# 'M' || l:x ==# 'R' || l:x ==# 'C' || l:x ==# 'U' || l:y ==# 'U'
        return 'M'
    elseif l:x ==# 'A'
        return 'A'
    endif
    return ''
endfunction

function! wplus#explorer#meta#normalize_map(map) abort
    if type(a:map) != v:t_dict || empty(a:map)
        return {}
    endif
    let l:out = {}
    for [l:key, l:val] in items(a:map)
        if empty(l:key) || empty(l:val)
            continue
        endif
        call s:set_max_badge(l:out, l:key, l:val, s:GIT_PRIO)
        let l:norm_key = s:norm(l:key)
        call s:set_max_badge(l:out, l:norm_key, l:val, s:GIT_PRIO)
        let l:res_key = resolve(l:norm_key)
        if !empty(l:res_key)
            call s:set_max_badge(l:out, l:res_key, l:val, s:GIT_PRIO)
        endif
    endfor
    return l:out
endfunction

function! wplus#explorer#meta#parse_git_status(root, lines) abort
    let l:root = substitute(a:root, '\m/\+$', '', '')
    let l:map = {}
    for l:line in a:lines
        if strlen(l:line) < 4
            continue
        endif
        let l:xy = strpart(l:line, 0, 2)
        let l:code = s:git_code(l:xy)
        if empty(l:code)
            continue
        endif
        let l:rel = strpart(l:line, 3)
        if stridx(l:rel, ' -> ') >= 0
            let l:rel = substitute(l:rel, '\m^.* -> ', '', '')
        endif
        let l:rel = s:unquote_git_path(l:rel)
        let l:rel = substitute(l:rel, '\m/\+$', '', '')
        let l:full = l:root . '/' . l:rel
        call s:set_max_badge(l:map, l:full, l:code, s:GIT_PRIO)
        call s:rollup_ancestors(l:map, l:full, l:root, l:code, s:GIT_PRIO)
    endfor
    return wplus#explorer#meta#normalize_map(l:map)
endfunction

function! wplus#explorer#meta#refresh_git(root, on_done) abort
    let s:git_request_id += 1
    let l:request_id = s:git_request_id
    if type(s:git_job) == v:t_job
        silent! call job_stop(s:git_job, 'kill')
        let s:git_job = v:null
    endif
    if empty(a:root) || !executable('git') || !has('job')
        call a:on_done({})
        return
    endif
    let l:git_root = wplus#util#find_git_root(a:root)
    if empty(l:git_root)
        call a:on_done({})
        return
    endif
    let l:lines = []
    let l:job = job_start(['git', '-c', 'core.quotePath=false', '-C', l:git_root, 'status', '--porcelain=v1', '-uall'], {
        \ 'out_cb': {_, msg -> add(l:lines, msg)},
        \ 'close_cb': {_ -> s:on_git_close(l:request_id, l:git_root, l:lines, a:on_done)},
        \ 'err_cb': {_ch, _msg -> 0},
        \ })
    if type(l:job) == v:t_job
        let s:git_job = l:job
    else
        call a:on_done({})
    endif
endfunction

function! s:on_git_close(request_id, git_root, lines, on_done) abort
    if a:request_id !=# s:git_request_id
        return
    endif
    let s:git_job = v:null
    try
        let l:map = wplus#explorer#meta#parse_git_status(a:git_root, a:lines)
        call a:on_done(l:map)
    catch
        call wplus#util#log_exception('explorer', 'git status handler failed', v:exception)
        call a:on_done({})
    endtry
endfunction

function! wplus#explorer#meta#collect_diag_map(root) abort
    if empty(a:root)
        return {}
    endif
    let l:root = resolve(s:norm(a:root))
    let l:map = {}
    for l:info in getbufinfo({'bufloaded': 1})
        if empty(l:info.name)
            continue
        endif
        let l:counts = getbufvar(l:info.bufnr, 'wplus_lsp_diag_counts', {})
        if type(l:counts) != v:t_dict || empty(l:counts)
            continue
        endif
        let l:code = get(l:counts, 'error', 0) > 0 ? 'E' : (get(l:counts, 'warn', 0) > 0 ? 'W' : '')
        if empty(l:code)
            continue
        endif
        let l:full = resolve(s:norm(l:info.name))
        if strpart(l:full, 0, strlen(l:root) + 1) !=# l:root . '/' && l:full !=# l:root
            continue
        endif
        call s:set_max_badge(l:map, l:full, l:code, s:DIAG_PRIO)
        call s:rollup_ancestors(l:map, l:full, l:root, l:code, s:DIAG_PRIO)
    endfor
    return l:map
endfunction

function! s:lookup_badge(map, path) abort
    if empty(a:map) || empty(a:path)
        return ''
    endif
    if has_key(a:map, a:path)
        return a:map[a:path]
    endif
    let l:res = resolve(s:norm(a:path))
    return get(a:map, l:res, '')
endfunction

function! wplus#explorer#meta#format_badge(path, git_map, diag_map) abort
    let l:parts = []
    let l:g = s:lookup_badge(a:git_map, a:path)
    let l:d = s:lookup_badge(a:diag_map, a:path)
    if !empty(l:g) | call add(l:parts, l:g) | endif
    if !empty(l:d) | call add(l:parts, l:d) | endif
    return empty(l:parts) ? '' : ' [' . join(l:parts, ' ') . ']'
endfunction

function! wplus#explorer#meta#_test_set_request_id(id) abort
    let s:git_request_id = a:id
endfunction

function! wplus#explorer#meta#_test_on_git_close(request_id, git_root, lines, on_done) abort
    call s:on_git_close(a:request_id, a:git_root, a:lines, a:on_done)
endfunction
