" wplus/ai/project_context/similarity.vim — Project context similarity helpers

if exists('g:autoloaded_wplus_ai_project_context_similarity') | finish | endif
let g:autoloaded_wplus_ai_project_context_similarity = 1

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

function! wplus#ai#project_context#similarity#fit_budget(text, max_chars) abort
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

function! wplus#ai#project_context#similarity#is_stopword(word) abort
    return has_key(s:STOPWORDS, tolower(a:word))
endfunction

" Split identifiers into lowercase words (snake_case and camelCase aware).
" Order is preserved and duplicates are kept so callers can score by name.
function! wplus#ai#project_context#similarity#split_words(text) abort
    let l:s = substitute(a:text, '\m[^A-Za-z0-9_]\+', '_', 'g')
    let l:s = substitute(l:s, '\m\C\([a-z0-9]\)\([A-Z]\)', '\1_\2', 'g')
    let l:s = substitute(l:s, '\m\C\([A-Z]\+\)\([A-Z][a-z]\)', '\1_\2', 'g')
    let l:out = []
    for l:part in split(tolower(l:s), '_')
        if empty(l:part) || len(l:part) < 2
            continue
        endif
        call add(l:out, l:part)
    endfor
    return l:out
endfunction

function! wplus#ai#project_context#similarity#tokenize(text) abort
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

function! wplus#ai#project_context#similarity#jaccard_score(set_a, set_b) abort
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

function! wplus#ai#project_context#similarity#cmp_lastused(a, b) abort
    let l:la = get(a:a, 'lastused', 0)
    let l:lb = get(a:b, 'lastused', 0)
    return l:la < l:lb ? 1 : (l:la > l:lb ? -1 : 0)
endfunction

function! wplus#ai#project_context#similarity#cmp_score_desc(a, b) abort
    return a:a.score < a:b.score ? 1 : (a:a.score > a:b.score ? -1 : 0)
endfunction
