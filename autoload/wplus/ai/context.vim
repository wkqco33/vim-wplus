" wplus/ai/context.vim — Context extraction for AI suggestions

if exists('g:autoloaded_wplus_ai_context') | finish | endif
let g:autoloaded_wplus_ai_context = 1

" ── Context cache ─────────────────────────────────────────────────────────────
" symbols/scope extraction scans ~200 lines per call. Cache by buffer with a
" short TTL so rapid TextChangedI timer callbacks reuse the same snapshot.
let s:cache = {}  " bufnr -> {'symbols': [...], 'scope': str, 'ft': str, 'tick': N, 'line': N, 'ts': localtime()}
let s:cache_ttl = 5  " seconds

" Invalidate cache for a buffer (or all when bufnr <= 0).
function! wplus#ai#context#invalidate(...) abort
    let l:target = a:0 >= 1 ? a:1 : 0
    if l:target > 0
        if has_key(s:cache, l:target)
            call remove(s:cache, l:target)
        endif
    else
        let s:cache = {}
    endif
    call wplus#ai#project_context#invalidate(l:target)
endfunction

function! s:cache_fresh(bufnr, ft) abort
    if !has_key(s:cache, a:bufnr) | return 0 | endif
    let l:entry = s:cache[a:bufnr]
    if l:entry.ft !=# a:ft | return 0 | endif
    " Cursor position and changedtick are part of the context. A TTL-only
    " cache can reuse the previous function/symbol list while the user is
    " typing, which is especially harmful for short ghost-text requests.
    if get(l:entry, 'tick', -1) != getbufvar(a:bufnr, 'changedtick', -2)
        return 0
    endif
    if get(l:entry, 'line', -1) != line('.')
        return 0
    endif
    return (localtime() - l:entry.ts) < s:cache_ttl
endfunction

function! s:cache_store(bufnr, ft, symbols, scope) abort
    let s:cache[a:bufnr] = {
        \ 'symbols': a:symbols,
        \ 'scope': a:scope,
        \ 'ft': a:ft,
        \ 'tick': getbufvar(a:bufnr, 'changedtick', -1),
        \ 'line': line('.'),
        \ 'ts': localtime(),
        \ }
endfunction

" ── Helper patterns for language-specific symbol extraction ──────────────────

function! s:match_any(text, patterns) abort
    for l:pattern in a:patterns
        let l:match = matchstr(a:text, l:pattern)
        if !empty(l:match)
            return l:match
        endif
    endfor
    return ''
endfunction

" ── Public functions ──────────────────────────────────────────────────────────

function! s:collect_workspace_symbols(ft) abort
    let l:symbols = []
    for l:info in getbufinfo({'buflisted': 1})
        if l:info.bufnr == bufnr('%') || !bufloaded(l:info.bufnr) | continue | endif
        if getbufvar(l:info.bufnr, '&filetype') !=# a:ft | continue | endif
        let l:sample = getbufline(l:info.bufnr, 1, 50)
        for l:line in l:sample
            let l:m = matchstr(l:line, '\v^\s*%(class|struct|def|func|function|fn|enum|interface)\s+\zs\w+')
            if !empty(l:m)
                call add(l:symbols, l:m)
            endif
        endfor
    endfor
    " taglist('.*') is intentionally not used: it scans the whole tags file
    " synchronously and can block insert mode for seconds on large projects.
    return l:symbols
endfunction

