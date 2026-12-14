" wplus/ai/suggest.vim — Ghost Text suggestion and smart tab engine

if exists('g:autoloaded_wplus_ai_suggest') | finish | endif
let g:autoloaded_wplus_ai_suggest = 1

let s:suggest_content = ''
let s:suggest_line = 0
let s:suggest_col = 0
let s:suggest_bufnr = 0
let s:suggest_timer = v:null
let s:suggest_changedtick = 0
let s:last_suggest_error = ''
let s:last_suggest_error_at = 0

function! wplus#ai#suggest#setup() abort
    if empty(prop_type_get('WplusAISuggest'))
        if !hlexists('WplusAISuggest')
            if hlexists('Comment')
                highlight default link WplusAISuggest Comment
            else
                highlight default WplusAISuggest ctermfg=244 guifg=#7c6f64
            endif
        endif
        call prop_type_add('WplusAISuggest', {'highlight': 'WplusAISuggest'})
    endif

    if g:wplus_ai_suggest_enabled
        call s:enable_autocmds()
    endif
endfunction

" TextChangedP is required: while the LSP popup is open Vim fires it instead
" of TextChangedI, so without it no suggestion was ever requested while the
" user typed through an auto-completion menu.
function! s:enable_autocmds() abort
    augroup WplusAISuggest
        autocmd!
        autocmd InsertLeave * call wplus#ai#suggest#dismiss()
        autocmd CursorMovedI * call s:on_cursor_moved()
        autocmd TextChangedI,TextChangedP * call s:on_text_changed()
    augroup END
endfunction

function! wplus#ai#suggest#show() abort
    let l:bufnr = s:suggest_bufnr

    if empty(prop_type_get('WplusAISuggest'))
        if !hlexists('WplusAISuggest')
            if hlexists('Comment')
                highlight default link WplusAISuggest Comment
            else
                highlight default WplusAISuggest ctermfg=244 guifg=#7c6f64
            endif
        endif
        call prop_type_add('WplusAISuggest', {'highlight': 'WplusAISuggest'})
    endif

    if bufloaded(l:bufnr)
        silent! call prop_remove({'type': 'WplusAISuggest', 'all': 1, 'bufnr': l:bufnr})
    endif

    if empty(s:suggest_content) | return | endif
    if !bufloaded(l:bufnr) | return | endif

    let l:lines = split(s:suggest_content, "\n", 1)
    let l:line = s:suggest_line
    let l:col  = s:suggest_col

    try
        if !empty(l:lines[0])
            call prop_add(l:line, l:col, {
                \ 'type': 'WplusAISuggest',
                \ 'bufnr': l:bufnr,
                \ 'text': l:lines[0],
                \ 'id': 1,
                \ })
        endif

        let l:i = 1
        while l:i < len(l:lines)
            let l:text = l:lines[l:i]
            if empty(l:text) | let l:text = ' ' | endif
            call prop_add(l:line, 0, {
                \ 'type': 'WplusAISuggest',
                \ 'bufnr': l:bufnr,
                \ 'text': l:text,
                \ 'text_align': 'below',
                \ 'id': 1 + l:i,
                \ })
            let l:i += 1
        endwhile

        redraw
    catch
        call s:suggest_debug('failed to render ghost text: ' . v:exception)
    endtry
endfunction

function! wplus#ai#suggest#dismiss() abort
    call s:stop_timer()
    call wplus#ai#http#cancel_suggest()
    call s:clear_suggestion()
endfunction

" Drop the visible suggestion but keep any in-flight request alive: its
" response can still be used if the user keeps typing the predicted text.
function! s:clear_suggestion() abort
    let l:bufnr = s:suggest_bufnr
    let s:suggest_content = ''
    let s:suggest_line = 0
    let s:suggest_col = 0
    let s:suggest_bufnr = 0
    if l:bufnr > 0 && bufloaded(l:bufnr)
        silent! call prop_remove({'type': 'WplusAISuggest', 'all': 1, 'bufnr': l:bufnr})
    endif
endfunction

function! s:stop_timer() abort
    if s:suggest_timer != v:null
        call timer_stop(s:suggest_timer)
        let s:suggest_timer = v:null
    endif
endfunction

