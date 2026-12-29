" wplus/lsp/diagnostics.vim — LSP diagnostics helpers

if exists('g:autoloaded_wplus_lsp_diagnostics') | finish | endif
let g:autoloaded_wplus_lsp_diagnostics = 1

function! wplus#lsp#diagnostics#diag_style(sev) abort
    if a:sev == 1
        return {'sign': 'WplusLspError', 'type': 'WplusLspDiagErr', 'vtype': 'WplusLspVirtErr', 'key': 'error', 'hl': 'ErrorMsg', 'label': 'Error'}
    elseif a:sev == 2
        return {'sign': 'WplusLspWarn',  'type': 'WplusLspDiagWarn', 'vtype': 'WplusLspVirtWarn', 'key': 'warning', 'hl': 'WarningMsg', 'label': 'Warn'}
    elseif a:sev == 3
        return {'sign': 'WplusLspInfo',  'type': 'WplusLspDiagInfo', 'vtype': 'WplusLspVirtInfo', 'key': 'info', 'hl': 'None', 'label': 'Info'}
    else
        return {'sign': 'WplusLspHint',  'type': 'WplusLspDiagHint', 'vtype': 'WplusLspVirtHint', 'key': 'hint', 'hl': 'None', 'label': 'Hint'}
    endif
endfunction

function! wplus#lsp#diagnostics#define_signs() abort
    call sign_define('WplusLspError', {'text': 'E', 'texthl': 'ErrorMsg'})
    call sign_define('WplusLspWarn',  {'text': 'W', 'texthl': 'WarningMsg'})
    call sign_define('WplusLspInfo',  {'text': 'I', 'texthl': 'None'})
    call sign_define('WplusLspHint',  {'text': 'H', 'texthl': 'None'})

    if has('textprop')
        if empty(prop_type_get('WplusLspDiagErr'))
            call prop_type_add('WplusLspDiagErr', {'highlight': 'WplusDiagError'})
        endif
        if empty(prop_type_get('WplusLspDiagWarn'))
            call prop_type_add('WplusLspDiagWarn', {'highlight': 'WplusDiagWarn'})
        endif
        if empty(prop_type_get('WplusLspDiagInfo'))
            call prop_type_add('WplusLspDiagInfo', {'highlight': 'WplusDiagInfo'})
        endif
        if empty(prop_type_get('WplusLspDiagHint'))
            call prop_type_add('WplusLspDiagHint', {'highlight': 'WplusDiagHint'})
        endif
        if empty(prop_type_get('WplusLspVirtErr'))
            silent! call prop_type_add('WplusLspVirtErr', {'highlight': 'WplusDiagError'})
        endif
        if empty(prop_type_get('WplusLspVirtWarn'))
            silent! call prop_type_add('WplusLspVirtWarn', {'highlight': 'WplusDiagWarn'})
        endif
        if empty(prop_type_get('WplusLspVirtInfo'))
            silent! call prop_type_add('WplusLspVirtInfo', {'highlight': 'WplusDiagInfo'})
        endif
        if empty(prop_type_get('WplusLspVirtHint'))
            silent! call prop_type_add('WplusLspVirtHint', {'highlight': 'WplusDiagHint'})
        endif
        if empty(prop_type_get('WplusLspInlay'))
            silent! call prop_type_add('WplusLspInlay', {'highlight': 'WplusDiagHint'})
        endif
        if empty(prop_type_get('WplusLspHighlight'))
            silent! call prop_type_add('WplusLspHighlight', {'highlight': 'WplusIlluminate'})
        endif
    endif
endfunction

function! wplus#lsp#diagnostics#clear_virtual_diags(bufnr) abort
    if !has('textprop') || a:bufnr <= 0 || !bufexists(a:bufnr) | return | endif
    for l:pt in ['WplusLspVirtErr', 'WplusLspVirtWarn', 'WplusLspVirtInfo', 'WplusLspVirtHint']
        silent! call prop_remove({'type': l:pt, 'bufnr': a:bufnr, 'all': v:true})
    endfor
