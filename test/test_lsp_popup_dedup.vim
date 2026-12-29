" test/test_lsp_popup_dedup.vim — LSP popups and pending requests must not duplicate

function! s:close_all_popups() abort
    for l:id in popup_list()
        call popup_close(l:id)
    endfor
endfunction

function! s:start_fake_server(ft) abort
    let l:tmp = tempname()
    call mkdir(l:tmp . '/.git', 'p')
    let l:file = l:tmp . '/a.txt'
    call writefile(['one', 'two', 'three'], l:file)
    execute 'edit' fnameescape(l:file)
    execute 'setlocal filetype=' . a:ft
    let l:body = '{"jsonrpc":"2.0","id":1,"result":{"capabilities":{"codeActionProvider":true,"renameProvider":true}}}'
    call wplus#lsp#_test_process_stdout(a:ft,
        \ 'Content-Length: ' . strlen(l:body) . "\r\n\r\n" . l:body)
    return l:tmp
endfunction

function! Test_lsp_diag_popup_does_not_stack() abort
    call wplus#lsp#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile
    call setline(1, ['one', 'two'])
    call setbufvar(bufnr('%'), 'wplus_lsp_diags', {'2': [{'msg': 'bad', 'sev': 2, 'col': 1}]})
    call cursor(2, 1)
    try
        call wplus#lsp#diagnostics#diag_popup()
        call wplus#lsp#diagnostics#diag_popup()
        call assert_equal(1, len(popup_list()), 'diag_popup must replace its previous popup')
    finally
        call s:close_all_popups()
        bwipeout!
    endtry
endfunction

function! Test_lsp_peek_definition_popup_does_not_stack() abort
    call wplus#lsp#setup()
    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    let l:file = l:tmp . '/peek.txt'
    call writefile(['one', 'two', 'three'], l:file)
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile
    let l:res = {'uri': wplus#lsp#protocol#get_uri(l:file),
        \ 'range': {'start': {'line': 1, 'character': 0}, 'end': {'line': 1, 'character': 3}}}
    try
        call wplus#lsp#navigation#peek_definition(l:res)
        call wplus#lsp#navigation#peek_definition(l:res)
        call assert_equal(1, len(popup_list()), 'peek_definition must replace its previous popup')
    finally
        call s:close_all_popups()
        bwipeout!
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_lsp_menu_popups_do_not_stack() abort
    call wplus#lsp#setup()
    let l:edit = {'changes': {wplus#lsp#protocol#get_uri('/tmp/other.txt'): [
        \ {'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 3}}, 'newText': 'x'}]}}
    try
        call wplus#lsp#edits#show_code_actions('go', [{'title': 'A'}, {'title': 'B'}])
        call wplus#lsp#edits#show_code_actions('go', [{'title': 'A'}, {'title': 'B'}])
        call assert_equal(1, len(popup_list()), 'code action menu must replace its previous popup')
        call wplus#lsp#edits#preview_rename(l:edit)
        call wplus#lsp#edits#preview_rename(l:edit)
        call assert_equal(1, len(popup_list()), 'rename preview must replace its previous popup')
        call wplus#lsp#edits#show_code_actions('go', [{'title': 'A'}])
        call assert_equal(1, len(popup_list()), 'a new LSP menu must replace an open rename preview')
    finally
        call s:close_all_popups()
    endtry
endfunction

function! Test_lsp_duplicate_code_action_request_ignored() abort
    call wplus#lsp#setup()
    let l:servers = deepcopy(g:wplus_lsp_servers)
    let l:ft = 'wplusdedup'
    let g:wplus_lsp_servers = {l:ft: ['sleep', '30']}
    let l:tmp = ''
    try
        let l:tmp = s:start_fake_server(l:ft)
        call wplus#lsp#edits#code_action()
        call wplus#lsp#edits#code_action()
        call assert_equal(1, wplus#lsp#_test_pending_request_count(l:ft, 'textDocument/codeAction', ''),
            \ 'second codeAction request must be ignored while the first is pending')
    finally
        call wplus#lsp#stop_all()
        let g:wplus_lsp_servers = l:servers
        execute 'bwipeout!'
        if !empty(l:tmp) | call delete(l:tmp, 'rf') | endif
    endtry
endfunction

function! Test_lsp_duplicate_rename_request_ignored() abort
    call wplus#lsp#setup()
    let l:servers = deepcopy(g:wplus_lsp_servers)
    let l:ft = 'wplusdedup'
    let g:wplus_lsp_servers = {l:ft: ['sleep', '30']}
    let l:tmp = ''
    try
        let l:tmp = s:start_fake_server(l:ft)
        call wplus#lsp#edits#rename()
        call wplus#lsp#edits#rename()
        call assert_equal(1, wplus#lsp#_test_pending_request_count(l:ft, 'textDocument/prepareRename', ''),
            \ 'second prepareRename request must be ignored while the first is pending')
    finally
        call wplus#lsp#stop_all()
        let g:wplus_lsp_servers = l:servers
        execute 'bwipeout!'
        if !empty(l:tmp) | call delete(l:tmp, 'rf') | endif
    endtry
endfunction