" Return the part of a:content left after the user typed a:typed, '' when the
" suggestion was typed completely, or v:null when the input diverged.
function! s:advance(content, typed) abort
    if empty(a:typed)
        return a:content
    endif
    if strpart(a:content, 0, strlen(a:typed)) !=# a:typed
        return v:null
    endif
    return strpart(a:content, strlen(a:typed))
endfunction

" Text typed on the anchor line since (lnum, col), or v:null when the cursor
" left the line or moved before the anchor.
function! s:typed_since(lnum, col) abort
    if line('.') != a:lnum || col('.') < a:col
        return v:null
    endif
    return strpart(getline('.'), a:col - 1, col('.') - a:col)
endfunction

function! s:insert_text_at_cursor(content) abort
    let l:lines = split(wplus#ai#security#sanitize_text(a:content), "\n", 1)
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

" Accepting returns a <Cmd> call instead of the text itself. Replaying the
" text as typed keys ran autoindent on every <CR> (doubling indentation the
" model already produced) and triggered indentkeys/textwidth/abbreviations.
" The work happens in the <Cmd> call because, when keys arrive faster than
" Vim processes them, characters typed just before the accept key are not in
" the buffer yet while the <expr> mapping is evaluated.
function! s:accept_keys(mode) abort
    return "\<Cmd>call wplus#ai#suggest#apply_pending('" . a:mode . "')\<CR>"
endfunction

" Re-align the suggestion with the cursor. TextChangedI does not run for
" every key of fast or queued input, so the suggestion may still be anchored
" before text the user already typed. Returns 0 (and drops the suggestion)
" when it no longer matches.
function! s:sync_with_cursor() abort
    if empty(s:suggest_content)
        return 0
    endif
    if bufnr('%') != s:suggest_bufnr
        call s:clear_suggestion()
        return 0
    endif
    let l:typed = s:typed_since(s:suggest_line, s:suggest_col)
    let l:rest = type(l:typed) == v:t_string ? s:advance(s:suggest_content, l:typed) : v:null
    if type(l:rest) != v:t_string || empty(l:rest)
        call s:clear_suggestion()
        return 0
    endif
    let s:suggest_content = l:rest
    let s:suggest_col = col('.')
    return 1
endfunction

function! wplus#ai#suggest#accept() abort
    if empty(s:suggest_content)
        return "\<Tab>"
    endif
    return s:accept_keys('all')
endfunction

" Insert the whole suggestion ('all') or its next word ('word'). Runs from
" <Cmd>, where the buffer may be modified (an <expr> mapping is under
" textlock) and all previously typed keys have been applied.
function! wplus#ai#suggest#apply_pending(...) abort
    let l:mode = a:0 >= 1 ? a:1 : 'all'
    if !s:sync_with_cursor()
        return
    endif
    if l:mode ==# 'word'
        let l:text = s:take_word()
    elseif l:mode ==# 'line'
        let l:text = s:take_line()
    else
        let l:text = wplus#ai#security#sanitize_text(s:suggest_content)
        call wplus#ai#suggest#dismiss()
        call s:suggest_debug('suggestion accepted')
    endif
    if empty(l:text)
        return
    endif
    call s:insert_text_at_cursor(l:text)
    if !empty(s:suggest_content)
        " Word acceptance: re-anchor the remaining suggestion at the cursor.
        let s:suggest_line = line('.')
        let s:suggest_col = col('.')
        let s:suggest_bufnr = bufnr('%')
        let s:suggest_changedtick = b:changedtick
        call wplus#ai#suggest#show()
    endif
endfunction

function! wplus#ai#suggest#accept_insert() abort
    if mode() =~# 'i' && !s:sync_with_cursor()
        return
    endif
    if empty(s:suggest_content)
        return
    endif
    let l:content = wplus#ai#security#sanitize_text(s:suggest_content)
    call wplus#ai#suggest#dismiss()
    if mode() =~# 'i'
        call s:insert_text_at_cursor(l:content)
    else
        call append(line('.'), split(l:content, "\n", 1))
    endif
    call s:suggest_debug('suggestion accepted (insert)')
endfunction

function! wplus#ai#suggest#smart_tab() abort
    if wplus#ai#suggest#has_suggestion()
        return wplus#ai#suggest#accept()
    endif
    if pumvisible()
        return "\<C-n>"
    endif
    return "\<Tab>"
endfunction

function! wplus#ai#suggest#has_suggestion() abort
    return !empty(s:suggest_content)
endfunction

" Split off the next word (including leading whitespace/newlines) and keep
" the rest as the active suggestion. Returns '' when nothing is left.
function! s:take_word() abort
    let l:match = matchlist(s:suggest_content, '\m^\(\_s*\S\+\)\(\s\?\)\(\_.*\)$')
    if empty(l:match)
        call wplus#ai#suggest#dismiss()
        return ''
    endif
    let l:word = wplus#ai#security#sanitize_text(l:match[1] . l:match[2])
    let l:rest = l:match[3]
    if empty(l:rest)
        call wplus#ai#suggest#dismiss()
    else
        let s:suggest_content = l:rest
    endif
    call s:suggest_debug('accepted word: ' . l:word)
    return l:word
endfunction

function! wplus#ai#suggest#accept_word() abort
    if empty(s:suggest_content)
        return ''
    endif
    return s:accept_keys('word')
endfunction

function! wplus#ai#suggest#accept_insert_word() abort
    if empty(s:suggest_content) || mode() !~# 'i'
        return
    endif
    call wplus#ai#suggest#apply_pending('word')
endfunction

function! s:take_line() abort
    if empty(s:suggest_content)
        return ''
    endif
    let l:nl = stridx(s:suggest_content, "\n")
    if l:nl == -1
        let l:line = wplus#ai#security#sanitize_text(s:suggest_content)
        call wplus#ai#suggest#dismiss()
        return l:line
    elseif l:nl == 0
        let l:nl2 = stridx(s:suggest_content, "\n", 1)
        if l:nl2 == -1
            let l:line = wplus#ai#security#sanitize_text(s:suggest_content)
            call wplus#ai#suggest#dismiss()
            return l:line
        endif
        let l:line = wplus#ai#security#sanitize_text(strpart(s:suggest_content, 0, l:nl2))
        let s:suggest_content = strpart(s:suggest_content, l:nl2)
        return l:line
    endif
    let l:line = wplus#ai#security#sanitize_text(strpart(s:suggest_content, 0, l:nl))
    let s:suggest_content = strpart(s:suggest_content, l:nl)
    return l:line
endfunction

function! wplus#ai#suggest#accept_line() abort
    if empty(s:suggest_content)
        return ''
    endif
    return s:accept_keys('line')
endfunction

function! wplus#ai#suggest#accept_insert_line() abort
    if empty(s:suggest_content) || mode() !~# 'i'
        return
    endif
    call wplus#ai#suggest#apply_pending('line')
endfunction

function! wplus#ai#suggest#toggle() abort
    let g:wplus_ai_suggest_enabled = !g:wplus_ai_suggest_enabled
    if g:wplus_ai_suggest_enabled
        call wplus#util#info_msg('ai', 'Ghost Text suggestions enabled')
        call s:enable_autocmds()
    else
        call wplus#util#info_msg('ai', 'Ghost Text suggestions disabled')
        call wplus#ai#suggest#dismiss()
        augroup WplusAISuggest
            autocmd!
        augroup END
    endif
endfunction

function! s:handoff_lsp_popup() abort
    if !pumvisible()
        return 1
    endif
    " A manually requested popup, or one where the user already selected an
    " item, belongs to the user. An untouched auto-triggered popup is only a
    " preview: when the user pauses, hand control to ghost text instead of
    " keeping both completion UIs active at once.
    if !get(b:, 'wplus_lsp_completion_auto', 0)
        return 0
    endif
    if get(complete_info(['selected']), 'selected', -1) >= 0
        return 0
    endif
    call feedkeys("\<C-e>", 'nx')
    if pumvisible()
        return 0
    endif
    let b:wplus_lsp_completion_auto = 0
    return 1
endfunction

" Completing from the middle of an identifier produces poor suggestions that
" are then appended in front of the existing word.
function! s:cursor_mid_word(text, col) abort
    let l:next = matchstr(strpart(a:text, a:col - 1), '^.')
    return !empty(l:next) && l:next =~# '\m\k'
endfunction

function! s:on_suggest_timer(timer) abort
    if mode() !~# '^i' || bufnr('%') != s:suggest_bufnr || get(b:, 'wplus_largefile', 0)
        return
    endif
    if b:changedtick != s:suggest_changedtick || line('.') != s:suggest_line || col('.') != s:suggest_col
        return
    endif
    if s:cursor_mid_word(getline('.'), col('.'))
        call s:suggest_debug('skipped: cursor inside a word')
        return
    endif
    if wplus#ai#context#is_in_comment()
        return
    endif
    if !s:handoff_lsp_popup()
        return
    endif

    let l:prefix = wplus#ai#context#get_prefix(s:suggest_line, s:suggest_col, g:wplus_ai_suggest_context_lines)
    let l:suffix = wplus#ai#context#get_suffix(s:suggest_line, s:suggest_col, g:wplus_ai_suggest_suffix_lines)

    if wplus#ai#security#reject_sensitive(l:prefix . "\n" . l:suffix)
        return
    endif

    if empty(trim(l:prefix)) && empty(trim(l:suffix))
        call s:suggest_debug('skipped empty context')
        return
    endif

    let s:request_started_at = reltime()
    call wplus#ai#http#send_suggest_request(l:prefix, l:suffix, '', function('s:on_suggest_complete'))
endfunction

let s:request_started_at = []

function! s:on_suggest_complete(request, json) abort
    if mode() !~# '^i'
        return
    endif
    call s:handle_suggest_response(a:request, a:json)
endfunction

function! s:handle_suggest_response(request, json) abort
    if bufnr('%') != get(a:request, 'bufnr', -1)
        return
    endif
    if !empty(s:request_started_at)
        call s:suggest_debug(printf('response in %dms', float2nr(reltimefloat(reltime(s:request_started_at)) * 1000)))
    endif
    " The user may have kept typing while the request was in flight. The
    " response is still valid when the line before the anchor is unchanged
    " and everything typed since matches the start of the suggestion.
    let l:typed = s:typed_since(get(a:request, 'line', -1), get(a:request, 'col', -1))
    if type(l:typed) != v:t_string
        \ || strpart(getline('.'), 0, a:request.col - 1) !=# matchstr(get(a:request, 'prefix', ''), '[^\n]*$')
        call s:suggest_debug('dropped stale suggestion response')
        return
    endif
    if get(a:request, 'fim', 0)
        let l:content = get(a:json, 'response', '')
    else
        let l:content = wplus#ai#provider#extract_content(a:json)
    endif

    if empty(l:content)
        let l:error_msg = wplus#ai#provider#extract_error(a:json)
        if wplus#ai#provider#is_fim_unsupported_error(l:error_msg)
            " Capability is model-specific. Remember it for this model instead
            " of disabling FIM globally (a later model may support it).
            call wplus#ai#provider#mark_fim_unsupported(get(a:request, 'model', wplus#ai#provider#get_completion_model()))
            call s:suggest_debug('model does not support FIM; retrying with chat')
            if line('.') == a:request.line && col('.') == a:request.col && bufnr('%') == a:request.bufnr
                let l:prefix = wplus#ai#context#get_prefix(a:request.line, a:request.col, g:wplus_ai_suggest_context_lines)
                let l:suffix = wplus#ai#context#get_suffix(a:request.line, a:request.col, g:wplus_ai_suggest_suffix_lines)
                call wplus#ai#http#send_suggest_request(l:prefix, l:suffix, '', function('s:on_suggest_complete'))
            endif
        elseif !empty(l:error_msg)
            call s:suggest_debug('api error: ' . l:error_msg)
            call s:report_suggest_error(l:error_msg)
        else
            call s:suggest_debug('no suggestion content in response')
        endif
        return
    endif

    let l:content = wplus#ai#security#trim_suggest_content(
        \ l:content, get(a:request, 'suffix', ''), get(a:request, 'prefix', ''))
    if empty(l:content)
        if s:suggest_timer is v:null
            call wplus#ai#suggest#dismiss()
        else
            call s:clear_suggestion()
        endif
        return
    endif
    let l:max_lines = get(g:, 'wplus_ai_suggest_max_lines', 5)
    let l:lines = split(l:content, "\n", 1)
    if len(l:lines) > l:max_lines
        let l:content = join(l:lines[:l:max_lines - 1], "\n")
    endif

    let l:rest = s:advance(l:content, l:typed)
    if type(l:rest) != v:t_string || empty(l:rest)
        call s:suggest_debug('dropped suggestion that no longer matches the input')
        return
    endif
    if !s:handoff_lsp_popup()
        return
    endif
    call s:stop_timer()
    let s:suggest_content = l:rest
    let s:suggest_line = line('.')
    let s:suggest_col = col('.')
    let s:suggest_bufnr = bufnr('%')
    let s:suggest_changedtick = b:changedtick
    call wplus#ai#suggest#show()