endfunction

function! wplus#lsp#diagnostics#render_virtual_diags(bufnr, diag_map) abort
    if !has('textprop') || !get(g:, 'wplus_lsp_virtual_diag', 1)
        return
    endif
    if a:bufnr <= 0 || !bufloaded(a:bufnr) || getbufvar(a:bufnr, 'wplus_largefile', 0)
        return
    endif
    call wplus#lsp#diagnostics#clear_virtual_diags(a:bufnr)
    let l:max_lnum = len(getbufline(a:bufnr, 1, '$'))
    let l:lnums = sort(map(keys(a:diag_map), 'str2nr(v:val)'), 'n')
    for l:lnum in l:lnums
        if l:lnum < 1 || l:lnum > l:max_lnum | continue | endif
        let l:entries = get(a:diag_map, l:lnum, get(a:diag_map, string(l:lnum), []))
        if empty(l:entries) | continue | endif
        let l:best = l:entries[0]
        let l:best_sev = get(l:best, 'sev', 4)
        for l:e in l:entries[1 :]
            let l:sev = get(l:e, 'sev', 4)
            if l:sev < l:best_sev
                let l:best = l:e
                let l:best_sev = l:sev
            endif
        endfor
        let l:first_line = trim(get(split(get(l:best, 'msg', ''), "\\m\n"), 0, ''))
        if empty(l:first_line) | continue | endif
        let l:st = wplus#lsp#diagnostics#diag_style(l:best_sev)
        let l:label = wplus#util#fit_display(l:first_line, 60)
        try
            call prop_add(l:lnum, 0, {
                \ 'bufnr': a:bufnr,
                \ 'type': l:st.vtype,
                \ 'text': '  ● ' . l:label,
                \ 'text_align': 'after',
                \ })
        catch
            call wplus#log#log('debug', 'lsp', 'virtual diagnostic prop_add failed: ' . v:exception)
        endtry
    endfor
endfunction

