" wplus/ai/project_context.vim — Project-aware context for Ghost Text

if exists('g:autoloaded_wplus_ai_project_context') | finish | endif
let g:autoloaded_wplus_ai_project_context = 1

let s:MAX_FILE_BYTES = 65536
let s:file_sig_cache = {}

function! wplus#ai#project_context#invalidate(...) abort
    let l:bufnr = a:0 >= 1 ? a:1 : 0
    call wplus#ai#project_context#recent#invalidate(l:bufnr)
    if l:bufnr <= 0
        let s:file_sig_cache = {}
    else
        let l:name = bufname(l:bufnr)
        if !empty(l:name)
            let l:full = fnamemodify(l:name, ':p')
            if has_key(s:file_sig_cache, l:full)
                call remove(s:file_sig_cache, l:full)
            endif
        endif
    endif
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
        call wplus#log#log('debug', 'ai', 'project context read failed: ' . v:exception)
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

function! wplus#ai#project_context#collect_related_snippets(query_text, max_chars) abort
    if a:max_chars <= 0
        return ''
    endif
    let l:query_tokens = wplus#ai#project_context#similarity#tokenize(a:query_text)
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
    call sort(l:bufs, function('wplus#ai#project_context#similarity#cmp_lastused'))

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
            let l:res = wplus#ai#project_context#similarity#jaccard_score(l:query_tokens, wplus#ai#project_context#similarity#tokenize(l:chunk))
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

    call sort(l:candidates, function('wplus#ai#project_context#similarity#cmp_score_desc'))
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
        let l:fitted = wplus#ai#project_context#similarity#fit_budget(l:entry, l:remaining)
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
    call extend(l:targets, wplus#ai#project_context#imports#resolve_import_paths())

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
        let l:fitted = wplus#ai#project_context#similarity#fit_budget(l:entry, l:remaining)
        if empty(l:fitted)
            break
        endif
        call add(l:parts, l:fitted)
        let l:remaining -= strlen(l:fitted) + 2
    endfor
    return join(l:parts, "\n\n")
endfunction

" ── Recent edits ring buffer ──────────────────────────────────────────────────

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
    let l:prefix_lines = len(split(a:prefix, "\\m\n", 1))
    let l:prefix_start = max([1, a:line_nr - (l:prefix_lines - 1)])
    let l:remaining = l:budget

    let l:raw_header = wplus#ai#context#get_file_header(l:prefix_start, 30)
    let l:header = wplus#ai#project_context#similarity#fit_budget(l:raw_header, min([l:remaining, max([1, l:budget * 25 / 100])]))
    let l:remaining -= strlen(l:header)

    let l:diag_list = wplus#ai#context#get_nearby_diagnostics(a:line_nr, 5, 3)
    let l:diagnostics = wplus#ai#project_context#similarity#fit_budget(join(l:diag_list, "\n"), min([l:remaining, max([1, l:budget * 12 / 100])]))
    let l:remaining -= strlen(l:diagnostics)

    let l:recent = wplus#ai#project_context#recent#get_recent_edits(bufnr('%'), a:line_nr, min([l:remaining, max([1, l:budget * 18 / 100])]))
    let l:remaining -= strlen(l:recent)

    let l:cross_budget = min([l:remaining, max([1, l:budget * 30 / 100])])
    let l:cross = s:collect_cross_file_signatures(l:cross_budget)
    let l:remaining -= strlen(l:cross)

    let l:query = a:prefix . "\n" . a:suffix
    let l:related = wplus#ai#project_context#collect_related_snippets(l:query, l:remaining)
    let l:snippets_parts = filter([l:cross, l:related], '!empty(v:val)')
    let l:snippets = wplus#ai#project_context#similarity#fit_budget(join(l:snippets_parts, "\n\n"), strlen(l:cross) + l:remaining)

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
    for l:line in split(a:text, "\\m\n", 1)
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
    return wplus#ai#project_context#similarity#jaccard_score(wplus#ai#project_context#similarity#tokenize(a:text_a), wplus#ai#project_context#similarity#tokenize(a:text_b))
endfunction

function! wplus#ai#project_context#_test_clear_recent_edits() abort
    call wplus#ai#project_context#recent#reset()
endfunction

function! wplus#ai#project_context#_test_record_edit(bufnr, path, lnum, before, after) abort
    call wplus#ai#project_context#recent#push_recent_edit(a:bufnr, a:path, a:lnum, a:before, a:after)
endfunction

function! wplus#ai#project_context#snapshot_buffer(...) abort
    return call('wplus#ai#project_context#recent#snapshot_buffer', a:000)
endfunction

function! wplus#ai#project_context#record_edit(...) abort
    return call('wplus#ai#project_context#recent#record_edit', a:000)
endfunction

function! wplus#ai#project_context#get_recent_edits(exclude_bufnr, exclude_line, max_chars) abort
    return wplus#ai#project_context#recent#get_recent_edits(a:exclude_bufnr, a:exclude_line, a:max_chars)
endfunction
