" wplus/ai/project_context.vim — Project-aware context for Ghost Text

if exists('g:autoloaded_wplus_ai_project_context') | finish | endif
let g:autoloaded_wplus_ai_project_context = 1

let s:MAX_FILE_BYTES = 65536
let s:STOPWORDS = {
    \ 'if': 1, 'else': 1, 'elif': 1, 'for': 1, 'while': 1, 'do': 1,
    \ 'switch': 1, 'case': 1, 'break': 1, 'continue': 1, 'return': 1,
    \ 'def': 1, 'func': 1, 'function': 1, 'fun': 1, 'fn': 1, 'sub': 1,
    \ 'class': 1, 'struct': 1, 'interface': 1, 'enum': 1, 'trait': 1, 'type': 1,
    \ 'var': 1, 'const': 1, 'let': 1, 'local': 1, 'public': 1, 'private': 1,
    \ 'import': 1, 'from': 1, 'package': 1, 'using': 1, 'include': 1,
    \ 'void': 1, 'int': 1, 'str': 1, 'string': 1, 'bool': 1, 'float': 1,
    \ 'true': 1, 'false': 1, 'null': 1, 'none': 1, 'nil': 1,
    \ 'self': 1, 'this': 1, 'pass': 1, 'end': 1, 'endif': 1, 'endfor': 1,
    \ 'endfunction': 1, 'abort': 1, 'call': 1,
    \ }

let s:file_sig_cache = {}
let s:buf_snapshots = {}
let s:recent_edits = []

function! wplus#ai#project_context#invalidate(...) abort
    let l:bufnr = a:0 >= 1 ? a:1 : 0
    if l:bufnr <= 0
        let s:file_sig_cache = {}
        let s:buf_snapshots = {}
    else
        if has_key(s:buf_snapshots, l:bufnr)
            call remove(s:buf_snapshots, l:bufnr)
        endif
        let l:name = bufname(l:bufnr)
        if !empty(l:name)
            let l:full = fnamemodify(l:name, ':p')
            if has_key(s:file_sig_cache, l:full)
                call remove(s:file_sig_cache, l:full)
            endif
        endif
    endif
endfunction

function! s:fit_budget(text, max_chars) abort
    if a:max_chars <= 0 || empty(a:text)
        return ''
    endif
    if strlen(a:text) <= a:max_chars
        return a:text
    endif
    let l:cut = strpart(a:text, 0, a:max_chars)
    let l:nl = strridx(l:cut, "\n")
    if l:nl > a:max_chars / 2
        return strpart(l:cut, 0, l:nl)
    endif
    return l:cut
endfunction

function! s:path_within_dir(path, dir) abort
    if empty(a:path) || empty(a:dir)
        return 0
    endif
    let l:p = resolve(fnamemodify(a:path, ':p'))
    let l:d = substitute(resolve(fnamemodify(a:dir, ':p')), '/\+$', '', '') . '/'
    return strpart(l:p, 0, strlen(l:d)) ==# l:d
endfunction

function! s:read_safe_lines(path, max_lines) abort
    if empty(a:path) || wplus#ai#security#is_sensitive_file(a:path)
        return []
    endif
    let l:full = fnamemodify(a:path, ':p')
    let l:buf = bufnr(l:full)
    if l:buf > 0 && bufloaded(l:buf)
        if getbufvar(l:buf, 'wplus_largefile', 0)
            return []
        endif
        let l:lines = getbufline(l:buf, 1, a:max_lines)
        if wplus#ai#security#is_sensitive_source(l:full, join(l:lines, "\n"))
            return []
        endif
        return l:lines
    endif
    if !filereadable(l:full)
        return []
    endif
    let l:size = getfsize(l:full)
    if l:size <= 0 || l:size > s:MAX_FILE_BYTES
        return []
    endif
    try
        let l:lines = readfile(l:full, '', a:max_lines)
    catch
        return []
    endtry
    if wplus#ai#security#is_sensitive_source(l:full, join(l:lines, "\n"))
        return []
    endif
    return l:lines
endfunction

