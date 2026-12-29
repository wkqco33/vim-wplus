" wplus/lsp/edits.vim — LSP edits helpers

if exists('g:autoloaded_wplus_lsp_edits') | finish | endif
let g:autoloaded_wplus_lsp_edits = 1

function! wplus#lsp#edits#apply_workspace_edit(edit) abort
    if type(a:edit) != v:t_dict || empty(a:edit) | return | endif
    let l:doc_changes = get(a:edit, 'documentChanges', v:null)
    if type(l:doc_changes) == v:t_list
        for l:change in l:doc_changes
            if type(l:change) == v:t_dict && type(get(l:change, 'textDocument', v:null)) == v:t_dict
                call wplus#lsp#edits#apply_text_edits(wplus#lsp#protocol#decode_uri_path(l:change.textDocument.uri), get(l:change, 'edits', []))
            endif
        endfor
    elseif type(get(a:edit, 'changes', v:null)) == v:t_dict
        for [l:uri, l:edits] in items(a:edit.changes)
            call wplus#lsp#edits#apply_text_edits(wplus#lsp#protocol#decode_uri_path(l:uri), l:edits)
        endfor
    endif
endfunction

function! wplus#lsp#edits#apply_text_edits(path, edits) abort
    if type(a:edits) != v:t_list || empty(a:edits) | return | endif
    let l:bufnr = wplus#util#ensure_bufloaded(a:path)
    if l:bufnr <= 0 || !bufloaded(l:bufnr) | return | endif
    if !getbufvar(l:bufnr, '&modifiable', 0)
        call wplus#util#warn_msg('lsp', 'skipped edit on nomodifiable buffer: ' . a:path)
        return
    endif

    let l:sorted = sort(copy(a:edits), {a, b ->
        \ a.range.start.line != b.range.start.line
        \   ? b.range.start.line - a.range.start.line
        \   : b.range.start.character - a.range.start.character})

    let l:applied = 0
    for l:e in l:sorted
        if type(l:e) != v:t_dict | continue | endif
        let l:buf_len = len(getbufline(l:bufnr, 1, '$'))
        let l:sl = max([1, l:e.range.start.line + 1])
        let l:sc = l:e.range.start.character
        let l:el = l:e.range.end.line + 1
        let l:ec = l:e.range.end.character

        let l:start_line = l:sl <= l:buf_len ? get(getbufline(l:bufnr, l:sl), 0, '') : ''
        let l:end_line   = l:el == l:sl ? l:start_line : (l:el <= l:buf_len ? get(getbufline(l:bufnr, l:el), 0, '') : '')
        let l:start_byte = max([0, wplus#lsp#protocol#lsp_character_to_col(l:start_line, l:sc) - 1])
        let l:end_byte   = max([0, wplus#lsp#protocol#lsp_character_to_col(l:end_line, l:ec) - 1])
        let l:prefix = strpart(l:start_line, 0, l:start_byte)
        let l:suffix = strpart(l:end_line, l:end_byte)

        let l:replacement = split(l:prefix . l:e.newText . l:suffix, "\\m\n", 1)
        if l:el > l:buf_len && l:ec == 0 && len(l:replacement) > 1 && empty(l:replacement[-1])
            call remove(l:replacement, -1)
        endif

        if l:applied > 0 && l:bufnr == bufnr('%')
            silent! undojoin
        endif
        let l:applied += 1

        if l:sl > l:buf_len
            call appendbufline(l:bufnr, l:buf_len, l:replacement)
            continue
        endif

        let l:el_clamped = min([l:el, l:buf_len])
        let l:old_count = l:el_clamped - l:sl + 1
        let l:new_count = len(l:replacement)
        let l:common = min([l:old_count, l:new_count])
        if l:common > 0
            call setbufline(l:bufnr, l:sl, l:replacement[: l:common - 1])
        endif
        if l:new_count > l:old_count
            call appendbufline(l:bufnr, l:sl + l:old_count - 1, l:replacement[l:old_count :])
        elseif l:old_count > l:new_count
            call deletebufline(l:bufnr, l:sl + l:new_count, l:el_clamped)
        endif
    endfor
endfunction

function! wplus#lsp#edits#rename() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#server#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:pos = getcurpos()
    if wplus#lsp#rpc#supports(l:ft, 'textDocument/prepareRename')
        if wplus#lsp#rpc#request_pending(l:ft, 'textDocument/prepareRename', bufnr('%'), '')
            return
        endif
        " Validate the symbol is renameable before prompting.
        call wplus#lsp#rpc#send(l:ft, 'textDocument/prepareRename', {'textDocument': {'uri': l:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position(l:pos)}, 0, 1)
    else
        call wplus#lsp#edits#do_rename(l:ft, l:uri, l:pos)
    endif
endfunction

function! wplus#lsp#edits#do_rename(ft, uri, pos) abort
    let l:word = expand('<cword>')
    let l:new_name = input('New name: ', l:word)
    if empty(l:new_name) || l:new_name ==# l:word | return | endif
    call wplus#lsp#rpc#send(a:ft, 'textDocument/rename', {'textDocument': {'uri': a:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position(a:pos), 'newName': l:new_name}, 0, 1)
endfunction

function! wplus#lsp#edits#on_prepare_rename(ft, result, ...) abort
    let l:req = a:0 ? a:1 : {}
    let l:req_buf = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if bufnr('%') != l:req_buf
        return
    endif
    if !wplus#lsp#protocol#prepare_rename_valid(a:result)
        call wplus#util#warn_msg('lsp', 'symbol is not renameable at cursor')
        return
    endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    let l:pos = getcurpos()
    call wplus#lsp#edits#do_rename(a:ft, l:uri, l:pos)
endfunction

function! wplus#lsp#edits#preview_rename(edit) abort
    let l:lines = wplus#lsp#protocol#rename_preview_lines(a:edit)
    if empty(l:lines)
        call wplus#lsp#edits#apply_workspace_edit(a:edit)
        return
    endif
    let l:options = ['Apply'] + l:lines + ['Cancel']
    call wplus#lsp#popup#close(wplus#lsp#state#get('menu_winid'))
    call wplus#lsp#state#set('menu_winid', popup_menu(l:options, {
        \ 'callback': {id, idx -> idx == 1 ? wplus#lsp#edits#apply_workspace_edit(a:edit) : 0},
        \ 'title': ' Rename Preview ',
        \ }))
endfunction

function! wplus#lsp#edits#code_action() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#server#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    if wplus#lsp#rpc#request_pending(l:ft, 'textDocument/codeAction', bufnr('%'), '')
        return
    endif
    let l:pos = getcurpos()
    let l:diags = get(b:, 'wplus_lsp_diags', {})
    let l:line_diags = get(l:diags, l:pos[1], [])
    call wplus#lsp#rpc#send(l:ft, 'textDocument/codeAction', {'textDocument': {'uri': l:uri}, 'range': {'start': {'line': l:pos[1] - 1, 'character': 0}, 'end': {'line': l:pos[1], 'character': 0}}, 'context': {'diagnostics': l:line_diags}}, 0, 1)
endfunction

function! wplus#lsp#edits#organize_imports() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#server#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:params = {
        \ 'textDocument': {'uri': l:uri},
        \ 'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': line('$'), 'character': 0}},
        \ 'context': {'diagnostics': [], 'only': ['source.organizeImports']},
        \ }
    if wplus#lsp#rpc#request_pending(l:ft, 'textDocument/codeAction', bufnr('%'), 'organize_imports')
        return
    endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/codeAction', l:params, 0, 1, 'organize_imports')