endfunction

" timer_start() requires integer milliseconds. A Float value (e.g.
" g:wplus_ai_suggest_delay = 500.0) would raise E805 "Using a Float as a
" Number"; a numeric String is also coerced so the timer is always scheduled.
" The delay is intentionally constant: growing it after fast typing only
" postponed the suggestion at the exact moment the user paused.
function! s:normalize_suggest_delay() abort
    let l:delay = g:wplus_ai_suggest_delay
    if type(l:delay) == v:t_float
        return float2nr(l:delay)
    elseif type(l:delay) == v:t_number
        return l:delay
    endif
    return str2nr(l:delay)
endfunction

function! s:on_text_changed() abort
    if !g:wplus_ai_suggest_enabled || get(b:, 'wplus_largefile', 0)
        return
    endif
    call s:stop_timer()

    " Type-through: keep the suggestion while the user types exactly what it
    " predicts, instead of discarding it and waiting for a new round trip.
    if !empty(s:suggest_content) && bufnr('%') == s:suggest_bufnr
        let l:typed = s:typed_since(s:suggest_line, s:suggest_col)
        let l:rest = type(l:typed) == v:t_string ? s:advance(s:suggest_content, l:typed) : v:null
        if type(l:rest) == v:t_string && !empty(l:rest)
            let s:suggest_content = l:rest
            let s:suggest_col = col('.')
            let s:suggest_changedtick = b:changedtick
            call wplus#ai#suggest#show()
            return
        endif
    endif

    call s:clear_suggestion()
    let s:suggest_line = line('.')
    let s:suggest_col = col('.')
    let s:suggest_bufnr = bufnr('%')
    let s:suggest_changedtick = b:changedtick
    let s:suggest_timer = timer_start(s:normalize_suggest_delay(), function('s:on_suggest_timer'))