function! s:extract_declarations(lines, ft, max_lines) abort
    let l:out = []
    let l:in_block = 0
    for l:line in a:lines
        if len(l:out) >= a:max_lines
            break
        endif
        let l:t = trim(l:line)
        if empty(l:t)
            continue
        endif
        if l:in_block > 0
            call add(l:out, l:line)
            let l:in_block -= 1
            if l:t =~# '\m^\s*[)}];\=' || l:t =~# '\m[)}];\=\s*$'
                let l:in_block = 0
            endif
            continue
        endif
        let l:matched = 0
        if a:ft ==# 'python'
            let l:matched = l:t =~# '\v^%(async\s+)?%(def|class)\s+\w+'
        elseif a:ft ==# 'go'
            let l:matched = l:t =~# '\v^%(func|type|const|var)\s+'
        elseif a:ft =~# '\v^(c|cpp)$'
            let l:matched = l:t =~# '\v^%(class|struct|enum|namespace|template)\s+'
                \ || l:t =~# '\v^%(\w+%(::\w+)*[*&\s]+)+\w+\s*\([^)]*\)\s*%(\s*%(const|noexcept|override|final))*\s*%(;|\{)?\s*$'
        elseif a:ft =~# '\v^(typescript|javascript|typescriptreact|javascriptreact)$'
            let l:matched = l:t =~# '\v^%(export\s+)?%(async\s+)?%(function|class|interface|type|enum)\s+\w+'
                \ || l:t =~# '\v^%(export\s+)?const\s+\w+\s*\='
        elseif a:ft ==# 'rust'
            let l:matched = l:t =~# '\v^%(pub\s+)?%(async\s+)?%(fn|struct|enum|trait|impl|type)\s+\w+'
        elseif a:ft ==# 'vim'
            let l:matched = l:t =~# '\v^fu%[nction]!=\s+'
        else
            let l:matched = l:t =~# '\v^%(public|private|protected|export|pub)?\s*%(class|struct|interface|enum|def|func|function|fn)\s+\w+'
        endif
        if l:matched
            call add(l:out, l:line)
            if l:t =~# '\m{\s*$' && l:t !~# '\m}'
                let l:in_block = 4
            endif
        endif
    endfor
    return join(l:out, "\n")
endfunction

function! s:cached_signatures(path, ft, max_lines) abort
    if empty(a:path) || wplus#ai#security#is_sensitive_file(a:path)
        return ''
    endif
    let l:full = fnamemodify(a:path, ':p')
    let l:buf = bufnr(l:full)
    let l:stamp = l:buf > 0 && bufloaded(l:buf)
        \ ? 'buf:' . getbufvar(l:buf, 'changedtick', 0)
        \ : 'disk:' . getftime(l:full)
    if has_key(s:file_sig_cache, l:full)
        let l:entry = s:file_sig_cache[l:full]
        if l:entry.stamp ==# l:stamp && l:entry.ft ==# a:ft
            return l:entry.sig
        endif
    endif
    let l:lines = s:read_safe_lines(l:full, 200)
    if empty(l:lines)
        return ''
    endif
    let l:sig = s:extract_declarations(l:lines, a:ft, a:max_lines)
    if wplus#ai#security#is_sensitive_source(l:full, l:sig)
        let l:sig = ''
    endif
    let s:file_sig_cache[l:full] = {'stamp': l:stamp, 'ft': a:ft, 'sig': l:sig}
    return l:sig
endfunction

" ── Jaccard token similarity ──────────────────────────────────────────────────

function! s:tokenize(text) abort
    let l:tokens = {}
    let l:idx = 0
    while 1
        let l:m = matchstrpos(a:text, '\m[A-Za-z_][A-Za-z0-9_]\{2,}', l:idx)
        if l:m[1] == -1
            break
        endif
        let l:tok = l:m[0]
        if !has_key(s:STOPWORDS, tolower(l:tok))
            let l:tokens[l:tok] = 1
        endif
        let l:idx = l:m[2]
    endwhile
    return l:tokens
endfunction

function! s:jaccard_score(set_a, set_b) abort
    if empty(a:set_a) || empty(a:set_b)
        return {'score': 0.0, 'overlap': 0}
    endif
    let l:overlap = 0
    for l:k in keys(a:set_a)
        if has_key(a:set_b, l:k)
            let l:overlap += 1
        endif
    endfor
    if l:overlap == 0
        return {'score': 0.0, 'overlap': 0}
    endif
    let l:union = len(a:set_a) + len(a:set_b) - l:overlap
    return {'score': l:union > 0 ? (1.0 * l:overlap / l:union) : 0.0, 'overlap': l:overlap}
endfunction

function! s:cmp_lastused(a, b) abort
    let l:la = get(a:a, 'lastused', 0)
    let l:lb = get(a:b, 'lastused', 0)
    return l:la < l:lb ? 1 : (l:la > l:lb ? -1 : 0)
