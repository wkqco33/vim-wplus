" wplus/ai/suggest/render.vim — Ghost Text text-property rendering (no engine state)
" (renders explicit content/buffer/position passed by ai/suggest.vim)

if exists('g:autoloaded_wplus_ai_suggest_render') | finish | endif
let g:autoloaded_wplus_ai_suggest_render = 1

function! wplus#ai#suggest#render#ensure_ui() abort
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
endfunction

function! wplus#ai#suggest#render#clear(bufnr) abort
    if a:bufnr > 0 && bufloaded(a:bufnr)
        silent! call prop_remove({'type': 'WplusAISuggest', 'all': 1, 'bufnr': a:bufnr})
    endif
endfunction

function! wplus#ai#suggest#render#show(content, bufnr, line, col) abort
    call wplus#ai#suggest#render#ensure_ui()
    let l:bufnr = a:bufnr
    call wplus#ai#suggest#render#clear(l:bufnr)
    if empty(a:content) || !bufloaded(l:bufnr) | return | endif

    let l:lines = split(a:content, "\\m\n", 1)
    let l:line = a:line
    let l:col = a:col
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
        call wplus#log#log('debug', 'ai', 'ghost text render failed: ' . v:exception)
        if g:wplus_ai_suggest_debug
            call wplus#util#info_msg('ai', '[suggest] failed to render ghost text: ' . v:exception)
        endif
    endtry
endfunction