" Extract symbols from current buffer context
function! wplus#ai#context#extract_symbols() abort
    let l:buf = bufnr('%')
    let l:ft = &filetype
    if s:cache_fresh(l:buf, l:ft)
        return s:cache[l:buf].symbols
    endif
    let l:symbols = []
    let l:lines = getline(max([1, line('.') - 100]), min([line('$'), line('.') + 100]))
    call extend(l:symbols, s:collect_workspace_symbols(l:ft))
    let l:ft = &filetype
    
    for l:line in l:lines
        let l:name = ''
        
        if l:ft == 'go'
            let l:name = matchstr(l:line, '\v^\s*func\s+%(\([^)]*\)\s+)?\zs\w+')
        elseif l:ft == 'python'
            let l:name = matchstr(l:line, '\v^\s*%(def|class)\s+\zs\w+')
        elseif l:ft =~# '\v^(c|cpp)$'
            " C/C++: 함수/클래스 정의만 잡는다. 제어문(if/for/switch/while/return)과
            " 일반 호출을 배제하기 위해 라인 시작 키워드 목록으로 거른다.
            let l:name = s:match_any(l:line, [
                \ '\v^\s*%(class|struct|enum\s+class|enum)\s+\zs\w+',
                \ '\v^\s*%(namespace)\s+\zs\w+',
                \ '\v^\s*%(\w+%(::\w+)*\s+)+\zs\w+\ze\s*%($|\([^)]*\)\s*%(\s*%(const|noexcept|override|final))*\s*%(\{|;)?\s*$)',
                \ ])
        elseif l:ft =~# '\v^(typescript|javascript)$'
            let l:name = s:match_any(l:line, [
                \ '\v^\s*%(export\s+)?%(async\s+)?function\s+\zs\w+',
                \ '\v^\s*%(export\s+)?%(const|let|var)\s+\zs\w+\ze\s*\=',
                \ '\v^\s*class\s+\zs\w+',
                \ ])
        elseif l:ft == 'rust'
            let l:name = matchstr(l:line, '\v^\s*%(pub\s+)?%(async\s+)?%(fn|struct|enum|trait|impl)\s+\zs\w+')
        elseif l:ft == 'java'
            let l:name = s:match_any(l:line, [
                \ '\v^\s*%(public|private|protected)?\s*%(static\s+)?%(class|interface|enum)\s+\zs\w+',
                \ '\v^\s*%(public|private|protected)?\s*%(static\s+)?\w+%(<[^>]+>)?\s+\zs\w+\ze\s*\(',
                \ ])
        elseif l:ft == 'kotlin'
            let l:name = s:match_any(l:line, [
                \ '\v^\s*%(class|object|interface|enum\s+class)\s+\zs\w+',
                \ '\v^\s*%(public|private|protected|internal)?\s*%(suspend\s+)?fun\s+\zs\w+\ze\s*\(',
                \ ])
        elseif l:ft == 'ruby'
            let l:name = matchstr(l:line, '\v^\s*%(def|class|module)\s+\zs\w+')
        elseif l:ft == 'lua'
            let l:name = matchstr(l:line, '\v^\s*%(local\s+)?function\s+\zs\w+')
        endif
        
        if !empty(l:name)
            call add(l:symbols, l:name)
        endif
    endfor
    
    " Filter out keywords and duplicates, preserve order
    let l:keywords = {'if': 1, 'for': 1, 'switch': 1, 'while': 1, 'do': 1,
          \ 'else': 1, 'return': 1, 'case': 1, 'goto': 1, 'break': 1,
          \ 'continue': 1, 'throw': 1, 'sizeof': 1, 'typeof': 1, 'alignof': 1,
          \ 'static_cast': 1, 'dynamic_cast': 1, 'reinterpret_cast': 1,
          \ 'const_cast': 1, 'new': 1, 'delete': 1,
          \ 'func': 1, 'def': 1,
          \ 'class': 1, 'fn': 1, 'const': 1, 'let': 1, 'var': 1,
          \ 'function': 1, 'struct': 1, 'impl': 1, 'trait': 1, 'enum': 1,
          \ 'module': 1, 'pub': 1, 'fun': 1, 'object': 1, 'interface': 1,
          \ 'namespace': 1, 'typename': 1, 'template': 1, 'using': 1,
          \ 'operator': 1, 'virtual': 1, 'override': 1, 'final': 1,
          \ 'explicit': 1, 'inline': 1, 'constexpr': 1, 'static': 1,
          \ 'extern': 1, 'friend': 1, 'typedef': 1, 'auto': 1}
    let l:seen = {}
    let l:ordered = []
    for l:symbol in l:symbols
        if has_key(l:keywords, l:symbol) || has_key(l:seen, l:symbol)
            continue
        endif
        let l:seen[l:symbol] = 1
        call add(l:ordered, l:symbol)
    endfor

    " Pre-compute scope too so get_scope() can hit the same cache entry.
    let l:scope = s:compute_scope()
    call s:cache_store(l:buf, l:ft, l:ordered, l:scope)
    return l:ordered
endfunction

