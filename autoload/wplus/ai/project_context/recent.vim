" wplus/ai/project_context/recent.vim — Buffer snapshots and recent edit history

if exists('g:autoloaded_wplus_ai_project_context_recent') | finish | endif
let g:autoloaded_wplus_ai_project_context_recent = 1

let s:buf_snapshots = {}
let s:recent_edits = []

function! wplus#ai#project_context#recent#reset() abort
    let s:buf_snapshots = {}
    let s:recent_edits = []
endfunction

function! wplus#ai#project_context#recent#invalidate(bufnr) abort
    if a:bufnr <= 0
        let s:buf_snapshots = {}
    elseif has_key(s:buf_snapshots, a:bufnr)
        call remove(s:buf_snapshots, a:bufnr)
    endif
endfunction

function! wplus#ai#project_context#recent#buffer_too_large(bufnr) abort
    return len(getbufline(a:bufnr, 1, 2001)) > 2000
endfunction

function! wplus#ai#project_context#recent#snapshot_buffer(...) abort
    let l:bufnr = a:0 >= 1 ? a:1 : bufnr('%')
    if !bufloaded(l:bufnr) || getbufvar(l:bufnr, '&buftype') !=# '' || getbufvar(l:bufnr, 'wplus_largefile', 0)
        return
    endif
    let l:path = fnamemodify(bufname(l:bufnr), ':p')
    if empty(l:path) || wplus#ai#security#is_sensitive_file(l:path)
        return
    endif
    if wplus#ai#project_context#recent#buffer_too_large(l:bufnr)
        return
    endif
    let s:buf_snapshots[l:bufnr] = {
        \ 'tick': getbufvar(l:bufnr, 'changedtick', 0),
        \ 'lines': getbufline(l:bufnr, 1, '$'),
        \ }
endfunction

function! wplus#ai#project_context#recent#push_recent_edit(bufnr, path, lnum, before, after) abort
    if empty(a:path) || (empty(a:before) && empty(a:after))
        return
    endif
    if wplus#ai#security#is_sensitive_source(a:path, a:before . "\n" . a:after)
        return
    endif
    let l:entry = {
        \ 'bufnr': a:bufnr,
        \ 'path': a:path,
        \ 'lnum': a:lnum,
        \ 'before': wplus#ai#project_context#similarity#fit_budget(a:before, 200),
        \ 'after': wplus#ai#project_context#similarity#fit_budget(a:after, 200),
        \ 'ts': localtime(),
        \ }
    call filter(s:recent_edits, {_, v -> !(v.bufnr == a:bufnr && abs(v.lnum - a:lnum) <= 10)})
    call insert(s:recent_edits, l:entry, 0)
    if len(s:recent_edits) > 3
        let s:recent_edits = s:recent_edits[:2]
    endif
endfunction

function! wplus#ai#project_context#recent#record_edit(...) abort
    let l:bufnr = a:0 >= 1 ? a:1 : bufnr('%')
    if !bufloaded(l:bufnr) || getbufvar(l:bufnr, '&buftype') !=# '' || getbufvar(l:bufnr, 'wplus_largefile', 0)
        return
    endif
    let l:path = fnamemodify(bufname(l:bufnr), ':p')
    if empty(l:path) || wplus#ai#security#is_sensitive_file(l:path)
        return
    endif
    let l:tick = getbufvar(l:bufnr, 'changedtick', 0)
    if !has_key(s:buf_snapshots, l:bufnr)
        call wplus#ai#project_context#recent#snapshot_buffer(l:bufnr)
        return
    endif
    let l:prev = s:buf_snapshots[l:bufnr]
    if l:prev.tick == l:tick || wplus#ai#project_context#recent#buffer_too_large(l:bufnr)
        return
    endif
    let l:old = l:prev.lines
    let l:new = getbufline(l:bufnr, 1, '$')
    let l:s = 0
    let l:min_len = min([len(l:old), len(l:new)])
    while l:s < l:min_len && l:old[l:s] ==# l:new[l:s]
        let l:s += 1
    endwhile
    if l:s == len(l:old) && l:s == len(l:new)
        let s:buf_snapshots[l:bufnr] = {'tick': l:tick, 'lines': l:new}
        return
    endif
    let l:oe = len(l:old) - 1
    let l:ne = len(l:new) - 1
    while l:oe >= l:s && l:ne >= l:s && l:old[l:oe] ==# l:new[l:ne]
        let l:oe -= 1
        let l:ne -= 1
    endwhile
    let l:before = l:oe >= l:s ? join(l:old[l:s : min([l:oe, l:s + 3])], "\n") : ''
    let l:after = l:ne >= l:s ? join(l:new[l:s : min([l:ne, l:s + 5])], "\n") : ''
    call wplus#ai#project_context#recent#push_recent_edit(l:bufnr, l:path, l:s + 1, l:before, l:after)
    let s:buf_snapshots[l:bufnr] = {'tick': l:tick, 'lines': l:new}
endfunction

function! wplus#ai#project_context#recent#recent_paths() abort
    let l:out = {}
    for l:entry in s:recent_edits
        if !empty(get(l:entry, 'path', ''))
            let l:out[fnamemodify(l:entry.path, ':p')] = 1
        endif
    endfor
    return l:out
endfunction

function! wplus#ai#project_context#recent#get_recent_edits(exclude_bufnr, exclude_line, max_chars) abort
    if a:max_chars <= 0 || empty(s:recent_edits)
        return ''
    endif
    let l:parts = []
    let l:remaining = a:max_chars
    for l:e in s:recent_edits
        if l:remaining < 40
            break
        endif
        if l:e.bufnr == a:exclude_bufnr && abs(l:e.lnum - a:exclude_line) <= 15
            continue
        endif
        if wplus#ai#security#is_sensitive_source(l:e.path, l:e.before . "\n" . l:e.after)
            continue
        endif
        let l:rel = wplus#ai#context#get_relative_path(l:e.path)
        let l:block = l:rel . ':' . l:e.lnum
        if !empty(l:e.before)
            let l:block .= "\n- " . substitute(l:e.before, "\\m\n", "\n- ", 'g')
        endif
        if !empty(l:e.after)
            let l:block .= "\n+ " . substitute(l:e.after, "\\m\n", "\n+ ", 'g')
        endif
        let l:fitted = wplus#ai#project_context#similarity#fit_budget(l:block, l:remaining)
        if empty(l:fitted)
            break
        endif
        call add(l:parts, l:fitted)
        let l:remaining -= strlen(l:fitted) + 1
    endfor
    return join(l:parts, "\n")
endfunction
