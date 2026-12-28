" wplus/lsp/completion.vim — LSP completion helpers

if exists('g:autoloaded_wplus_lsp_completion') | finish | endif
let g:autoloaded_wplus_lsp_completion = 1

function! wplus#lsp#completion#on_complete_done() abort
    call wplus#lsp#completion#restore_completion_completeopt()
    let l:item = get(v:, 'completed_item', {})
    let l:items = get(b:, 'wplus_lsp_completion_items', [])
    if empty(l:item) || empty(l:items)
        silent! unlet b:wplus_lsp_completion_items b:wplus_lsp_completion_start b:wplus_lsp_completion_start_line b:wplus_lsp_completion_start_col
        return
    endif
    let l:word = get(l:item, 'word', '')
    let l:raw = {}
    let l:index = get(l:item, 'user_data', '')
    if type(l:index) == v:t_string && l:index =~# '\m^\d\+$'
        let l:raw = get(l:items, str2nr(l:index), {})
    endif
    if empty(l:raw)
        for l:candidate in l:items
            if wplus#lsp#protocol#completion_item_text(l:candidate) ==# l:word
                let l:raw = l:candidate
                break
            endif
        endfor
    endif
    if !empty(l:raw)
        let l:raw_word = wplus#lsp#protocol#completion_item_text(l:raw)
        if get(l:raw, 'insertTextFormat', 1) == 2 && !empty(l:raw_word)
            call wplus#lsp#completion#apply_snippet(l:raw_word)
        endif
        let l:additional = get(l:raw, 'additionalTextEdits', [])
        if type(l:additional) == v:t_list && !empty(l:additional)
            let l:path = wplus#lsp#protocol#decode_uri_path(wplus#lsp#protocol#get_buf_uri(bufnr('%')))
            call wplus#lsp#edits#apply_text_edits(l:path, l:additional)
        endif
    endif
    silent! unlet b:wplus_lsp_completion_items b:wplus_lsp_completion_start b:wplus_lsp_completion_start_line b:wplus_lsp_completion_start_col
endfunction

function! wplus#lsp#completion#apply_snippet(snippet) abort
    let l:segs = wplus#lsp#protocol#parse_snippet(a:snippet)
    let l:word = get(v:completed_item, 'word', '')
    let l:lnum = get(b:, 'wplus_lsp_completion_start_line', line('.'))
    let l:col = get(b:, 'wplus_lsp_completion_start_col', 0) + 1
    if empty(l:word)
        let l:lnum = line('.')
        let l:col = max([1, col('.') - strlen(a:snippet)])
    else
        " CompleteDone may leave a multiline snippet on several lines. Remove
        " the exact inserted range, not just bytes on the final line.
        let l:word_lines = split(l:word, "\\m\n", 1)
        let l:end_line = l:lnum + len(l:word_lines) - 1
        let l:end_col = len(l:word_lines) == 1 ? l:col + strlen(l:word_lines[0]) : strlen(l:word_lines[-1]) + 1
        let l:start_text = getline(l:lnum)
        let l:end_text = getline(l:end_line)
        let l:prefix = strpart(l:start_text, 0, l:col - 1)
        let l:suffix = strpart(l:end_text, l:end_col - 1)
        if l:end_line > l:lnum
            call deletebufline(bufnr('%'), l:lnum + 1, l:end_line)
        endif
        call setline(l:lnum, l:prefix . l:suffix)
        call cursor(l:lnum, l:col)
    endif
    let l:stops = wplus#lsp#completion#insert_snippet(l:segs)
    if empty(l:stops)
        return
    endif
    " Order stops by index, with the final $0 stop last.
    call sort(l:stops, {a, b -> a.index == 0 ? 1 : (b.index == 0 ? -1 : a.index - b.index)})
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_stops', l:stops)
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_pos', 0)
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_active', 1)
    inoremap <buffer> <expr> <Tab>   wplus#lsp#snippet_tab()
    inoremap <buffer> <expr> <S-Tab> wplus#lsp#snippet_shift_tab()
    call wplus#lsp#completion#snippet_goto(l:stops[0])