" Get current scope (function/class/etc.)
function! wplus#ai#context#get_scope() abort
    let l:buf = bufnr('%')
    let l:ft = &filetype
    if s:cache_fresh(l:buf, l:ft) && has_key(s:cache[l:buf], 'scope')
        return s:cache[l:buf].scope
    endif
    let l:scope = s:compute_scope()
    " Merge into cache (preserve symbols if already cached, else leave empty).
    let l:symbols = has_key(s:cache, l:buf) ? s:cache[l:buf].symbols : []
    call s:cache_store(l:buf, l:ft, l:symbols, l:scope)
    return l:scope
endfunction

" Internal scope computation (originally inline in get_scope).
function! s:compute_scope() abort
    let l:ft = &filetype
    let l:line_nr = line('.')
    let l:scan_start = max([1, l:line_nr - 200])
    let l:scope = ''
    
    for l:i in reverse(range(l:scan_start, l:line_nr))
        let l:line_text = getline(l:i)
        
        if l:ft == 'go'
            let l:name = matchstr(l:line_text, '\v^\s*func\s+%(\([^)]*\)\s+)?\zs\w+')
            if !empty(l:name)
                let l:scope = 'func ' . l:name
                break
            endif
        elseif l:ft == 'python'
            let l:kind = matchstr(l:line_text, '\v^\s*\zs%(def|class)\ze\s+')
            let l:name = matchstr(l:line_text, '\v^\s*%(def|class)\s+\zs\w+')
            if !empty(l:kind) && !empty(l:name)
                let l:scope = l:kind . ' ' . l:name
                break
            endif
        elseif l:ft =~# '\v^(typescript|javascript)$'
            let l:name = matchstr(l:line_text, '\v^\s*%(export\s+)?%(async\s+)?function\s+\zs\w+')
            if !empty(l:name)
                let l:scope = 'function ' . l:name
                break
            endif
            let l:name = matchstr(l:line_text, '\v^\s*class\s+\zs\w+')
            if !empty(l:name)
                let l:scope = 'class ' . l:name
                break
            endif
            let l:kind = matchstr(l:line_text, '\v^\s*%(export\s+)?\zs%(const|let|var)\ze\s+')
            let l:name = matchstr(l:line_text, '\v^\s*%(export\s+)?%(const|let|var)\s+\zs\w+\ze\s*\=')
            if !empty(l:kind) && !empty(l:name)
                let l:scope = l:kind . ' ' . l:name
                break
            endif
        elseif l:ft == 'rust'
            let l:kind = matchstr(l:line_text, '\v^\s*%(pub\s+)?%(async\s+)?\zs%(fn|struct|enum|trait|impl)\ze\s+')
            let l:name = matchstr(l:line_text, '\v^\s*%(pub\s+)?%(async\s+)?%(fn|struct|enum|trait|impl)\s+\zs\w+')
            if !empty(l:kind) && !empty(l:name)
                let l:scope = l:kind . ' ' . l:name
                break
            endif
        elseif l:ft == 'java'
            let l:kind = matchstr(l:line_text, '\v^\s*%(public|private|protected)?\s*%(static\s+)?\zs%(class|interface|enum)\ze\s+')
            let l:name = matchstr(l:line_text, '\v^\s*%(public|private|protected)?\s*%(static\s+)?%(class|interface|enum)\s+\zs\w+')
            if !empty(l:kind) && !empty(l:name)
                let l:scope = l:kind . ' ' . l:name
                break
            endif
            let l:name = matchstr(l:line_text, '\v^\s*%(public|private|protected)?\s*%(static\s+)?\w+%(<[^>]+>)?\s+\zs\w+\ze\s*\(')
            if !empty(l:name)
                let l:scope = l:name
                break
            endif
        elseif l:ft == 'kotlin'
            let l:kind = matchstr(l:line_text, '\v^\s*\zs%(class|object|interface|enum\s+class)\ze\s+')
            let l:name = matchstr(l:line_text, '\v^\s*%(class|object|interface|enum\s+class)\s+\zs\w+')
            if !empty(l:kind) && !empty(l:name)
                let l:scope = l:kind . ' ' . l:name
                break
            endif
            let l:name = matchstr(l:line_text, '\v^\s*%(public|private|protected|internal)?\s*%(suspend\s+)?fun\s+\zs\w+\ze\s*\(')
            if !empty(l:name)
                let l:scope = 'fun ' . l:name
                break
            endif
        elseif l:ft =~# '\v^(c|cpp)$'
            let l:name = s:match_any(l:line_text, [
                \ '\v^\s*%(class|struct|enum\s+class|enum|namespace)\s+\zs\w+',
                \ '\v^\s*%(\w+%(::\w+)*\s+)+\zs\w+\ze\s*\([^)]*\)\s*%(\s*%(const|noexcept|override|final))*\s*%(\{|;)?\s*$',
                \ ])
            if !empty(l:name)
                let l:scope = l:name
                break
            endif
        elseif l:ft == 'ruby'
            let l:kind = matchstr(l:line_text, '\v^\s*\zs%(def|class|module)\ze\s+')
            let l:name = matchstr(l:line_text, '\v^\s*%(def|class|module)\s+\zs\w+')
            if !empty(l:kind) && !empty(l:name)
                let l:scope = l:kind . ' ' . l:name
                break
            endif
        elseif l:ft == 'lua'
            let l:name = matchstr(l:line_text, '\v^\s*%(local\s+)?function\s+\zs\w+')
            if !empty(l:name)
                let l:scope = 'function ' . l:name
                break
            endif
        endif
    endfor
    
    return l:scope
