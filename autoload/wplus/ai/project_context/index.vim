" wplus/ai/project_context/index.vim — Lazily built repository symbol index

if exists('g:autoloaded_wplus_ai_project_context_index') | finish | endif
let g:autoloaded_wplus_ai_project_context_index = 1

let s:INDEX_VERSION = 1
let s:MAX_FILE_BYTES = 65536
let s:MAX_SYMBOLS_PER_FILE = 60
let s:MAX_IMPORTS_PER_FILE = 6
let s:MAX_TOKEN_ENTRIES = 400
let s:CHUNK_FILES = 20

let s:memory = {}   " root -> {'index': dict, 'ts': localtime()}
let s:builds = {}   " root -> build state dict
let s:pending = {}  " root -> 1 while the start timer is queued

function! s:list_files(root) abort
    let l:out = []
    if executable('git') && (isdirectory(a:root . '/.git') || filereadable(a:root . '/.git'))
        try
            let l:lines = systemlist(['git', '-C', a:root, 'ls-files', '--cached', '--others', '--exclude-standard'])
        catch
            let l:lines = []
        endtry
        if !v:shell_error && !empty(l:lines)
            call extend(l:out, l:lines)
        endif
    endif
    if empty(l:out) && executable('rg')
        try
            let l:lines = systemlist(['rg', '--files', '--hidden', '--glob', '!.git', '--glob', '!.git/**', a:root])
        catch
            let l:lines = []
        endtry
        if !v:shell_error
            let l:prefix = substitute(a:root, '\m/\+$', '', '') . '/'
            for l:line in l:lines
                if strpart(l:line, 0, strlen(l:prefix)) ==# l:prefix
                    call add(l:out, strpart(l:line, strlen(l:prefix)))
                else
                    call add(l:out, l:line)
                endif
            endfor
        endif
    endif
    if empty(l:out)
        let l:prefix = substitute(a:root, '\m/\+$', '', '') . '/'
        for l:full in globpath(a:root, '**/*', 1, 1)
            if isdirectory(l:full)
                continue
            endif
            if strpart(l:full, 0, strlen(l:prefix)) ==# l:prefix
                call add(l:out, strpart(l:full, strlen(l:prefix)))
            endif
        endfor
    endif
    return l:out
endfunction

function! s:norm_root(root) abort
    if empty(a:root)
        return ''
    endif
    return substitute(resolve(fnamemodify(a:root, ':p')), '\m/\+$', '', '')
endfunction

function! s:cache_dir() abort
    let l:base = !empty($XDG_CACHE_HOME) ? $XDG_CACHE_HOME : expand('~/.cache')
    return l:base . '/wplus'
endfunction

function! s:cache_path(root) abort
    return s:cache_dir() . '/ai_index_' . sha256(s:norm_root(a:root)) . '.json'
endfunction

function! wplus#ai#project_context#index#cache_path(root) abort
    return s:cache_path(a:root)
endfunction

function! s:load_disk(root) abort
    let l:path = s:cache_path(a:root)
    if !filereadable(l:path)
        return {}
    endif
    try
        let l:data = json_decode(join(readfile(l:path), "\n"))
    catch
        return {}
    endtry
    if type(l:data) != v:t_dict || get(l:data, 'version', 0) != s:INDEX_VERSION
        return {}
    endif
    return l:data
endfunction

function! s:save_disk(root, index) abort
    if !get(g:, 'wplus_ai_suggest_index_cache', 1)
        return
    endif
    let l:path = s:cache_path(a:root)
    try
        call mkdir(fnamemodify(l:path, ':h'), 'p')
        call writefile([json_encode(a:index)], l:path)
    catch
        call wplus#log#log('debug', 'ai', 'index cache write failed: ' . v:exception)
    endtry
endfunction