endfunction

function! s:cmp_score_desc(a, b) abort
    return a:a.score < a:b.score ? 1 : (a:a.score > a:b.score ? -1 : 0)
endfunction

function! wplus#ai#project_context#collect_related_snippets(query_text, max_chars) abort
    if a:max_chars <= 0
        return ''
    endif
    let l:query_tokens = s:tokenize(a:query_text)
    if empty(l:query_tokens)
        return ''
    endif
    let l:cur_buf = bufnr('%')
    let l:cur_ft = &filetype
    if empty(l:cur_ft)
        return ''
    endif

    let l:bufs = []
    for l:info in getbufinfo({'buflisted': 1})
        if l:info.bufnr == l:cur_buf || !bufloaded(l:info.bufnr)
            continue
        endif
        if getbufvar(l:info.bufnr, '&filetype') !=# l:cur_ft
            continue
        endif
        if getbufvar(l:info.bufnr, 'wplus_largefile', 0)
            continue
        endif
        if wplus#ai#security#is_sensitive_file(l:info.name)
            continue
        endif
        call add(l:bufs, l:info)
    endfor
    call sort(l:bufs, function('s:cmp_lastused'))

    let l:candidates = []
    for l:info in l:bufs[:4]
        let l:lines = getbufline(l:info.bufnr, 1, 300)
        if empty(l:lines)
            continue
        endif
        let l:full_path = !empty(l:info.name) ? fnamemodify(l:info.name, ':p') : ''
        if wplus#ai#security#is_sensitive_source(l:full_path, join(l:lines, "\n"))
            continue
        endif
        let l:total = len(l:lines)
        let l:start = 0
        while l:start < l:total
            let l:end = min([l:start + 29, l:total - 1])
            let l:chunk = join(l:lines[l:start : l:end], "\n")
            let l:res = s:jaccard_score(l:query_tokens, s:tokenize(l:chunk))
            if l:res.overlap >= 2 && l:res.score >= 0.05
                let l:label = !empty(l:full_path) ? wplus#ai#context#get_relative_path(l:full_path) : ('buf:' . l:info.bufnr)
                call add(l:candidates, {
                    \ 'bufnr': l:info.bufnr,
                    \ 'start': l:start + 1,
                    \ 'end': l:end + 1,
                    \ 'score': l:res.score,
                    \ 'label': l:label,
                    \ 'chunk': l:chunk,
                    \ })
            endif
            if l:end == l:total - 1
                break
            endif
            let l:start += 15
        endwhile
    endfor

    call sort(l:candidates, function('s:cmp_score_desc'))
    let l:picked_ranges = {}
    let l:parts = []
    let l:remaining = a:max_chars
    for l:cand in l:candidates
        if l:remaining < 40 || len(l:parts) >= 3
            break
        endif
        let l:skip = 0
        for l:r in get(l:picked_ranges, l:cand.bufnr, [])
            if !(l:cand.end < l:r[0] || l:cand.start > l:r[1])
                let l:skip = 1
                break
            endif
        endfor
        if l:skip
            continue
        endif
        let l:entry = '--- ' . l:cand.label . ':' . l:cand.start . '-' . l:cand.end . " ---\n" . l:cand.chunk
        let l:fitted = s:fit_budget(l:entry, l:remaining)
        if empty(l:fitted)
            break
        endif
        call add(l:parts, l:fitted)
        let l:remaining -= strlen(l:fitted) + 2
        if !has_key(l:picked_ranges, l:cand.bufnr)
            let l:picked_ranges[l:cand.bufnr] = []
        endif
        call add(l:picked_ranges[l:cand.bufnr], [l:cand.start, l:cand.end])
    endfor
    return join(l:parts, "\n\n")
endfunction

" ── Alternate file & local imports ────────────────────────────────────────────