endfunction

function! s:on_cursor_moved() abort
    if empty(s:suggest_content)
        return
    endif
    if bufnr('%') != s:suggest_bufnr || line('.') != s:suggest_line || col('.') != s:suggest_col
        call wplus#ai#suggest#dismiss()
    endif
endfunction

function! s:suggest_debug(message) abort
    if g:wplus_ai_suggest_debug
        call wplus#util#info_msg('ai', '[suggest] ' . a:message)
    endif
endfunction

function! s:report_suggest_error(message) abort
    let l:now = localtime()
    if a:message ==# s:last_suggest_error && (l:now - s:last_suggest_error_at) < 3
        return
    endif
    let s:last_suggest_error = a:message
    let s:last_suggest_error_at = l:now
    call wplus#util#error_msg('ai', a:message)
endfunction

function! wplus#ai#suggest#set_test_content(content) abort
    let s:suggest_content = a:content
    let s:suggest_line = line('.')
    let s:suggest_col = col('.')
    let s:suggest_bufnr = bufnr('%')
endfunction

function! wplus#ai#suggest#_test_on_text_changed() abort
    call s:on_text_changed()
endfunction

function! wplus#ai#suggest#_test_on_cursor_moved() abort
    call s:on_cursor_moved()
endfunction

function! wplus#ai#suggest#_test_compute_delay() abort
    return s:normalize_suggest_delay()
endfunction

function! wplus#ai#suggest#_test_advance(content, typed) abort
    return s:advance(a:content, a:typed)
endfunction

function! wplus#ai#suggest#_test_content() abort
    return s:suggest_content
endfunction

function! wplus#ai#suggest#_test_mid_word(lnum, col) abort
    return s:cursor_mid_word(getline(a:lnum), a:col)
endfunction

function! wplus#ai#suggest#_test_has_pending_timer() abort
    return s:suggest_timer isnot v:null
endfunction

function! wplus#ai#suggest#_test_handle_suggest_response(request, json) abort
    call s:handle_suggest_response(a:request, a:json)
endfunction