endfunction

" Get prefix: up to max_lines whole lines before the cursor plus the current
" line up to the cursor. The line budget is the only cut: truncating at the
" nearest function boundary dropped imports, types and sibling helpers that
" the model needs, while the extra tokens cost almost nothing in latency.
" a:col is a byte column (col('.')), so strpart() must work on bytes.
function! wplus#ai#context#get_prefix(line_nr, col, ...) abort
    let l:max_lines = a:0 >= 1 ? max([1, a:1]) : 100
    let l:start = max([1, a:line_nr - l:max_lines])
    let l:before_lines = a:line_nr > 1 ? getline(l:start, a:line_nr - 1) : []
    let l:current_line_before = strpart(getline(a:line_nr), 0, max([0, a:col - 1]))
    return join(l:before_lines + [l:current_line_before], "\n")
endfunction

" Get suffix: the rest of the current line plus up to max_lines lines below.
function! wplus#ai#context#get_suffix(line_nr, col, ...) abort
    let l:max_lines = a:0 >= 1 ? max([0, a:1]) : 30
    let l:end_line = min([line('$'), a:line_nr + l:max_lines])
    let l:current_line_after = strpart(getline(a:line_nr), max([0, a:col - 1]))
    let l:after_lines = l:end_line > a:line_nr ? getline(a:line_nr + 1, l:end_line) : []
    return join([l:current_line_after] + l:after_lines, "\n")
endfunction

" Check if cursor is inside comment
function! wplus#ai#context#is_in_comment() abort
    try
        let l:syn = synIDattr(synID(line('.'), col('.'), 1), 'name')
        return l:syn =~? '\mcomment' ? v:true : v:false
    catch
        call wplus#log#log('debug', 'ai', 'syntax lookup failed: ' . v:exception)
        return v:false
    endtry
endfunction

function! s:strip_root_prefix(path, root) abort
    if empty(a:path) || empty(a:root)
        return ''
    endif
    let l:prefix = substitute(a:root, '\m/\+$', '', '') . '/'
    if strpart(a:path, 0, strlen(l:prefix)) ==# l:prefix
        return strpart(a:path, strlen(l:prefix))
    endif
    return ''
endfunction

" Return path relative to detected project root, or filename tail as fallback.
function! wplus#ai#context#get_relative_path(...) abort
    let l:path = a:0 >= 1 && !empty(a:1) ? a:1 : expand('%:p')
    if empty(l:path)
        return ''
    endif
    let l:root = wplus#root#find_root()
    if empty(l:root) && a:0 >= 1 && !empty(a:1)
        let l:root = wplus#util#find_git_root(fnamemodify(l:path, ':h'))
    endif
    if !empty(l:root)
        let l:rel = s:strip_root_prefix(l:path, l:root)
        if !empty(l:rel)
            return l:rel
        endif
        let l:rel_resolved = s:strip_root_prefix(resolve(l:path), resolve(l:root))
        if !empty(l:rel_resolved)
            return l:rel_resolved
        endif
    endif
    return fnamemodify(l:path, ':t')
endfunction

