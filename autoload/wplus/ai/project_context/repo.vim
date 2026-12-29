" wplus/ai/project_context/repo.vim — Repository-index snippets and project map

if exists('g:autoloaded_wplus_ai_project_context_repo') | finish | endif
let g:autoloaded_wplus_ai_project_context_repo = 1

function! wplus#ai#project_context#repo#query_tokens(prefix, suffix) abort
    let l:q = wplus#ai#project_context#rank#tokenize(a:prefix . "\n" . a:suffix)
    let l:tail = matchstr(a:prefix, '\m[A-Za-z_][A-Za-z0-9_]*$')
    if !empty(l:tail)
        for l:w in wplus#ai#project_context#similarity#split_words(l:tail)
            if !wplus#ai#project_context#similarity#is_stopword(l:w)
                let l:q[l:w] = 1
            endif
        endfor
    endif
    return l:q
endfunction

function! wplus#ai#project_context#repo#build_ctx(root, index, cur_full) abort
    let l:files = get(a:index, 'files', {})
    let l:cur_rel = wplus#ai#project_context#imports#root_rel(a:cur_full, a:root)
    let l:imports = {}
    let l:transitive = {}
    let l:reverse = {}

    let l:cur_entry = get(l:files, l:cur_rel, {})
    for l:rel in get(l:cur_entry, 'imports', [])
        if l:rel !=# l:cur_rel
            let l:imports[l:rel] = 1
        endif
    endfor
    if empty(l:imports) && !empty(a:root)
        for l:cand in wplus#ai#project_context#imports#resolve_import_paths(a:cur_full)
            let l:rel = wplus#ai#project_context#imports#root_rel(l:cand, a:root)
            if !empty(l:rel) && l:rel !=# l:cur_rel
                let l:imports[l:rel] = 1
            endif
        endfor
    endif
    for l:rel in keys(l:imports)
        for l:rel2 in get(get(l:files, l:rel, {}), 'imports', [])
            if l:rel2 !=# l:cur_rel && !has_key(l:imports, l:rel2) && l:rel2 !=# l:rel
                let l:transitive[l:rel2] = 1
            endif
        endfor
    endfor
    if !empty(l:cur_rel)
        for [l:rel, l:entry] in items(l:files)
            if l:rel !=# l:cur_rel && index(get(l:entry, 'imports', []), l:cur_rel) >= 0
                let l:reverse[l:rel] = 1
            endif
        endfor
    endif

    let l:changed = {}
    for l:rel in keys(wplus#ai#project_context#vcs#changed_files(a:root))
        if has_key(l:files, l:rel)
            let l:changed[l:rel] = 1
        endif
    endfor
    let l:recent = {}
    for l:abs in keys(wplus#ai#project_context#recent#recent_paths())
        let l:rel = wplus#ai#project_context#imports#root_rel(l:abs, a:root)
        if !empty(l:rel) && has_key(l:files, l:rel)
            let l:recent[l:rel] = 1
        endif
    endfor
    return {
        \ 'cur_rel': l:cur_rel,
        \ 'imports': l:imports,
        \ 'transitive': l:transitive,
        \ 'reverse': l:reverse,
        \ 'changed': l:changed,
        \ 'recent': l:recent,
        \ }
endfunction

function! s:seen_line_set(prefix, suffix) abort
    let l:set = {}
    for l:line in split(a:prefix . "\n" . a:suffix, "\n")
        let l:t = trim(l:line)
        if !empty(l:t)
            let l:set[l:t] = 1
        endif
    endfor
    return l:set
endfunction

" Pick snippets around ranked symbols from the repository index. Lines that
" already appear in the cursor prefix/suffix are filtered so the budget is not
" spent repeating local code.
function! wplus#ai#project_context#repo#collect_snippets(root, index, cur_full, prefix, suffix, max_chars) abort
    if empty(a:root) || empty(a:index) || a:max_chars < 40
        return ''
    endif
    let l:q = wplus#ai#project_context#repo#query_tokens(a:prefix, a:suffix)
    if empty(l:q)
        return ''
    endif
    let l:ctx = wplus#ai#project_context#repo#build_ctx(a:root, a:index, a:cur_full)
    let l:cands = wplus#ai#project_context#rank#find(a:index, l:q, l:ctx, 8)
    let l:seen = s:seen_line_set(a:prefix, a:suffix)
    let l:picked = {}
    let l:parts = []
    let l:remaining = a:max_chars
    for l:cand in l:cands
        if l:remaining < 40 || len(l:parts) >= 3
            break
        endif
        if empty(l:cand.path) || l:cand.path ==# l:ctx.cur_rel || has_key(l:picked, l:cand.path)
            continue
        endif
        let l:full = simplify(a:root . '/' . l:cand.path)
        if !wplus#ai#project_context#imports#path_within_dir(l:full, a:root)
            continue
        endif
        if wplus#ai#security#is_sensitive_file(l:full)
            continue
        endif
        let l:lines = wplus#ai#project_context#imports#read_lines(l:full, l:cand.lnum + 14)
        if empty(l:lines)
            continue
        endif
        let l:start = max([1, min([l:cand.lnum, len(l:lines)])])
        let l:end = min([len(l:lines), l:start + 11])
        let l:kept = []
        for l:line in l:lines[l:start - 1 : l:end - 1]
            let l:t = trim(l:line)
            if !empty(l:t) && has_key(l:seen, l:t)
                continue
            endif
            call add(l:kept, l:line)
        endfor
        if empty(l:kept)
            continue
        endif
        let l:chunk = join(l:kept, "\n")
        if empty(trim(l:chunk)) || wplus#ai#security#is_sensitive_source(l:full, l:chunk)
            continue
        endif
        let l:entry = '--- ' . l:cand.path . ':' . l:start . '-' . l:end . " ---\n" . l:chunk
        let l:fitted = wplus#ai#project_context#similarity#fit_budget(l:entry, l:remaining)
        if empty(l:fitted)
            break
        endif
        call add(l:parts, l:fitted)
        let l:remaining -= strlen(l:fitted) + 2
        let l:picked[l:cand.path] = 1
    endfor
    return join(l:parts, "\n\n")
endfunction

function! wplus#ai#project_context#repo#build_map(index, max_lines) abort
    let l:files = get(a:index, 'files', {})
    if empty(l:files) || a:max_lines < 1
        return ''
    endif
    let l:tops = {}
    let l:subs = {}
    for l:rel in keys(l:files)
        let l:parts = split(l:rel, '/')
        if len(l:parts) < 2
            continue
        endif
        let l:tops[l:parts[0]] = get(l:tops, l:parts[0], 0) + 1
        if len(l:parts) > 2
            let l:key = l:parts[0] . '/' . l:parts[1]
            let l:subs[l:key] = get(l:subs, l:key, 0) + 1
        endif
    endfor
    let l:out = ['files: ' . len(l:files)]
    for l:top in sort(keys(l:tops))
        if len(l:out) >= a:max_lines
            break
        endif
        call add(l:out, printf('%s/ (%d)', l:top, l:tops[l:top]))
        for l:sub in sort(keys(l:subs))
            if strpart(l:sub, 0, strlen(l:top) + 1) !=# l:top . '/'
                continue
            endif
            if len(l:out) >= a:max_lines
                break
            endif
            call add(l:out, printf('  %s/ (%d)', l:sub, l:subs[l:sub]))
        endfor
    endfor
    return join(l:out, "\n")
endfunction