function! s:current_index(root) abort
    if has_key(s:memory, a:root)
        return s:memory[a:root].index
    endif
    let l:disk = s:load_disk(a:root)
    if !empty(l:disk)
        let s:memory[a:root] = {'index': l:disk, 'ts': localtime()}
    endif
    return l:disk
endfunction

function! s:prune_memory() abort
    if len(s:memory) <= 4
        return
    endif
    let l:oldest = ''
    let l:oldest_ts = 0
    for [l:root, l:entry] in items(s:memory)
        if l:oldest ==# '' || l:entry.ts < l:oldest_ts
            let l:oldest = l:root
            let l:oldest_ts = l:entry.ts
        endif
    endfor
    if !empty(l:oldest) && !has_key(s:builds, l:oldest)
        call remove(s:memory, l:oldest)
    endif
endfunction

function! s:begin_build(root) abort
    call wplus#ai#project_context#vcs#refresh(a:root)
    let l:old = s:current_index(a:root)
    let l:old_files = get(l:old, 'files', {})
    let l:max_files = max([1, get(g:, 'wplus_ai_suggest_index_max_files', 2000)])
    let l:candidates = []
    let l:seen = {}
    for l:raw in s:list_files(a:root)
        let l:rel = substitute(l:raw, '\m^\./', '', '')
        let l:rel = substitute(l:rel, '\m\\', '/', 'g')
        if empty(l:rel) || has_key(l:seen, l:rel) || l:rel =~# '\m^\.git/'
            continue
        endif
        if empty(wplus#ai#project_context#imports#detect_ft(l:rel))
            continue
        endif
        let l:seen[l:rel] = 1
        call add(l:candidates, l:rel)
    endfor
    call sort(l:candidates)
    let l:truncated = len(l:candidates) > l:max_files
    let l:candidates = l:candidates[:l:max_files - 1]

    let l:files = {}
    let l:queue = []
    for l:rel in l:candidates
        let l:full = a:root . '/' . l:rel
        if !wplus#ai#project_context#imports#path_within_dir(l:full, a:root)
            continue
        endif
        if wplus#ai#security#is_sensitive_file(l:full) || !filereadable(l:full)
            continue
        endif
        let l:size = getfsize(l:full)
        if l:size <= 0 || l:size > s:MAX_FILE_BYTES
            continue
        endif
        let l:mtime = getftime(l:full)
        let l:buf = bufnr(l:full)
        let l:tick = (l:buf > 0 && bufloaded(l:buf)) ? getbufvar(l:buf, 'changedtick', 0) : -1
        let l:prev = get(l:old_files, l:rel, {})
        if !empty(l:prev) && get(l:prev, 'mtime', -1) == l:mtime
            \ && get(l:prev, 'size', -1) == l:size
            \ && get(l:prev, 'tick', -1) == l:tick
            let l:files[l:rel] = l:prev
            continue
        endif
        let l:files[l:rel] = {
            \ 'ft': wplus#ai#project_context#imports#detect_ft(l:rel),
            \ 'mtime': l:mtime,
            \ 'size': l:size,
            \ 'tick': l:tick,
            \ 'symbols': [],
            \ 'imports': [],
            \ }
        call add(l:queue, l:rel)
    endfor
    return {'root': a:root, 'files': l:files, 'queue': l:queue, 'truncated': l:truncated}
endfunction

function! s:process_file(state, rel) abort
    let l:full = a:state.root . '/' . a:rel
    let l:entry = a:state.files[a:rel]
    let l:lines = wplus#ai#project_context#imports#read_lines(l:full, 200)
    if empty(l:lines)
        return
    endif
    let l:entry.symbols = wplus#ai#project_context#symbols#extract_entries(l:lines, l:entry.ft, s:MAX_SYMBOLS_PER_FILE)
    let l:specs = wplus#ai#project_context#imports#parse_specs(l:entry.ft, l:lines[:79])
    let l:imports = []
    for l:spec in l:specs
        let l:dir = fnamemodify(l:full, ':h')
        for l:cand in wplus#ai#project_context#imports#resolve_spec(l:entry.ft, l:spec, l:dir, a:state.root, a:state.root)
            let l:rel = wplus#ai#project_context#imports#root_rel(l:cand, a:state.root)
            if empty(l:rel) || l:rel ==# a:rel || index(l:imports, l:rel) >= 0
                continue
            endif
            call add(l:imports, l:rel)
            if len(l:imports) >= s:MAX_IMPORTS_PER_FILE
                break
            endif
        endfor
        if len(l:imports) >= s:MAX_IMPORTS_PER_FILE
            break
        endif
    endfor
    let l:entry.imports = l:imports
endfunction

function! s:process_queue(state, max_files) abort
    let l:count = 0
    while !empty(a:state.queue) && l:count < a:max_files
        let l:rel = remove(a:state.queue, 0)
        try
            call s:process_file(a:state, l:rel)
        catch
            call wplus#log#log('debug', 'ai', 'index symbol scan failed: ' . v:exception)
        endtry
        let l:count += 1
    endwhile
endfunction

function! s:finalize(state) abort
    let l:token_index = {}
    let l:token_df = {}
    let l:symbol_count = 0
    for [l:rel, l:entry] in items(a:state.files)
        for l:sym in get(l:entry, 'symbols', [])
            let l:symbol_count += 1
            let l:name = get(l:sym, 'name', '')
            if empty(l:name)
                continue
            endif
            for l:tok in wplus#ai#project_context#similarity#split_words(l:name)
                if wplus#ai#project_context#similarity#is_stopword(l:tok)
                    continue
                endif
                if !has_key(l:token_index, l:tok)
                    let l:token_index[l:tok] = []
                endif
                if len(l:token_index[l:tok]) < s:MAX_TOKEN_ENTRIES
                    call add(l:token_index[l:tok], [l:rel, l:sym.lnum, l:name, get(l:sym, 'kind', '')])
                endif
                let l:token_df[l:tok] = get(l:token_df, l:tok, 0) + 1
            endfor
        endfor
    endfor
    let l:index = {
        \ 'version': s:INDEX_VERSION,
        \ 'root': a:state.root,
        \ 'built_at': localtime(),
        \ 'truncated': get(a:state, 'truncated', 0),
        \ 'files': a:state.files,
        \ 'symbol_count': l:symbol_count,
        \ 'token_df': l:token_df,
        \ 'token_index': l:token_index,
        \ }
    let s:memory[a:state.root] = {'index': l:index, 'ts': localtime()}
    call s:prune_memory()
    call s:save_disk(a:state.root, l:index)
    return l:index
endfunction

function! s:on_build_timer(root, timer) abort
    let l:state = get(s:builds, a:root, {})
    if empty(l:state)
        return
    endif
    call s:process_queue(l:state, s:CHUNK_FILES)
    if empty(l:state.queue)
        call remove(s:builds, a:root)
        call s:finalize(l:state)
    else
        let l:state.timer = timer_start(10, function('s:on_build_timer', [a:root]))
    endif
endfunction

function! s:on_start_timer(root, timer) abort
    if has_key(s:pending, a:root)
        call remove(s:pending, a:root)
    endif
    if has_key(s:builds, a:root)
        return
    endif
    let l:state = s:begin_build(a:root)
    let s:builds[a:root] = l:state
    if empty(l:state.queue)
        call remove(s:builds, a:root)
        call s:finalize(l:state)
    else
        let l:state.timer = timer_start(0, function('s:on_build_timer', [a:root]))
    endif
endfunction

" Schedule a background refresh when missing or stale. Never blocks the
" insert-mode request path: file listing and scanning happen on timers.
function! wplus#ai#project_context#index#maybe_refresh(root) abort
    if !get(g:, 'wplus_ai_suggest_repo_index', 1)
        return
    endif
    let l:root = s:norm_root(a:root)
    if empty(l:root)
        return
    endif
    if has_key(s:builds, l:root) || has_key(s:pending, l:root)
        return
    endif
    " Only the in-memory index is consulted here; disk cache loading and
    " repository scanning happen in the background timer.
    let l:idx = has_key(s:memory, l:root) ? s:memory[l:root].index : {}
    let l:ttl = get(g:, 'wplus_ai_suggest_index_ttl', 60)
    if !empty(l:idx) && (localtime() - get(l:idx, 'built_at', 0)) < l:ttl
        return
    endif
    let s:pending[l:root] = timer_start(0, function('s:on_start_timer', [l:root]))
endfunction

" Read-only in-memory lookup. Returns {} when no index has been built yet;
" never reads the disk cache so the insert-mode request path stays fast.
function! wplus#ai#project_context#index#get(root) abort
    if !get(g:, 'wplus_ai_suggest_repo_index', 1)
        return {}
    endif
    let l:root = s:norm_root(a:root)
    if empty(l:root) || !has_key(s:memory, l:root)
        return {}
    endif
    let s:memory[l:root].ts = localtime()
    return s:memory[l:root].index
endfunction

" Synchronous build for tests and explicit refresh callers.
function! wplus#ai#project_context#index#refresh_now(root) abort
    let l:root = s:norm_root(a:root)
    if empty(l:root)
        return {}
    endif
    if has_key(s:builds, l:root)
        let l:existing = s:builds[l:root]
        let l:timer = get(l:existing, 'timer', -1)
        if type(l:timer) == v:t_number && l:timer >= 0
            call timer_stop(l:timer)
        endif
        call remove(s:builds, l:root)
    endif
    if has_key(s:pending, l:root)
        let l:ptimer = s:pending[l:root]
        if type(l:ptimer) == v:t_number && l:ptimer >= 0
            call timer_stop(l:ptimer)
        endif
        call remove(s:pending, l:root)
    endif
    let l:state = s:begin_build(l:root)
    call s:process_queue(l:state, len(l:state.queue))
    return s:finalize(l:state)
endfunction

function! wplus#ai#project_context#index#is_building(root) abort
    let l:root = s:norm_root(a:root)
    return !empty(l:root) && (has_key(s:builds, l:root) || has_key(s:pending, l:root))
endfunction

function! wplus#ai#project_context#index#invalidate(...) abort
    let l:root = s:norm_root(a:0 >= 1 ? a:1 : '')
    let l:path = a:0 >= 2 ? a:2 : ''
    for l:entry in values(s:memory)
        let l:entry.index.built_at = 0
        if !empty(l:path) && has_key(l:entry.index, 'files')
            let l:rel = wplus#ai#project_context#imports#root_rel(l:path, l:entry.index.root)
            if !empty(l:rel) && has_key(l:entry.index.files, l:rel)
                call remove(l:entry.index.files, l:rel)
            endif
        endif
    endfor
    call wplus#ai#project_context#vcs#reset()
    let l:roots = {}
    if !empty(l:root)
        let l:roots[l:root] = 1
    endif
    for l:r in keys(s:memory)
        let l:roots[l:r] = 1
    endfor
    for l:r in keys(l:roots)
        call wplus#ai#project_context#index#maybe_refresh(l:r)
    endfor
endfunction

function! wplus#ai#project_context#index#reset() abort
    let s:memory = {}
    for l:state in values(s:builds)
        let l:timer = get(l:state, 'timer', -1)
        if type(l:timer) == v:t_number && l:timer >= 0
            call timer_stop(l:timer)
        endif
    endfor
    for l:ptimer in values(s:pending)
        if type(l:ptimer) == v:t_number && l:ptimer >= 0
            call timer_stop(l:ptimer)
        endif
    endfor
    let s:builds = {}
    let s:pending = {}
endfunction