endfunction

function! wplus#lsp#edits#execute_organize_imports(ft, result) abort
    let l:action = wplus#lsp#protocol#find_organize_imports_action(a:result)
    if !empty(l:action)
        call wplus#lsp#edits#execute_code_action(a:ft, l:action)
    endif
endfunction

function! wplus#lsp#edits#show_code_actions(ft, result) abort
    if type(a:result) != v:t_list || empty(a:result) | return | endif
    let l:actions = a:result
    let l:options = []
    for l:a in l:actions
        call add(l:options, type(l:a) == v:t_string ? l:a : get(l:a, 'title', ''))
    endfor
    call wplus#lsp#popup#close(wplus#lsp#state#get('menu_winid'))
    call wplus#lsp#state#set('menu_winid', popup_menu(l:options, {
        \ 'callback': {id, idx -> idx > 0 ? wplus#lsp#edits#execute_code_action(a:ft, l:actions[idx - 1]) : 0},
        \ 'title': ' Code Actions ',
        \ }))
endfunction

function! wplus#lsp#edits#execute_code_action(ft, action) abort
    if type(a:action) == v:t_dict
        let l:edit = get(a:action, 'edit', v:null)
        if type(l:edit) == v:t_dict
            call wplus#lsp#edits#apply_workspace_edit(l:edit)
        endif
        let l:cmd_val = get(a:action, 'command', v:null)
        if type(l:cmd_val) == v:t_string && !empty(l:cmd_val)
            call wplus#lsp#rpc#send(a:ft, 'workspace/executeCommand', {'command': l:cmd_val, 'arguments': []})
        elseif type(l:cmd_val) == v:t_dict && !empty(get(l:cmd_val, 'command', ''))
            call wplus#lsp#rpc#send(a:ft, 'workspace/executeCommand', {'command': l:cmd_val.command, 'arguments': get(l:cmd_val, 'arguments', [])})
        endif
    endif
endfunction

function! wplus#lsp#edits#format(bufnr) abort
    let l:buf = a:bufnr == 0 ? bufnr('%') : a:bufnr
    call wplus#lsp#server#flush_changes(l:buf)
    let l:ft = getbufvar(l:buf, '&filetype', '')
    if !wplus#lsp#rpc#supports(l:ft, 'textDocument/formatting') | return 0 | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(l:buf)
    if empty(l:uri) | return 0 | endif
    let l:tabsize = getbufvar(l:buf, '&shiftwidth', 4)
    if l:tabsize == 0 | let l:tabsize = getbufvar(l:buf, '&tabstop', 4) | endif
    let l:insert_spaces = getbufvar(l:buf, '&expandtab', 1) ? v:true : v:false
    return wplus#lsp#rpc#send(l:ft, 'textDocument/formatting', {
        \ 'textDocument': {'uri': l:uri},
        \ 'options': {'tabSize': l:tabsize, 'insertSpaces': l:insert_spaces}
        \ }, 0, 1) > 0
endfunction