function! s:resolve_import_paths() abort
    let l:ft = &filetype
    let l:cur_full = expand('%:p')
    if empty(l:cur_full)
        return []
    endif
    let l:cur_dir = fnamemodify(l:cur_full, ':h')
    let l:root = wplus#root#find_root()
    let l:boundary = !empty(l:root) ? l:root : l:cur_dir
    let l:scan = getline(1, min([line('$'), 80]))
    let l:paths = []
    let l:seen = {resolve(l:cur_full): 1}

    if l:ft =~# '\v^(c|cpp)$'
        let l:dirs = [l:cur_dir, l:cur_dir . '/../include']
        if !empty(l:root)
            call extend(l:dirs, [l:root . '/include', l:root])
        endif
        for l:line in l:scan
            let l:inc = matchstr(l:line, '\v^\s*#include\s+"\zs[^"]+\ze"')
            if empty(l:inc) | continue | endif
            for l:d in l:dirs
                let l:cand = simplify(l:d . '/' . l:inc)
                if filereadable(l:cand) && s:path_within_dir(l:cand, l:boundary)
                    let l:res = resolve(l:cand)
                    if !has_key(l:seen, l:res)
                        let l:seen[l:res] = 1
                        call add(l:paths, l:cand)
                    endif
                    break
                endif
            endfor
        endfor
    elseif l:ft ==# 'python'
        for l:line in l:scan
            let l:mod = ''
            let l:rel_only = 0
            let l:m = matchlist(l:line, '\v^\s*from\s+\.([A-Za-z0-9_.]+)\s+import\s+')
            if !empty(l:m)
                let l:mod = l:m[1]
                let l:rel_only = 1
            else
                let l:m2 = matchlist(l:line, '\v^\s*%(from|import)\s+([A-Za-z0-9_.]+)')
                if !empty(l:m2)
                    let l:mod = l:m2[1]
                endif
            endif
            if empty(l:mod) | continue | endif
            let l:sub = substitute(l:mod, '\.', '/', 'g')
            let l:bases = l:rel_only ? [l:cur_dir] : (!empty(l:root) ? [l:cur_dir, l:root] : [l:cur_dir])
            for l:b in l:bases
                for l:cand in [l:b . '/' . l:sub . '.py', l:b . '/' . l:sub . '/__init__.py']
                    if filereadable(l:cand) && s:path_within_dir(l:cand, l:boundary)
                        let l:res = resolve(l:cand)
                        if !has_key(l:seen, l:res)
                            let l:seen[l:res] = 1
                            call add(l:paths, l:cand)
                        endif
                        break
                    endif
                endfor
            endfor
        endfor
    elseif l:ft =~# '\v^(typescript|javascript|typescriptreact|javascriptreact)$'
        for l:line in l:scan
            let l:spec = matchstr(l:line, '\v%(from\s+|require\s*\(\s*)[''"]\zs\.[^''"]+\ze[''"]')
            if empty(l:spec) | continue | endif
            let l:base = simplify(l:cur_dir . '/' . l:spec)
            for l:ext in ['', '.ts', '.tsx', '.js', '.jsx', '/index.ts', '/index.js']
                let l:cand = l:base . l:ext
                if filereadable(l:cand) && s:path_within_dir(l:cand, l:boundary)
                    let l:res = resolve(l:cand)
                    if !has_key(l:seen, l:res)
                        let l:seen[l:res] = 1
                        call add(l:paths, l:cand)
                    endif
                    break
                endif
            endfor
        endfor
    elseif l:ft ==# 'go'
        for l:cand in globpath(escape(l:cur_dir, ','), '*.go', 1, 1)
            if l:cand =~# '_test\.go$'
                continue
            endif
            if s:path_within_dir(l:cand, l:boundary)
                let l:res = resolve(l:cand)
                if !has_key(l:seen, l:res)
                    let l:seen[l:res] = 1
                    call add(l:paths, l:cand)
                    if len(l:paths) >= 3 | break | endif
                endif
            endif
        endfor
    elseif l:ft ==# 'vim' && !empty(l:root)
        for l:line in l:scan
            let l:idx = 0
            while 1
                let l:m = matchstrpos(l:line, '\vwplus#\zs[a-z0-9_#]+\ze#', l:idx)
                if l:m[1] == -1 | break | endif
                let l:cand = l:root . '/autoload/wplus/' . substitute(l:m[0], '#', '/', 'g') . '.vim'
                if filereadable(l:cand) && s:path_within_dir(l:cand, l:boundary)
                    let l:res = resolve(l:cand)
                    if !has_key(l:seen, l:res)
                        let l:seen[l:res] = 1
                        call add(l:paths, l:cand)
                    endif
                endif
                let l:idx = l:m[2]
            endwhile
        endfor
    endif
    return l:paths[:2]
endfunction

