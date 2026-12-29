" wplus/ai/project_context/rank.vim — Symbol ranking for repository context

if exists('g:autoloaded_wplus_ai_project_context_rank') | finish | endif
let g:autoloaded_wplus_ai_project_context_rank = 1

let s:kind_bonus = {
    \ 'class': 2.0, 'struct': 2.0, 'interface': 2.0, 'trait': 2.0,
    \ 'type': 2.0, 'enum': 2.0, 'namespace': 1.0, 'impl': 1.5,
    \ 'def': 1.0, 'func': 1.0, 'fn': 1.0, 'function': 1.0, 'method': 1.0,
    \ 'const': 0.5, 'var': 0.5,
    \ }

let s:MAX_CANDIDATES_PER_TOKEN = 300
let s:MAX_FILE_SYMBOLS = 12

" Query tokens are lowercase identifier words without language stopwords.
function! wplus#ai#project_context#rank#tokenize(text) abort
    let l:out = {}
    for l:tok in wplus#ai#project_context#similarity#split_words(a:text)
        if wplus#ai#project_context#similarity#is_stopword(l:tok)
            continue
        endif
        let l:out[l:tok] = 1
    endfor
    return l:out
endfunction

function! wplus#ai#project_context#rank#token_weight(token, index) abort
    let l:total = get(a:index, 'symbol_count', 0)
    let l:df = get(get(a:index, 'token_df', {}), a:token, 0)
    return 1.0 + log(1.0 + (l:total > 0 ? l:total : 1.0) / (1.0 + l:df))
endfunction

function! s:top_dir(rel) abort
    let l:idx = stridx(a:rel, '/')
    return l:idx > 0 ? strpart(a:rel, 0, l:idx) : ''
endfunction

function! s:score_one(rel, sym, query, index, ctx) abort
    let l:raw = get(a:sym, 'name', '')
    let l:name = tolower(l:raw)
    let l:name_score = 0.0
    if !empty(l:name)
        for l:w in wplus#ai#project_context#similarity#split_words(l:raw)
            if has_key(a:query, l:w)
                let l:name_score += 6.0 * wplus#ai#project_context#rank#token_weight(l:w, a:index)
            endif
        endfor
        if has_key(a:query, l:name)
            let l:name_score += 6.0 * wplus#ai#project_context#rank#token_weight(l:name, a:index)
        endif
        if l:name_score == 0.0
            for l:qk in keys(a:query)
                if len(l:qk) >= 3 && (stridx(l:name, l:qk) >= 0 || stridx(l:qk, l:name) >= 0)
                    let l:name_score += 1.5 * wplus#ai#project_context#rank#token_weight(l:qk, a:index)
                    break
                endif
            endfor
        endif
    endif

    let l:file_score = 0.0
    let l:cur_dir = fnamemodify(a:ctx.cur_rel, ':h')
    let l:dir = fnamemodify(a:rel, ':h')
    if a:rel ==# a:ctx.cur_rel
        let l:file_score -= 1.0
    elseif l:dir ==# l:cur_dir
        let l:file_score += 2.0
    elseif !empty(s:top_dir(a:rel)) && s:top_dir(a:rel) ==# s:top_dir(a:ctx.cur_rel)
        let l:file_score += 1.0
    endif
    if has_key(a:ctx.imports, a:rel)
        let l:file_score += 8.0
    elseif has_key(a:ctx.transitive, a:rel)
        let l:file_score += 4.0
    endif
    if has_key(a:ctx.reverse, a:rel)
        let l:file_score += 6.0
    endif
    if has_key(a:ctx.changed, a:rel)
        let l:file_score += 4.0
    endif
    if has_key(a:ctx.recent, a:rel)
        let l:file_score += 3.0
    endif
    let l:path_hits = 0
    for l:w in wplus#ai#project_context#similarity#split_words(a:rel)
        if has_key(a:query, l:w) && l:path_hits < 3
            let l:file_score += 1.0
            let l:path_hits += 1
        endif
    endfor

    let l:kind_score = get(s:kind_bonus, tolower(get(a:sym, 'kind', '')), 0.0)
    return {
        \ 'score': l:name_score + l:file_score + l:kind_score,
        \ 'name_score': l:name_score,
        \ 'file_score': l:file_score,
        \ }
endfunction

function! s:add_candidate(seen, rel, sym, query, index, ctx, out) abort
    let l:key = a:rel . ':' . get(a:sym, 'lnum', 0) . ':' . get(a:sym, 'name', '')
    if has_key(a:seen, l:key)
        return
    endif
    let a:seen[l:key] = 1
    let l:sc = s:score_one(a:rel, a:sym, a:query, a:index, a:ctx)
    if (l:sc.name_score <= 0.0 && l:sc.file_score < 6.0) || l:sc.score <= 0.0
        return
    endif
    call add(a:out, {
        \ 'path': a:rel,
        \ 'name': get(a:sym, 'name', ''),
        \ 'kind': get(a:sym, 'kind', ''),
        \ 'lnum': get(a:sym, 'lnum', 0),
        \ 'score': l:sc.score,
        \ })
endfunction

function! s:cmp_cand(a, b) abort
    if a:a.score != a:b.score
        return a:a.score > a:b.score ? -1 : 1
    endif
    if a:a.path !=# a:b.path
        return a:a.path <# a:b.path ? -1 : 1
    endif
    return a:a.lnum == a:b.lnum ? 0 : (a:a.lnum < a:b.lnum ? -1 : 1)
endfunction

" Find the highest-scoring repository symbols for a query. The token index
" keeps this proportional to matching symbols instead of the whole repository.
function! wplus#ai#project_context#rank#find(index, query, ctx, limit) abort
    if empty(get(a:index, 'files', {})) || empty(a:query) || a:limit <= 0
        return []
    endif
    let l:seen = {}
    let l:out = []
    let l:token_index = get(a:index, 'token_index', {})
    for l:tok in keys(a:query)
        let l:entries = get(l:token_index, l:tok, [])
        for l:item in l:entries[:s:MAX_CANDIDATES_PER_TOKEN - 1]
            let l:sym = {'lnum': l:item[1], 'name': l:item[2], 'kind': l:item[3]}
            call s:add_candidate(l:seen, l:item[0], l:sym, a:query, a:index, a:ctx, l:out)
        endfor
    endfor

    " Connected files (imports, reverse imports, VCS, recent edits) contribute
    " their declarations even when the name does not overlap the query yet.
    let l:connected = {}
    for l:rel in keys(a:ctx.imports) + keys(a:ctx.reverse) + keys(a:ctx.changed) + keys(a:ctx.recent)
        if !has_key(l:connected, l:rel)
            let l:connected[l:rel] = 1
        endif
    endfor
    for l:rel in keys(l:connected)
        let l:path_hit = 0
        for l:w in wplus#ai#project_context#similarity#split_words(l:rel)
            if has_key(a:query, l:w)
                let l:path_hit = 1
                break
            endif
        endfor
        if !l:path_hit
            continue
        endif
        let l:entry = get(get(a:index, 'files', {}), l:rel, {})
        let l:count = 0
        for l:sym in get(l:entry, 'symbols', [])
            if l:count >= s:MAX_FILE_SYMBOLS
                break
            endif
            call s:add_candidate(l:seen, l:rel, l:sym, a:query, a:index, a:ctx, l:out)
            let l:count += 1
        endfor
    endfor

    call sort(l:out, function('s:cmp_cand'))
    return l:out[:a:limit - 1]
endfunction
