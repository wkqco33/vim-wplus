" wplus/lsp/protocol.vim — Pure LSP protocol helpers (URI, positions, snippets, symbols)

if exists('g:autoloaded_wplus_lsp_protocol') | finish | endif
let g:autoloaded_wplus_lsp_protocol = 1

let s:language_id_map = {
    \ 'cs': 'csharp',
    \ }

let s:sym_kind_tags = {
    \ 1: '[File]', 2: '[Mod]', 3: '[NS]', 4: '[Pkg]', 5: '[Cls]',
    \ 6: '[Mth]', 7: '[Prop]', 8: '[Fld]', 9: '[Ctor]', 10: '[Enum]',
    \ 11: '[Int]', 12: '[Fn]', 13: '[Var]', 14: '[Cst]', 15: '[Str]',
    \ 16: '[Num]', 17: '[Bool]', 18: '[Arr]', 19: '[Obj]', 20: '[Key]',
    \ 22: '[EMem]', 23: '[Strc]', 24: '[Evt]', 25: '[Op]', 26: '[TPar]',
    \ }

function! wplus#lsp#protocol#language_id(ft) abort
    return get(s:language_id_map, a:ft, a:ft)
endfunction

function! wplus#lsp#protocol#encode_uri_path(path) abort
    let l:out = ''
    for l:char in split(a:path, '\m\zs')
        let l:cp = char2nr(l:char)
        if (l:cp >= 48 && l:cp <= 57) || (l:cp >= 65 && l:cp <= 90)
                    \ || (l:cp >= 97 && l:cp <= 122) || index(['-', '.', '_', '~', '/', ':'], l:char) >= 0
            let l:out .= l:char
        else
            if l:cp < 128
                let l:bytes = [l:cp]
            elseif l:cp < 2048
                let l:bytes = [192 + float2nr(l:cp / 64), 128 + (l:cp % 64)]
            elseif l:cp < 65536
                let l:bytes = [224 + float2nr(l:cp / 4096), 128 + (float2nr(l:cp / 64) % 64), 128 + (l:cp % 64)]
            else
                let l:bytes = [240 + float2nr(l:cp / 262144), 128 + (float2nr(l:cp / 4096) % 64), 128 + (float2nr(l:cp / 64) % 64), 128 + (l:cp % 64)]
            endif
            for l:byte in l:bytes
                let l:out .= printf('%%%02X', l:byte)
            endfor
        endif
    endfor
    return l:out
endfunction

function! wplus#lsp#protocol#decode_uri_bytes(encoded) abort
    let l:bytes = []
    let l:i = 0
    while l:i < strlen(a:encoded)
        if strpart(a:encoded, l:i, 1) ==# '%'
            call add(l:bytes, str2nr(strpart(a:encoded, l:i + 1, 2), 16))
            let l:i += 3
        else
            let l:i += 1
        endif
    endwhile

    let l:out = ''
    let l:i = 0
    while l:i < len(l:bytes)
        let l:b0 = l:bytes[l:i]
        if l:b0 < 128
            let l:cp = l:b0
            let l:i += 1
        elseif l:b0 >= 194 && l:b0 < 224 && l:i + 1 < len(l:bytes)
            let l:cp = (l:b0 - 192) * 64 + (l:bytes[l:i + 1] - 128)
            let l:i += 2
        elseif l:b0 >= 224 && l:b0 < 240 && l:i + 2 < len(l:bytes)
            let l:cp = (l:b0 - 224) * 4096 + (l:bytes[l:i + 1] - 128) * 64 + (l:bytes[l:i + 2] - 128)
            let l:i += 3
        elseif l:b0 >= 240 && l:b0 < 245 && l:i + 3 < len(l:bytes)
            let l:cp = (l:b0 - 240) * 262144 + (l:bytes[l:i + 1] - 128) * 4096 + (l:bytes[l:i + 2] - 128) * 64 + (l:bytes[l:i + 3] - 128)
            let l:i += 4
        else
            let l:cp = l:b0
            let l:i += 1
        endif
        let l:out .= nr2char(l:cp)
    endwhile
    return l:out
endfunction

function! wplus#lsp#protocol#get_uri(path) abort
    let l:p = fnamemodify(a:path, ':p')
    if has('win32')
        let l:p = substitute(l:p, '\m\\', '/', 'g')
        if l:p !~# '\m^/' | let l:p = '/' . l:p | endif
    endif
    return 'file://' . wplus#lsp#protocol#encode_uri_path(l:p)
endfunction

function! wplus#lsp#protocol#get_buf_uri(buf) abort
    let l:path = bufname(a:buf)
    return empty(l:path) ? '' : wplus#lsp#protocol#get_uri(l:path)