endfunction

function! wplus#lsp#completion#insert_snippet(segs) abort
    let l:stops = []
    let l:lnum = line('.')
    let l:col = col('.')
    for l:seg in a:segs
        if l:seg.type ==# 'text'
            call wplus#lsp#completion#insert_text_at(l:lnum, l:col, l:seg.text)
            let [l:lnum, l:col] = wplus#lsp#protocol#advance_pos(l:lnum, l:col, l:seg.text)
        else
            call add(l:stops, {'index': l:seg.index, 'lnum': l:lnum, 'col': l:col, 'placeholder': l:seg.placeholder})
            if !empty(l:seg.placeholder)
                call wplus#lsp#completion#insert_text_at(l:lnum, l:col, l:seg.placeholder)
                let l:col += len(l:seg.placeholder)
            endif
        endif
    endfor
    return l:stops
endfunction

function! wplus#lsp#completion#insert_text_at(lnum, col, text) abort
    let l:lines = split(a:text, "\\m\n", 1)
    let l:cur = getline(a:lnum)
    let l:prefix = a:col > 1 ? l:cur[: a:col - 2] : ''
    let l:suffix = a:col <= len(l:cur) ? l:cur[a:col - 1 :] : ''
    if len(l:lines) == 1
        call setline(a:lnum, l:prefix . l:lines[0] . l:suffix)
    else
        call setline(a:lnum, l:prefix . l:lines[0])
        call append(a:lnum, l:lines[1 : -2] + [l:lines[-1] . l:suffix])
    endif
endfunction

function! wplus#lsp#completion#snippet_goto(stop) abort
    call cursor(a:stop.lnum, a:stop.col)
    if !empty(a:stop.placeholder)
        " Visual mode already selects the character under the cursor. Move
        " only len-1 times; len l used to include one character after the
        " placeholder and made typing replace surrounding code.
        let l:count = strchars(a:stop.placeholder)
        if l:count > 1
            execute 'normal! v' . (l:count - 1) . 'l'
        else
            normal! v
        endif
    endif
endfunction

function! wplus#lsp#completion#snippet_clear() abort
    let l:was_active = get(b:, 'wplus_lsp_snippet_active', 0)
    silent! unlet b:wplus_lsp_snippet_stops
    silent! unlet b:wplus_lsp_snippet_pos
    silent! unlet b:wplus_lsp_snippet_active
    if l:was_active
        silent! execute 'iunmap <buffer> <Tab>'
        silent! execute 'iunmap <buffer> <S-Tab>'
    endif
endfunction