function! s:collect_cross_file_signatures(max_chars) abort
    if a:max_chars <= 0
        return ''
    endif
    let l:ft = &filetype
    let l:cur_full = expand('%:p')
    if empty(l:ft) || empty(l:cur_full)
        return ''
    endif
    let l:parts = []
    let l:seen = {resolve(l:cur_full): 1}
    let l:remaining = a:max_chars

    let l:alt = wplus#altfile#find()
    let l:targets = []
    if !empty(l:alt) && filereadable(l:alt)
        call add(l:targets, l:alt)
    endif
    call extend(l:targets, s:resolve_import_paths())

    for l:path in l:targets
        if l:remaining < 40
            break
        endif
        let l:res = resolve(fnamemodify(l:path, ':p'))
        if has_key(l:seen, l:res)
            continue
        endif
        let l:seen[l:res] = 1
        let l:sig = s:cached_signatures(l:path, l:ft, 20)
        if empty(l:sig)
            continue
        endif
        let l:rel = wplus#ai#context#get_relative_path(l:path)
        let l:entry = '--- ' . l:rel . " (signatures) ---\n" . l:sig
        let l:fitted = s:fit_budget(l:entry, l:remaining)
        if empty(l:fitted)
            break
        endif
        call add(l:parts, l:fitted)
        let l:remaining -= strlen(l:fitted) + 2
    endfor
    return join(l:parts, "\n\n")
endfunction

" ── Recent edits ring buffer ──────────────────────────────────────────────────

function! s:buffer_too_large(bufnr) abort
    return len(getbufline(a:bufnr, 1, 2001)) > 2000
endfunction

function! wplus#ai#project_context#snapshot_buffer(...) abort
    let l:bufnr = a:0 >= 1 ? a:1 : bufnr('%')
    if !bufloaded(l:bufnr) || getbufvar(l:bufnr, '&buftype') !=# '' || getbufvar(l:bufnr, 'wplus_largefile', 0)
        return
    endif
    let l:path = fnamemodify(bufname(l:bufnr), ':p')
    if empty(l:path) || wplus#ai#security#is_sensitive_file(l:path)
        return
    endif
    if s:buffer_too_large(l:bufnr)
        return
    endif
    let s:buf_snapshots[l:bufnr] = {
        \ 'tick': getbufvar(l:bufnr, 'changedtick', 0),
        \ 'lines': getbufline(l:bufnr, 1, '$'),
        \ }
endfunction

function! s:push_recent_edit(bufnr, path, lnum, before, after) abort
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
        \ 'before': s:fit_budget(a:before, 200),
        \ 'after': s:fit_budget(a:after, 200),
        \ 'ts': localtime(),
        \ }
    call filter(s:recent_edits, {_, v -> !(v.bufnr == a:bufnr && abs(v.lnum - a:lnum) <= 10)})
    call insert(s:recent_edits, l:entry, 0)
    if len(s:recent_edits) > 3
        let s:recent_edits = s:recent_edits[:2]
    endif
endfunction

function! wplus#ai#project_context#record_edit(...) abort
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
        call wplus#ai#project_context#snapshot_buffer(l:bufnr)
        return
    endif
    let l:prev = s:buf_snapshots[l:bufnr]
    if l:prev.tick == l:tick || s:buffer_too_large(l:bufnr)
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
    call s:push_recent_edit(l:bufnr, l:path, l:s + 1, l:before, l:after)
    let s:buf_snapshots[l:bufnr] = {'tick': l:tick, 'lines': l:new}
endfunction

function! wplus#ai#project_context#get_recent_edits(exclude_bufnr, exclude_line, max_chars) abort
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
            let l:block .= "\n- " . substitute(l:e.before, "\n", "\n- ", 'g')
        endif
        if !empty(l:e.after)
            let l:block .= "\n+ " . substitute(l:e.after, "\n", "\n+ ", 'g')
        endif
        let l:fitted = s:fit_budget(l:block, l:remaining)
        if empty(l:fitted)
            break
        endif
        call add(l:parts, l:fitted)
        let l:remaining -= strlen(l:fitted) + 1
    endfor
    return join(l:parts, "\n")
endfunction

" ── Bundle & FIM formatting ───────────────────────────────────────────────────