" Extract top-of-file imports and key type/class definitions when prefix starts
" below line 1 so long files keep imports and type declarations visible.
function! wplus#ai#context#get_file_header(prefix_start_line, ...) abort
    if a:prefix_start_line <= 1
        return ''
    endif
    let l:max_lines = a:0 >= 1 ? max([1, a:1]) : 30
    let l:scan_end = min([a:prefix_start_line - 1, 80])
    if l:scan_end < 1
        return ''
    endif

    let l:lines = getline(1, l:scan_end)
    let l:header = []
    let l:in_block = 0
    for l:line in l:lines
        if len(l:header) >= l:max_lines
            break
        endif
        let l:trimmed = trim(l:line)
        if empty(l:trimmed)
            continue
        endif
        if l:in_block
            call add(l:header, l:line)
            if l:trimmed =~# '\m^\s*[)}]' || l:trimmed =~# '\m[)}]\s*$'
                let l:in_block = 0
            endif
            continue
        endif
        if l:trimmed =~# '\v^%(package|import|from\s+\S+\s+import|use\s+|using\s+|#include\s+|#define\s+|require\s*\()'
            call add(l:header, l:line)
            if (l:trimmed =~# '\v^%(import|from\s+.*\s+import)\s*\(' && l:trimmed !~# '\m)')
                let l:in_block = 1
            endif
            continue
        endif
        if l:trimmed =~# '\v^%(export\s+)?%(pub\s+)?%(abstract\s+)?%(class|struct|interface|enum|trait|type|namespace)\s+\w+'
            call add(l:header, l:line)
            if l:trimmed =~# '\m{\s*$' && l:trimmed !~# '\m}'
                let l:in_block = 1
            endif
        endif
    endfor
    return join(l:header, "\n")
endfunction

function! s:diag_sev_label(sev) abort
    if a:sev == 1
        return 'error'
    elseif a:sev == 2
        return 'warn'
    elseif a:sev == 3
        return 'info'
    endif
    return 'hint'
endfunction

function! s:cmp_diag(a, b) abort
    if a:a.dist != a:b.dist
        return a:a.dist < a:b.dist ? -1 : 1
    endif
    if a:a.sev != a:b.sev
        return a:a.sev < a:b.sev ? -1 : 1
    endif
    return a:a.lnum == a:b.lnum ? 0 : (a:a.lnum < a:b.lnum ? -1 : 1)
endfunction

" Return formatted LSP diagnostics near a:line_nr, filtering sensitive text.
function! wplus#ai#context#get_nearby_diagnostics(line_nr, ...) abort
    let l:radius = a:0 >= 1 ? max([0, a:1]) : 5
    let l:max_items = a:0 >= 2 ? max([1, a:2]) : 3
    let l:diags = get(b:, 'wplus_lsp_diags', {})
    if type(l:diags) != v:t_dict || empty(l:diags)
        return []
    endif

    let l:items = []
    for [l:key, l:val] in items(l:diags)
        let l:lnum = str2nr(l:key)
        let l:dist = abs(l:lnum - a:line_nr)
        if l:lnum <= 0 || l:dist > l:radius
            continue
        endif
        let l:entries = type(l:val) == v:t_list ? l:val : (type(l:val) == v:t_dict ? [l:val] : [])
        for l:d in l:entries
            if type(l:d) != v:t_dict
                continue
            endif
            let l:raw_msg = get(l:d, 'msg', get(l:d, 'text', ''))
            let l:msg = trim(substitute(l:raw_msg, '\m\_s\+', ' ', 'g'))
            if empty(l:msg) || wplus#ai#security#is_sensitive_content(l:msg)
                continue
            endif
            if strchars(l:msg) > 160
                let l:msg = strcharpart(l:msg, 0, 157) . '...'
            endif
            let l:sev = str2nr(get(l:d, 'sev', get(l:d, 'severity', 1)))
            call add(l:items, {
                \ 'dist': l:dist,
                \ 'sev': l:sev,
                \ 'lnum': l:lnum,
                \ 'label': s:diag_sev_label(l:sev),
                \ 'msg': l:msg,
                \ })
        endfor
    endfor

    call sort(l:items, function('s:cmp_diag'))
    let l:out = []
    for l:item in l:items[:l:max_items - 1]
        call add(l:out, 'L' . l:item.lnum . ' [' . l:item.label . ']: ' . l:item.msg)
    endfor
    return l:out
endfunction