endfunction

function! wplus#lsp#protocol#decode_uri_path(uri) abort
    let l:path = substitute(a:uri, '\m^file://', '', '')
    " Decode runs of percent-encoded UTF-8 bytes (%20 -> space, etc.).
    let l:path = substitute(l:path, '\m\%(%\x\x\)\+', '\=wplus#lsp#protocol#decode_uri_bytes(submatch(0))', 'g')
    if has('win32')
        if l:path =~# '\m^/[a-zA-Z]:'
            let l:path = l:path[1:]
        endif
        let l:path = substitute(l:path, '\m/', '\\', 'g')
    endif
    return l:path
endfunction

function! wplus#lsp#protocol#compute_change_range(old_lines, new_lines) abort
    let l:old_len = len(a:old_lines)
    let l:new_len = len(a:new_lines)
    let l:common = min([l:old_len, l:new_len])

    " First differing line (0-based).
    let l:start = 0
    while l:start < l:common && a:old_lines[l:start] ==# a:new_lines[l:start]
        let l:start += 1
    endwhile

    " Last differing line, walking back from the end (exclusive).
    let l:old_end = l:old_len
    let l:new_end = l:new_len
    while l:old_end > l:start && l:new_end > l:start
        if a:old_lines[l:old_end - 1] ==# a:new_lines[l:new_end - 1]
            let l:old_end -= 1
            let l:new_end -= 1
        else
            break
        endif
    endwhile

    if l:start == l:old_end && l:start == l:new_end
        return {}
    endif

    " Range end is in the OLD document.
    let l:end = l:old_end

    let l:text = ''
    if l:new_end > l:start
        let l:text = join(a:new_lines[l:start : l:new_end - 1], "\n") . "\n"
    endif

    let l:rangeLength = 0
    for l:i in range(l:start, l:old_end - 1)
        let l:rangeLength += wplus#lsp#protocol#utf16_len(a:old_lines[l:i]) + 1
    endfor

    return {'start': l:start, 'end': l:end, 'text': l:text, 'rangeLength': l:rangeLength}
endfunction

function! wplus#lsp#protocol#utf16_len(text) abort
    if strlen(a:text) == strchars(a:text)
        return strlen(a:text)
    endif
    let l:units = 0
    for l:char in split(a:text, '\m\zs')
        let l:units += char2nr(l:char) > 0xffff ? 2 : 1
    endfor
    return l:units
endfunction

function! wplus#lsp#protocol#col_to_lsp_character(text, byte_col) abort
    if a:byte_col <= 1
        return 0
    endif
    return wplus#lsp#protocol#utf16_len(strpart(a:text, 0, a:byte_col - 1))
endfunction

function! wplus#lsp#protocol#lsp_character_to_col(text, character) abort
    if strlen(a:text) == strchars(a:text)
        return min([strlen(a:text), max([0, a:character])]) + 1
    endif
    let l:units = 0
    let l:bytes = 0
    for l:char in split(a:text, '\m\zs')
        if l:units >= a:character | break | endif
        let l:units += char2nr(l:char) > 0xffff ? 2 : 1
        let l:bytes += strlen(l:char)
    endfor
    return l:bytes + 1
endfunction

function! wplus#lsp#protocol#completion_item_text(item) abort
    if type(a:item) != v:t_dict | return '' | endif
    let l:edit = get(a:item, 'textEdit', {})
    if type(l:edit) == v:t_dict && has_key(l:edit, 'newText')
        return l:edit.newText
    endif
    return get(a:item, 'insertText', get(a:item, 'label', ''))
endfunction

function! wplus#lsp#protocol#parse_snippet(snippet) abort
    let l:segs = []
    let l:text = ''
    let l:i = 0
    let l:len = len(a:snippet)
    while l:i < l:len
        let l:c = a:snippet[l:i]
        if l:c ==# '\' && l:i + 1 < l:len && a:snippet[l:i + 1] ==# '$'
            let l:text .= '$'
            let l:i += 2
            continue
        endif
        if l:c ==# '$'
            if !empty(l:text)
                call add(l:segs, {'type': 'text', 'text': l:text})
                let l:text = ''
            endif
            let l:j = l:i + 1
            if l:j < l:len && a:snippet[l:j] ==# '{'
                let l:close = stridx(a:snippet, '}', l:j)
                if l:close == -1
                    let l:text .= a:snippet[l:i :]
                    break
                endif
                let l:inner = a:snippet[l:j + 1 : l:close - 1]
                let l:colon = stridx(l:inner, ':')
                if l:colon == -1
                    call add(l:segs, {'type': 'stop', 'index': str2nr(l:inner), 'placeholder': ''})
                else
                    call add(l:segs, {'type': 'stop', 'index': str2nr(strpart(l:inner, 0, l:colon)), 'placeholder': strpart(l:inner, l:colon + 1)})
                endif
                let l:i = l:close + 1
            else
                while l:j < l:len && a:snippet[l:j] =~# '\m\d'
                    let l:j += 1
                endwhile
                if l:j > l:i + 1
                    call add(l:segs, {'type': 'stop', 'index': str2nr(a:snippet[l:i + 1 : l:j - 1]), 'placeholder': ''})
                    let l:i = l:j
                else
                    let l:text .= '$'
                    let l:i += 1
                endif
            endif
            continue
        endif
        let l:text .= l:c
        let l:i += 1
    endwhile
    if !empty(l:text)
        call add(l:segs, {'type': 'text', 'text': l:text})
    endif
    return l:segs