function! wplus#lsp#completion#format_completion_matches(items) abort
    let l:kind_map = {1: 'v', 2: 'f', 3: 'm', 4: 'f', 5: 'f', 6: 'c', 7: 'i', 8: 's', 9: 'm', 10: 'p', 11: 'u', 12: 'e', 13: 'k', 14: 's', 15: 's'}
    let l:indexed = []
    let l:idx = 0
    for l:item in a:items
        let l:word = wplus#lsp#protocol#completion_item_text(l:item)
        if empty(l:word)
            let l:idx += 1
            continue
        endif
        let l:sort_key = get(l:item, 'sortText', get(l:item, 'label', l:word))
        call add(l:indexed, {'sort_key': l:sort_key, 'word': l:word, 'abbr': get(l:item, 'label', l:word), 'kind': get(l:kind_map, get(l:item, 'kind', 0), 't'), 'menu': get(l:item, 'detail', ''), 'user_data': string(l:idx)})
        let l:idx += 1
    endfor
    " Sort items by sortText/label
    call sort(l:indexed, {a, b -> a.sort_key ==# b.sort_key ? 0 : (a.sort_key ># b.sort_key ? 1 : -1)})

    " Deduplicate by word and abbr while preserving sorted order
    let l:seen = {}
    let l:matches = []
    for l:entry in l:indexed
        let l:key = l:entry.word . "\t" . l:entry.abbr
        if !has_key(l:seen, l:key)
            let l:seen[l:key] = 1
            call add(l:matches, {'word': l:entry.word, 'abbr': l:entry.abbr, 'kind': l:entry.kind, 'menu': l:entry.menu, 'user_data': l:entry.user_data})
        endif
    endfor
    return l:matches
endfunction

function! wplus#lsp#completion#prepare_completion_completeopt() abort
    if !exists('b:wplus_lsp_saved_completeopt')
        let b:wplus_lsp_saved_completeopt = &l:completeopt
    endif
    let l:opts = split(&l:completeopt, '\m,')
    for l:req_opt in ['menuone', 'noinsert', 'noselect']
        if index(l:opts, l:req_opt) < 0
            call add(l:opts, l:req_opt)
        endif
    endfor
    let &l:completeopt = join(l:opts, ',')
endfunction

function! wplus#lsp#completion#restore_completion_completeopt() abort
    if exists('b:wplus_lsp_saved_completeopt')
        let &l:completeopt = b:wplus_lsp_saved_completeopt
        unlet b:wplus_lsp_saved_completeopt
    endif
endfunction

function! wplus#lsp#completion#completion_start(items) abort
    let l:line_text = getline('.')
    let l:before = strpart(l:line_text, 0, col('.') - 1)
    let l:kw_start = match(l:before, '\m\k\+$')
    let l:fallback = l:kw_start >= 0 ? l:kw_start : strlen(l:before)
    let l:start = l:fallback
    let l:has_edit = 0
    for l:item in a:items
        let l:edit = type(l:item) == v:t_dict ? get(l:item, 'textEdit', {}) : {}
        if type(l:edit) != v:t_dict | continue | endif
        let l:range = get(l:edit, 'range', get(l:edit, 'insert', {}))
        if type(l:range) != v:t_dict | continue | endif
        let l:position = get(l:range, 'start', {})
        if type(l:position) != v:t_dict || !has_key(l:position, 'character') | continue | endif
        let l:candidate = wplus#lsp#protocol#lsp_character_to_col(l:line_text, l:position.character) - 1
        let l:start = l:has_edit ? min([l:start, l:candidate]) : l:candidate
        let l:has_edit = 1
    endfor
    return max([0, l:start])
endfunction

function! wplus#lsp#completion#completion_context_valid(req) abort
    if type(a:req) != v:t_dict || mode() !~# '\m^i' | return 0 | endif
    let l:buf = get(a:req, 'bufnr', -1)
    let l:uri = get(a:req, 'uri', '')
    if l:buf <= 0 || bufnr('%') != l:buf || !bufloaded(l:buf) || empty(l:uri)
        return 0
    endif
    if wplus#lsp#protocol#get_buf_uri(l:buf) !=# l:uri
        return 0
    endif
    if getbufvar(l:buf, 'changedtick', -1) != get(a:req, 'changedtick', -2)
        return 0
    endif
    if line('.') != get(a:req, 'lnum', -1) || col('.') != get(a:req, 'col', -1)
        return 0
    endif
    if get(a:req, 'tag', '') ==# 'auto' && !wplus#lsp#completion#completion_input_available()
        return 0
    endif
    return !pumvisible()
endfunction

function! wplus#lsp#completion#completion_input_available() abort
    let l:before = strpart(getline('.'), 0, col('.') - 1)
    return !empty(l:before) && l:before =~# '\m\S$'
endfunction

function! wplus#lsp#completion#insert_changed(buf) abort
    if bufnr('%') != a:buf || !bufloaded(a:buf) | return 0 | endif
    return getbufvar(a:buf, 'changedtick', -1) != getbufvar(a:buf, 'wplus_lsp_insert_enter_tick', -2)
endfunction

function! wplus#lsp#completion#completion(...) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#server#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:tag = a:0 > 0 ? a:1 : ''
    call wplus#lsp#rpc#send(l:ft, 'textDocument/completion', {'textDocument': {'uri': l:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position()}, 0, 0, l:tag)
endfunction

function! wplus#lsp#completion#auto_complete_enabled(ft) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !get(g:, 'wplus_lsp_auto_complete', 1) | return 0 | endif
    if !has_key(l:__st_servers, a:ft) | return 0 | endif
    return wplus#lsp#rpc#supports(a:ft, 'textDocument/completion', 1)
endfunction

function! wplus#lsp#completion#cancel_auto_complete_timer() abort
    if wplus#lsp#state#get('auto_complete_timer') != -1
        silent! call timer_stop(wplus#lsp#state#get('auto_complete_timer'))
        call wplus#lsp#state#set('auto_complete_timer', -1)
    endif
endfunction

function! wplus#lsp#completion#on_insert_enter() abort
    call wplus#lsp#completion#cancel_auto_complete_timer()
    let b:wplus_lsp_insert_enter_tick = b:changedtick
endfunction

function! wplus#lsp#completion#on_insert_leave() abort
    call wplus#lsp#completion#cancel_auto_complete_timer()
    call wplus#lsp#completion#snippet_clear()
    call wplus#lsp#completion#restore_completion_completeopt()
endfunction

function! wplus#lsp#completion#auto_completion_trigger_available(ft) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !wplus#lsp#completion#completion_input_available() || !has_key(l:__st_servers, a:ft) | return 0 | endif
    let l:before = strpart(getline('.'), 0, col('.') - 1)
    let l:provider = get(get(l:__st_servers[a:ft], 'caps', {}), 'completionProvider', {})
    if type(l:provider) != v:t_dict | return 0 | endif
    let l:triggers = get(l:provider, 'triggerCharacters', [])
    if type(l:triggers) == v:t_list && !empty(l:triggers)
        let l:last = matchstr(l:before, '\m.$')
        if index(l:triggers, l:last) >= 0
            return 1
        endif
    endif

    " Most language servers provide useful global symbols even when they do
    " not declare a punctuation trigger. Requiring a short identifier avoids
    " a popup on the first character while keeping completion IDE-like.
    let l:token = matchstr(l:before, '\m\k\+$')
    return strchars(l:token) >= max([1, get(g:, 'wplus_lsp_complete_min_chars', 2)])
endfunction

function! wplus#lsp#completion#trigger_auto_complete(ft, buf) abort
    " Always cancel the previous timer first. A deletion or whitespace input
    " must not leave a timer armed from an earlier completion prefix.
    call wplus#lsp#completion#cancel_auto_complete_timer()
    if !wplus#lsp#completion#auto_complete_enabled(a:ft) || !wplus#lsp#completion#insert_changed(a:buf) || !wplus#lsp#completion#auto_completion_trigger_available(a:ft) | return | endif
    call wplus#lsp#state#set('auto_complete_timer', timer_start(g:wplus_lsp_complete_delay, {-> wplus#lsp#completion#do_auto_complete(a:ft, a:buf)}))
endfunction

function! wplus#lsp#completion#do_auto_complete(ft, buf) abort
    call wplus#lsp#state#set('auto_complete_timer', -1)
    if !wplus#lsp#completion#auto_complete_enabled(a:ft) || mode() !~# '\m^i' | return | endif
    if !wplus#lsp#completion#insert_changed(a:buf) || !wplus#lsp#completion#auto_completion_trigger_available(a:ft) | return | endif
    " Never interrupt an already-open completion menu.
    if pumvisible() | return | endif
    " Only complete while the triggering buffer is still the current one.
    if bufnr('%') != a:buf || !bufloaded(a:buf) | return | endif
    call wplus#lsp#completion#completion('auto')
endfunction

function! wplus#lsp#completion#show_completion(result, req) abort
    if empty(a:result) || !wplus#lsp#completion#completion_context_valid(a:req) | return | endif
    if exists('*wplus#ai#suggest#has_suggestion') && wplus#ai#suggest#has_suggestion()
        return
    endif
    let l:items = type(a:result) == v:t_list ? a:result : get(a:result, 'items', [])
    if empty(l:items) | return | endif
    let l:matches = wplus#lsp#completion#format_completion_matches(l:items)
    if empty(l:matches) | return | endif
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_auto', get(a:req, 'tag', '') ==# 'auto')
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_tick', b:changedtick)
    " Keep the raw items so CompleteDone can re-parse snippet insertText.
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_items', l:items)
    let l:completion_start = wplus#lsp#completion#completion_start(l:items)
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_start', l:completion_start)
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_start_line', line('.'))
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_start_col', l:completion_start)
    call wplus#lsp#completion#prepare_completion_completeopt()
    call complete(get(b:, 'wplus_lsp_completion_start', col('.') - 1) + 1, l:matches)
endfunction

function! wplus#lsp#completion#snippet_tab() abort
    if !get(b:, 'wplus_lsp_snippet_active', 0) | return "\<Tab>" | endif
    let l:stops = get(b:, 'wplus_lsp_snippet_stops', [])
    let l:pos = get(b:, 'wplus_lsp_snippet_pos', 0)
    if l:pos >= len(l:stops) - 1
        call wplus#lsp#completion#snippet_clear()
        return "\<Tab>"
    endif
    let l:pos += 1
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_pos', l:pos)
    call wplus#lsp#completion#snippet_goto(l:stops[l:pos])
    return ''
endfunction

function! wplus#lsp#completion#snippet_shift_tab() abort
    if !get(b:, 'wplus_lsp_snippet_active', 0) | return "\<S-Tab>" | endif
    let l:stops = get(b:, 'wplus_lsp_snippet_stops', [])
    let l:pos = get(b:, 'wplus_lsp_snippet_pos', 0)
    if l:pos <= 0 | return "\<S-Tab>" | endif
    let l:pos -= 1
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_pos', l:pos)
    call wplus#lsp#completion#snippet_goto(l:stops[l:pos])
    return ''
endfunction

function! wplus#lsp#completion#signature_help() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/signatureHelp', {'textDocument': {'uri': l:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position()})
endfunction

function! wplus#lsp#completion#show_signature_help(result, ...) abort
    let l:req = a:0 ? a:1 : {}
    let l:req_buf = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if bufnr('%') != l:req_buf | return | endif
    if type(a:result) != v:t_dict | return | endif
    let l:sigs = get(a:result, 'signatures', [])
    if type(l:sigs) != v:t_list || empty(l:sigs) | return | endif
    let l:raw_idx = get(a:result, 'activeSignature', 0)
    let l:idx = type(l:raw_idx) == v:t_number ? max([0, min([l:raw_idx, len(l:sigs) - 1])]) : 0
    let l:sig = l:sigs[l:idx]
    if type(l:sig) != v:t_dict || type(get(l:sig, 'label', v:null)) != v:t_string | return | endif
    let l:lines = [l:sig.label]
    if has_key(l:sig, 'documentation')
        let l:raw_doc = l:sig.documentation
        let l:doc = type(l:raw_doc) == v:t_string ? l:raw_doc : (type(l:raw_doc) == v:t_dict && type(get(l:raw_doc, 'value', v:null)) == v:t_string ? l:raw_doc.value : '')
        if !empty(l:doc)
            call extend(l:lines, split(l:doc, "\\m\n"))
        endif
    endif
    call wplus#lsp#hover#close_popup(wplus#lsp#state#get('sig_winid'))
    call wplus#lsp#state#set('sig_winid', popup_create(l:lines, wplus#util#popup_options({'line': 'cursor+1', 'col': 'cursor', 'moved': 'any'})))
endfunction