function! wplus#ai#project_context#build_bundle(prefix, suffix, line_nr) abort
    let l:symbols = wplus#ai#context#extract_symbols()
    let l:scope = wplus#ai#context#get_scope()
    let l:enabled = get(g:, 'wplus_ai_suggest_project_context', 1)
    let l:budget = get(g:, 'wplus_ai_suggest_context_chars', 3000)

    if !l:enabled || l:budget <= 0
        return {
            \ 'path': expand('%:t'),
            \ 'scope': l:scope,
            \ 'symbols': l:symbols,
            \ 'header': '',
            \ 'diagnostics': '',
            \ 'recent_edits': '',
            \ 'snippets': '',
            \ }
    endif

    let l:rel_path = wplus#ai#context#get_relative_path()
    let l:prefix_lines = len(split(a:prefix, "\n", 1))
    let l:prefix_start = max([1, a:line_nr - (l:prefix_lines - 1)])
    let l:remaining = l:budget

    let l:raw_header = wplus#ai#context#get_file_header(l:prefix_start, 30)
    let l:header = s:fit_budget(l:raw_header, min([l:remaining, max([1, l:budget * 25 / 100])]))
    let l:remaining -= strlen(l:header)

    let l:diag_list = wplus#ai#context#get_nearby_diagnostics(a:line_nr, 5, 3)
    let l:diagnostics = s:fit_budget(join(l:diag_list, "\n"), min([l:remaining, max([1, l:budget * 12 / 100])]))
    let l:remaining -= strlen(l:diagnostics)

    let l:recent = wplus#ai#project_context#get_recent_edits(bufnr('%'), a:line_nr, min([l:remaining, max([1, l:budget * 18 / 100])]))
    let l:remaining -= strlen(l:recent)

    let l:cross_budget = min([l:remaining, max([1, l:budget * 30 / 100])])
    let l:cross = s:collect_cross_file_signatures(l:cross_budget)
    let l:remaining -= strlen(l:cross)

    let l:query = a:prefix . "\n" . a:suffix
    let l:related = wplus#ai#project_context#collect_related_snippets(l:query, l:remaining)
    let l:snippets_parts = filter([l:cross, l:related], '!empty(v:val)')
    let l:snippets = s:fit_budget(join(l:snippets_parts, "\n\n"), strlen(l:cross) + l:remaining)

    return {
        \ 'path': l:rel_path,
        \ 'scope': l:scope,
        \ 'symbols': l:symbols,
        \ 'header': l:header,
        \ 'diagnostics': l:diagnostics,
        \ 'recent_edits': l:recent,
        \ 'snippets': l:snippets,
        \ }
endfunction

function! s:comment_prefix(ft) abort
    if a:ft =~# '\v^(python|ruby|sh|bash|yaml|perl|toml|conf)$'
        return '# '
    elseif a:ft ==# 'vim'
        return '" '
    elseif a:ft =~# '\v^(lua|sql|haskell)$'
        return '-- '
    endif
    return '// '
endfunction

function! s:comment_block(cpre, text) abort
    let l:out = []
    for l:line in split(a:text, "\n", 1)
        call add(l:out, a:cpre . l:line)
    endfor
    return join(l:out, "\n")
endfunction

function! wplus#ai#project_context#format_fim_prefix(prefix, bundle, ft) abort
    let l:has_extra = !empty(a:bundle.path) || !empty(a:bundle.header)
        \ || !empty(a:bundle.diagnostics) || !empty(a:bundle.recent_edits)
        \ || !empty(a:bundle.snippets)
    if !l:has_extra
        return a:prefix
    endif
    let l:cpre = s:comment_prefix(a:ft)
    let l:sections = []
    if !empty(a:bundle.path)
        call add(l:sections, l:cpre . 'Path: ' . a:bundle.path)
    endif
    if !empty(a:bundle.header)
        call add(l:sections, s:comment_block(l:cpre, a:bundle.header))
    endif
    if !empty(a:bundle.diagnostics)
        call add(l:sections, s:comment_block(l:cpre, "Diagnostics:\n" . a:bundle.diagnostics))
    endif
    if !empty(a:bundle.recent_edits)
        call add(l:sections, s:comment_block(l:cpre, "Recent edits:\n" . a:bundle.recent_edits))
    endif
    if !empty(a:bundle.snippets)
        call add(l:sections, s:comment_block(l:cpre, "Related context:\n" . a:bundle.snippets))
    endif
    return join(l:sections, "\n") . "\n" . a:prefix
endfunction

function! wplus#ai#project_context#_test_jaccard(text_a, text_b) abort
    return s:jaccard_score(s:tokenize(a:text_a), s:tokenize(a:text_b))
endfunction

function! wplus#ai#project_context#_test_clear_recent_edits() abort
    let s:recent_edits = []
    let s:buf_snapshots = {}
endfunction

function! wplus#ai#project_context#_test_record_edit(bufnr, path, lnum, before, after) abort
    call s:push_recent_edit(a:bufnr, a:path, a:lnum, a:before, a:after)
endfunction
