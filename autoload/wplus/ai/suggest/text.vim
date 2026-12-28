" wplus/ai/suggest/text.vim — Pure Ghost Text editing/timing helpers

if exists('g:autoloaded_wplus_ai_suggest_text') | finish | endif
let g:autoloaded_wplus_ai_suggest_text = 1

function! wplus#ai#suggest#text#advance(content, typed) abort
    if empty(a:typed)
        return a:content
    endif
    if strpart(a:content, 0, strlen(a:typed)) !=# a:typed
        return v:null
    endif
    return strpart(a:content, strlen(a:typed))
endfunction

function! wplus#ai#suggest#text#typed_since(lnum, col) abort
    if line('.') != a:lnum || col('.') < a:col
        return v:null
    endif
    return strpart(getline('.'), a:col - 1, col('.') - a:col)
endfunction

function! wplus#ai#suggest#text#insert_text_at_cursor(content) abort
    let l:lines = split(wplus#ai#security#sanitize_text(a:content), "\\m\n", 1)
    if empty(l:lines) | return | endif
    let l:lnum = line('.')
    let l:byte = col('.') - 1
    let l:current = getline(l:lnum)
    let l:prefix = strpart(l:current, 0, l:byte)
    let l:suffix = strpart(l:current, l:byte)
    let l:replacement = copy(l:lines)
    let l:replacement[0] = l:prefix . l:replacement[0]
    let l:replacement[-1] .= l:suffix
    call setline(l:lnum, l:replacement[0])
    if len(l:replacement) > 1
        call appendbufline(bufnr('%'), l:lnum, l:replacement[1:])
    endif
    call cursor(l:lnum + len(l:replacement) - 1, strlen(l:replacement[-1]) - strlen(l:suffix) + 1)
endfunction

function! wplus#ai#suggest#text#accept_keys(mode) abort
    return "\<Cmd>call wplus#ai#suggest#apply_pending('" . a:mode . "')\<CR>"
endfunction

function! wplus#ai#suggest#text#normalize_suggest_delay() abort
    let l:delay = g:wplus_ai_suggest_delay
    if type(l:delay) == v:t_float
        return float2nr(l:delay)
    elseif type(l:delay) == v:t_number
        return l:delay
    endif
    return str2nr(l:delay)
endfunction

function! wplus#ai#suggest#text#cursor_mid_word(text, col) abort
    let l:next = matchstr(strpart(a:text, a:col - 1), '\m^.')
    return !empty(l:next) && l:next =~# '\m\k'
endfunction