function! wplus#lsp#diagnostics#show_inlay_hints(result, ...) abort
    if !has('textprop') || empty(a:result) | return | endif
    let l:req = a:0 ? a:1 : {}
    let l:bufnr = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if l:bufnr <= 0 || !bufloaded(l:bufnr) | return | endif
    silent! call prop_remove({'type': 'WplusLspInlay', 'bufnr': l:bufnr, 'all': v:true})
    let l:items = type(a:result) == v:t_list ? a:result : (type(a:result) == v:t_dict ? get(a:result, 'items', []) : [])
    if type(l:items) != v:t_list | return | endif
    let l:buf_lines = getbufline(l:bufnr, 1, '$')
    let l:max_lnum = len(l:buf_lines)
    for l:hint in l:items
        if type(l:hint) != v:t_dict | continue | endif
        let l:pos = get(l:hint, 'position', {})
        if type(l:pos) != v:t_dict || empty(l:pos) | continue | endif
        let l:lnum = get(l:pos, 'line', 0) + 1
        if l:lnum < 1 || l:lnum > l:max_lnum | continue | endif
        let l:line_text = l:buf_lines[l:lnum - 1]
        let l:col = min([wplus#lsp#protocol#lsp_character_to_col(l:line_text, get(l:pos, 'character', 0)), strlen(l:line_text) + 1])
        let l:raw_label = get(l:hint, 'label', '')
        let l:text = ''
        if type(l:raw_label) == v:t_string
            let l:text = l:raw_label
        elseif type(l:raw_label) == v:t_list
            let l:parts = []
            for l:part in l:raw_label
                if type(l:part) == v:t_dict
                    call add(l:parts, get(l:part, 'value', ''))
                elseif type(l:part) == v:t_string
                    call add(l:parts, l:part)
                endif
            endfor
            let l:text = join(l:parts, '')
        endif
        if empty(l:text) | continue | endif
        if get(l:hint, 'paddingLeft', v:false) | let l:text = ' ' . l:text | endif
        if get(l:hint, 'paddingRight', v:false) | let l:text = l:text . ' ' | endif

        silent! call prop_add(l:lnum, l:col, {
            \ 'bufnr': l:bufnr,
            \ 'type': 'WplusLspInlay',
            \ 'text': l:text,
            \ 'text_align': 'inline',
            \ })
    endfor
endfunction

function! wplus#lsp#diagnostics#show_document_highlights(result, ...) abort
    if !has('textprop') || empty(a:result) || type(a:result) != v:t_list | return | endif
    let l:req = a:0 ? a:1 : {}
    let l:bufnr = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if l:bufnr <= 0 || !bufloaded(l:bufnr) | return | endif
    silent! call prop_remove({'type': 'WplusLspHighlight', 'bufnr': l:bufnr, 'all': v:true})
    let l:buf_lines = getbufline(l:bufnr, 1, '$')
    let l:max_lnum = len(l:buf_lines)
    for l:hl in a:result
        if type(l:hl) != v:t_dict | continue | endif
        let l:range = get(l:hl, 'range', {})
        if type(l:range) != v:t_dict || empty(l:range) | continue | endif
        let l:sl = get(get(l:range, 'start', {}), 'line', 0) + 1
        let l:el = get(get(l:range, 'end', {}), 'line', 0) + 1
        if l:sl < 1 || l:sl > l:max_lnum | continue | endif
        let l:el = min([max([l:sl, l:el]), l:max_lnum])
        let l:s_text = l:buf_lines[l:sl - 1]
        let l:e_text = l:buf_lines[l:el - 1]
        let l:sc = min([wplus#lsp#protocol#lsp_character_to_col(l:s_text, get(get(l:range, 'start', {}), 'character', 0)), strlen(l:s_text) + 1])
        let l:ec = min([wplus#lsp#protocol#lsp_character_to_col(l:e_text, get(get(l:range, 'end', {}), 'character', 0)), strlen(l:e_text) + 1])
        if l:el == l:sl && l:ec <= l:sc | continue | endif
        silent! call prop_add(l:sl, l:sc, {
            \ 'bufnr': l:bufnr,
            \ 'end_lnum': l:el,
            \ 'end_col': l:ec,
            \ 'type': 'WplusLspHighlight',
            \ })
    endfor
endfunction

function! wplus#lsp#diagnostics#do_update_diagnostics(ft, params) abort
    let l:uri = get(a:params, 'uri', '')
    if empty(l:uri) | return | endif
    let l:path = wplus#lsp#protocol#decode_uri_path(l:uri)
    let l:bufnr = bufnr(l:path)
    if l:bufnr == -1 || !bufloaded(l:bufnr) | return | endif

    call sign_unplace('wplus_lsp', {'buffer': l:bufnr})
    if has('textprop')
        for l:pt in ['WplusLspDiagErr', 'WplusLspDiagWarn', 'WplusLspDiagInfo', 'WplusLspDiagHint']
            silent! call prop_remove({'type': l:pt, 'bufnr': l:bufnr, 'all': v:true})
        endfor
    endif
    call wplus#lsp#diagnostics#clear_virtual_diags(l:bufnr)

    let l:buf_lines  = getbufline(l:bufnr, 1, '$')
    let l:max_lnum   = max([1, len(l:buf_lines)])
    let l:diag_map   = {}
    let l:counts     = {'error': 0, 'warning': 0, 'info': 0, 'hint': 0}
    let l:seen_signs = {}
    let l:diags      = type(get(a:params, 'diagnostics', [])) == v:t_list ? a:params.diagnostics : []

    for l:d in l:diags
        if type(l:d) != v:t_dict | continue | endif
        let l:range = get(l:d, 'range', {})
        if type(l:range) != v:t_dict | continue | endif
        let l:start = get(l:range, 'start', {})
        let l:end   = get(l:range, 'end', {})
        if type(l:start) != v:t_dict | continue | endif

        let l:lnum = min([max([1, get(l:start, 'line', 0) + 1]), l:max_lnum])
        let l:line_text = get(l:buf_lines, l:lnum - 1, '')
        let l:col  = min([wplus#lsp#protocol#lsp_character_to_col(l:line_text, get(l:start, 'character', 0)), strlen(l:line_text) + 1])
        let l:sev  = get(l:d, 'severity', 1)
        let l:st   = wplus#lsp#diagnostics#diag_style(l:sev)

        let l:counts[l:st.key] += 1

        if !has_key(l:diag_map, l:lnum)
            let l:diag_map[l:lnum] = []
        endif
        call add(l:diag_map[l:lnum], {'msg': get(l:d, 'message', ''), 'sev': l:sev, 'col': l:col})

        if !has_key(l:seen_signs, l:lnum)
            let l:seen_signs[l:lnum] = 1
            call sign_place(0, 'wplus_lsp', l:st.sign, l:bufnr, {'lnum': l:lnum})
        endif

        if has('textprop') && type(l:end) == v:t_dict
            let l:end_lnum = min([max([l:lnum, get(l:end, 'line', l:lnum - 1) + 1]), l:max_lnum])
            let l:end_text = get(l:buf_lines, l:end_lnum - 1, '')
            let l:end_col  = min([wplus#lsp#protocol#lsp_character_to_col(l:end_text, get(l:end, 'character', 0)), strlen(l:end_text) + 1])
            if l:end_lnum == l:lnum && l:end_col <= l:col
                let l:end_col = min([l:col + 1, strlen(l:end_text) + 1])
            endif
            if l:end_lnum > l:lnum || l:end_col > l:col
                silent! call prop_add(l:lnum, l:col, {
                    \ 'bufnr':    l:bufnr,
                    \ 'end_lnum': l:end_lnum,
                    \ 'end_col':  l:end_col,
                    \ 'type':     l:st.type,
                    \ })
            endif
        endif
    endfor

    call setbufvar(l:bufnr, 'wplus_lsp_diags',       l:diag_map)
    call setbufvar(l:bufnr, 'wplus_lsp_diag_counts', l:counts)
    call wplus#lsp#diagnostics#render_virtual_diags(l:bufnr, l:diag_map)
    redrawstatus
endfunction

function! wplus#lsp#diagnostics#echo_diag() abort
    let l:diags = getbufvar(bufnr('%'), 'wplus_lsp_diags', {})
    let l:lnum = line('.')
    if has_key(l:diags, l:lnum) && !empty(l:diags[l:lnum])
        let l:info = l:diags[l:lnum][0]
        let l:style = wplus#lsp#diagnostics#diag_style(l:info.sev)
        execute 'echohl ' . l:style.hl
        echo l:info.msg
        echohl None
    endif
endfunction

function! wplus#lsp#diagnostics#update_diagnostics(ft, params) abort
    let l:__st_diag_timers = wplus#lsp#state#get('diag_timers')
    let l:uri = get(a:params, 'uri', '')
    silent! call timer_stop(get(l:__st_diag_timers, l:uri, -1))
    let l:__st_diag_timers[l:uri] = timer_start(g:wplus_lsp_diag_delay, {-> wplus#lsp#diagnostics#diag_timer_fire(l:uri, a:ft, a:params)})
endfunction

function! wplus#lsp#diagnostics#diag_timer_fire(uri, ft, params) abort
    let l:__st_diag_timers = wplus#lsp#state#get('diag_timers')
    unlet! l:__st_diag_timers[a:uri]
    call wplus#lsp#diagnostics#do_update_diagnostics(a:ft, a:params)
endfunction

function! wplus#lsp#diagnostics#toggle_virtual_diag() abort
    let g:wplus_lsp_virtual_diag = !get(g:, 'wplus_lsp_virtual_diag', 1)
    let l:buf = bufnr('%')
    if g:wplus_lsp_virtual_diag
        call wplus#lsp#diagnostics#render_virtual_diags(l:buf, get(b:, 'wplus_lsp_diags', {}))
        call wplus#util#info_msg('lsp', 'Inline virtual diagnostics enabled')
    else
        call wplus#lsp#diagnostics#clear_virtual_diags(l:buf)
        call wplus#util#info_msg('lsp', 'Inline virtual diagnostics disabled')
    endif
endfunction

function! wplus#lsp#diagnostics#request_inlay_hints() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !get(g:, 'wplus_lsp_inlay_hints', 1) | return | endif
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    " Inlay hints are optional; do not warn on automatic refresh when the
    " server omitted textDocument/inlayHint from its capabilities.
    if !wplus#lsp#rpc#supports(l:ft, 'textDocument/inlayHint', 1) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:params = {
        \ 'textDocument': {'uri': l:uri},
        \ 'range': {
        \   'start': {'line': 0, 'character': 0},
        \   'end': {'line': line('$'), 'character': 0},
        \ },
        \ }
    call wplus#lsp#rpc#send(l:ft, 'textDocument/inlayHint', l:params, 0)
endfunction

function! wplus#lsp#diagnostics#next_diag() abort
    let l:diags = get(b:, 'wplus_lsp_diags', {})
    if empty(l:diags) | call wplus#util#info_msg('lsp', 'No diagnostics') | return | endif
    let l:lines = sort(map(keys(l:diags), 'str2nr(v:val)'), 'n')
    let l:cur = line('.')
    for l:ln in l:lines
        if l:ln > l:cur
            call cursor(l:ln, 1)
            call wplus#lsp#diagnostics#echo_diag()
            return
        endif
    endfor
    call cursor(l:lines[0], 1)
    call wplus#lsp#diagnostics#echo_diag()
endfunction

function! wplus#lsp#diagnostics#prev_diag() abort
    let l:diags = get(b:, 'wplus_lsp_diags', {})
    if empty(l:diags) | call wplus#util#info_msg('lsp', 'No diagnostics') | return | endif
    let l:lines = sort(map(keys(l:diags), 'str2nr(v:val)'), 'n')
    let l:cur = line('.')
    let l:prev = l:lines[-1]
    for l:ln in l:lines
        if l:ln >= l:cur | break | endif
        let l:prev = l:ln
    endfor
    call cursor(l:prev, 1)
    call wplus#lsp#diagnostics#echo_diag()
endfunction

function! wplus#lsp#diagnostics#diag_popup() abort
    let l:diags = get(b:, 'wplus_lsp_diags', {})
    let l:lnum = line('.')
    if !has_key(l:diags, l:lnum) || empty(l:diags[l:lnum])
        call wplus#util#info_msg('lsp', 'No diagnostic on this line')
        return
    endif
    let l:msgs = map(copy(l:diags[l:lnum]), 'v:val.msg')
    let l:style = wplus#lsp#diagnostics#diag_style(l:diags[l:lnum][0].sev)
    call wplus#lsp#popup#close(wplus#lsp#state#get('diag_popup_winid'))
    call wplus#lsp#state#set('diag_popup_winid', popup_create(l:msgs, wplus#util#popup_options({
        \ 'line':     'cursor+1',
        \ 'col':      'cursor',
        \ 'moved':    'any',
        \ 'borderhighlight': [l:style.hl],
        \ })))
endfunction

function! wplus#lsp#diagnostics#problems() abort
    let l:qf = []
    for l:buf in getbufinfo({'buflisted': 1})
        let l:diags = getbufvar(l:buf.bufnr, 'wplus_lsp_diags', {})
        if empty(l:diags) | continue | endif
        let l:name = bufname(l:buf.bufnr)
        for [l:lnum, l:list] in items(l:diags)
            for l:d in l:list
                call add(l:qf, {
                    \ 'filename': l:name,
                    \ 'lnum': str2nr(l:lnum),
                    \ 'col': get(l:d, 'col', 1),
                    \ 'text': l:d.msg,
                    \ 'type': l:d.sev == 1 ? 'E' : 'W',
                    \ })
            endfor
        endfor
    endfor
    if empty(l:qf)
        call wplus#util#info_msg('lsp', 'No problems found')
        return
    endif
    call setqflist(l:qf)
    botright copen
endfunction

function! wplus#lsp#diagnostics#semantic_prop_type(group) abort
    let l:name = 'WplusSemantic' . substitute(a:group, '\m\W', '', 'g')
    if empty(prop_type_get(l:name))
        silent! call prop_type_add(l:name, {'highlight': a:group})
    endif
    return l:name
endfunction

function! wplus#lsp#diagnostics#show_semantic_tokens(result, ...) abort
    let l:__st_semantic_prop_types = wplus#lsp#state#get('semantic_prop_types')
    if !has('textprop') || empty(a:result) | return | endif
    let l:req = a:0 ? a:1 : {}
    let l:bufnr = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if l:bufnr <= 0 || !bufloaded(l:bufnr) | return | endif
    for l:pt in keys(l:__st_semantic_prop_types)
        silent! call prop_remove({'type': l:pt, 'bufnr': l:bufnr, 'all': v:true})
    endfor
    let l:data = type(a:result) == v:t_dict ? get(a:result, 'data', []) : a:result
    if type(l:data) != v:t_list | return | endif
    let l:tokens = wplus#lsp#protocol#decode_semantic_tokens(l:data)
    let l:buf_lines = getbufline(l:bufnr, 1, '$')
    let l:max_lnum = len(l:buf_lines)
    for l:t in l:tokens
        if l:t.lnum < 1 || l:t.lnum > l:max_lnum | continue | endif
        let l:line_text = l:buf_lines[l:t.lnum - 1]
        let l:start_col = wplus#lsp#protocol#lsp_character_to_col(l:line_text, l:t.col - 1)
        let l:end_col = wplus#lsp#protocol#lsp_character_to_col(l:line_text, (l:t.col - 1) + l:t.length)
        let l:byte_len = max([1, l:end_col - l:start_col])
        let l:group = get(wplus#lsp#state#get('token_type_hl'), l:t.type, 'Identifier')
        let l:pt = wplus#lsp#diagnostics#semantic_prop_type(l:group)
        let l:__st_semantic_prop_types[l:pt] = 1
        silent! call prop_add(l:t.lnum, l:start_col, {
            \ 'bufnr': l:bufnr,
            \ 'length': l:byte_len,
            \ 'type': l:pt,
            \ })
    endfor
endfunction

function! wplus#lsp#diagnostics#request_semantic_tokens() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    if !wplus#lsp#rpc#supports(l:ft, 'textDocument/semanticTokens', 1) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/semanticTokens/full', {'textDocument': {'uri': l:uri}})
endfunction

function! wplus#lsp#diagnostics#toggle_inlay_hints() abort
    let g:wplus_lsp_inlay_hints = !get(g:, 'wplus_lsp_inlay_hints', 1)
    if g:wplus_lsp_inlay_hints
        call wplus#lsp#diagnostics#request_inlay_hints()
        call wplus#util#info_msg('lsp', 'Inlay hints enabled')
    else
        if has('textprop')
            silent! call prop_remove({'type': 'WplusLspInlay', 'bufnr': bufnr('%'), 'all': v:true})
        endif
        call wplus#util#info_msg('lsp', 'Inlay hints disabled')
    endif
endfunction