endfunction

function! wplus#lsp#protocol#flatten_doc_symbols(symbols, prefix, file) abort
    let l:out = []
    if type(a:symbols) != v:t_list | return l:out | endif
    for l:sym in a:symbols
        if type(l:sym) != v:t_dict | continue | endif
        let l:name = get(l:sym, 'name', '')
        if empty(l:name) | continue | endif
        let l:full = empty(a:prefix) ? l:name : a:prefix . '.' . l:name
        let l:loc = get(l:sym, 'location', {})
        let l:range = get(l:sym, 'selectionRange', get(l:sym, 'range', get(l:loc, 'range', {})))
        let l:start = type(l:range) == v:t_dict ? get(l:range, 'start', {}) : {}
        let l:lnum = max([1, get(l:start, 'line', 0) + 1])
        let l:col = max([1, get(l:start, 'character', 0) + 1])
        let l:tag = get(s:sym_kind_tags, get(l:sym, 'kind', 0), '[Sym]')
        call add(l:out, {
            \ 'text': printf('%-6s %s  :%d', l:tag, l:full, l:lnum),
            \ 'file': a:file,
            \ 'lnum': l:lnum,
            \ 'col': l:col,
            \ 'name': l:full,
            \ })
        if has_key(l:sym, 'children') && type(l:sym.children) == v:t_list
            call extend(l:out, wplus#lsp#protocol#flatten_doc_symbols(l:sym.children, l:full, a:file))
        endif
    endfor
    return l:out
endfunction

function! wplus#lsp#protocol#decode_semantic_tokens(data) abort
    let l:tokens = []
    let l:prev_line = 0
    let l:prev_start = 0
    let l:i = 0
    let l:len = len(a:data)
    while l:i + 4 < l:len
        let l:delta_line = a:data[l:i]
        let l:delta_start = a:data[l:i + 1]
        let l:prev_line += l:delta_line
        if l:delta_line == 0
            let l:prev_start += l:delta_start
        else
            let l:prev_start = l:delta_start
        endif
        call add(l:tokens, {
            \ 'lnum': l:prev_line + 1,
            \ 'col': l:prev_start + 1,
            \ 'length': a:data[l:i + 2],
            \ 'type': a:data[l:i + 3],
            \ 'modifiers': a:data[l:i + 4],
            \ })
        let l:i += 5
    endwhile
    return l:tokens
endfunction

function! wplus#lsp#protocol#incoming_calls_to_qf(result) abort
    let l:qf = []
    for l:call in a:result
        let l:from = get(l:call, 'from', {})
        let l:ranges = get(l:call, 'fromRanges', [])
        if empty(l:from) || empty(l:ranges) | continue | endif
        let l:r = l:ranges[0]
        call add(l:qf, {
            \ 'filename': wplus#lsp#protocol#decode_uri_path(get(l:from, 'uri', '')),
            \ 'lnum': l:r.start.line + 1,
            \ 'col': l:r.start.character + 1,
            \ 'text': get(l:from, 'name', ''),
            \ })
    endfor
    return l:qf
endfunction

function! wplus#lsp#protocol#outgoing_calls_to_qf(result) abort
    let l:qf = []
    for l:call in a:result
        let l:to = get(l:call, 'to', {})
        if empty(l:to) | continue | endif
        let l:sel = get(l:to, 'selectionRange', {})
        if empty(l:sel) | continue | endif
        call add(l:qf, {
            \ 'filename': wplus#lsp#protocol#decode_uri_path(get(l:to, 'uri', '')),
            \ 'lnum': l:sel.start.line + 1,
            \ 'col': l:sel.start.character + 1,
            \ 'text': get(l:to, 'name', ''),
            \ })
    endfor
    return l:qf
endfunction

function! wplus#lsp#protocol#edit_preview_lines(path, edits) abort
    let l:lines = []
    for l:e in a:edits
        let l:lnum = l:e.range.start.line + 1
        let l:col = l:e.range.start.character + 1
        call add(l:lines, printf('%s:%d:%d  →  %s', a:path, l:lnum, l:col, l:e.newText))
    endfor
    return l:lines
endfunction

function! wplus#lsp#protocol#rename_preview_lines(edit) abort
    let l:lines = []
    if type(a:edit) != v:t_dict | return l:lines | endif
    let l:doc_changes = get(a:edit, 'documentChanges', v:null)
    if type(l:doc_changes) == v:t_list
        for l:change in l:doc_changes
            if type(l:change) == v:t_dict && type(get(l:change, 'textDocument', v:null)) == v:t_dict
                call extend(l:lines, wplus#lsp#protocol#edit_preview_lines(wplus#lsp#protocol#decode_uri_path(l:change.textDocument.uri), get(l:change, 'edits', [])))
            endif
        endfor
    elseif type(get(a:edit, 'changes', v:null)) == v:t_dict
        for [l:uri, l:edits] in items(a:edit.changes)
            call extend(l:lines, wplus#lsp#protocol#edit_preview_lines(wplus#lsp#protocol#decode_uri_path(l:uri), l:edits))
        endfor
    endif
    return l:lines
endfunction

function! wplus#lsp#protocol#prepare_rename_valid(result) abort
    if type(a:result) != v:t_dict | return 0 | endif
    return has_key(a:result, 'range') || has_key(a:result, 'placeholder')
endfunction

function! wplus#lsp#protocol#find_organize_imports_action(result) abort
    if type(a:result) != v:t_list || empty(a:result) | return {} | endif
    for l:a in a:result
        if type(l:a) == v:t_dict && get(l:a, 'kind', '') =~# '\msource\.organizeImports'
            return l:a
        endif
    endfor
    return type(a:result[0]) == v:t_dict ? a:result[0] : {}
endfunction

function! wplus#lsp#protocol#find_document_link_at(links, lnum, col, ...) abort
    let l:bufnr = a:0 ? a:1 : -1
    for l:link in a:links
        let l:range = get(l:link, 'range', {})
        if empty(l:range) | continue | endif
        let l:sl = l:range.start.line + 1
        let l:el = l:range.end.line + 1
        let l:sc = l:bufnr > 0 ? wplus#lsp#protocol#lsp_character_to_col(get(getbufline(l:bufnr, l:sl), 0, ''), l:range.start.character) : l:range.start.character + 1
        let l:ec = l:bufnr > 0 ? wplus#lsp#protocol#lsp_character_to_col(get(getbufline(l:bufnr, l:el), 0, ''), l:range.end.character) : l:range.end.character + 1
        if a:lnum < l:sl || a:lnum > l:el | continue | endif
        if a:lnum == l:sl && a:col < l:sc | continue | endif
        if a:lnum == l:el && a:col > l:ec | continue | endif
        return l:link
    endfor
    return {}
endfunction

function! wplus#lsp#protocol#advance_pos(lnum, col, text) abort
    let l:lines = split(a:text, "\\m\n", 1)
    if len(l:lines) == 1
        return [a:lnum, a:col + len(l:lines[0])]
    endif
    return [a:lnum + len(l:lines) - 1, len(l:lines[-1]) + 1]
endfunction

function! wplus#lsp#protocol#make_cache_key(uri, lnum, col) abort
    return a:uri . ':' . a:lnum . ':' . a:col
endfunction

function! wplus#lsp#protocol#lookup_cache(cache, uri, lnum, col) abort
    let l:key = wplus#lsp#protocol#make_cache_key(a:uri, a:lnum, a:col)
    if !has_key(a:cache, l:key) | return v:null | endif

    let l:entry = a:cache[l:key]
    let l:now = reltime()[0]
    let l:age = l:now - l:entry.timestamp

    if l:age > g:wplus_lsp_cache_ttl
        call remove(a:cache, l:key)
        return v:null
    endif

    return l:entry.result
endfunction

function! wplus#lsp#protocol#store_cache(cache, uri, lnum, col, result) abort
    let l:key = wplus#lsp#protocol#make_cache_key(a:uri, a:lnum, a:col)
    let a:cache[l:key] = {'result': a:result, 'timestamp': reltime()[0]}
endfunction

function! wplus#lsp#protocol#cursor_lsp_position(...) abort
    let l:pos = a:0 > 0 ? a:1 : getcurpos()
    return {'line': l:pos[1] - 1, 'character': wplus#lsp#protocol#col_to_lsp_character(getline(l:pos[1]), l:pos[2])}
endfunction
