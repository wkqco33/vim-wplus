" test/test_lsp_handshake.vim — LSP document sync waits for the initialize handshake

function! Test_lsp_did_open_waits_for_initialize() abort
    call wplus#lsp#setup()
    let l:saved_servers = deepcopy(g:wplus_lsp_servers)
    let l:tmp = tempname()
    call mkdir(l:tmp . '/.git', 'p')
    let l:file = l:tmp . '/a.py'
    call writefile(['print("a")'], l:file)
    try
        " 'sleep' stays alive without answering initialize, so the server is
        " running but not initialized yet.
        let g:wplus_lsp_servers = {'python': ['sleep', '30']}
        execute 'edit' fnameescape(l:file)
        setfiletype python
        call wplus#lsp#server#did_open('python', bufnr('%'))

        call assert_equal(0, wplus#lsp#_test_server_initialized('python'),
            \ 'fake server should not be initialized yet')
        call assert_true(empty(wplus#lsp#_test_opened_uris('python')),
            \ 'didOpen must not be sent before the initialized notification')
        call assert_notequal('', getbufvar(bufnr('%'), 'wplus_lsp_uri', ''),
            \ 'buffer should keep its LSP URI for the deferred didOpen')
        call assert_equal(0, wplus#lsp#rpc#send('python', 'textDocument/documentSymbol',
            \ {'textDocument': {'uri': wplus#lsp#protocol#get_buf_uri(bufnr('%'))}}),
            \ 'requests must be dropped before the initialize response')
    finally
        call wplus#lsp#stop_all()
        let g:wplus_lsp_servers = l:saved_servers
        execute 'bwipeout!'
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_lsp_did_open_runs_after_initialize_response() abort
    call wplus#lsp#setup()
    let l:saved_servers = deepcopy(g:wplus_lsp_servers)
    let l:tmp = tempname()
    call mkdir(l:tmp . '/.git', 'p')
    let l:file = l:tmp . '/a.py'
    call writefile(['print("a")'], l:file)
    try
        let g:wplus_lsp_servers = {'python': ['sleep', '30']}
        execute 'edit' fnameescape(l:file)
        setfiletype python
        call wplus#lsp#server#did_open('python', bufnr('%'))

        " Feed the initialize response the way the JSON-RPC reader would.
        let l:body = '{"jsonrpc":"2.0","id":1,"result":{"capabilities":{}}}'
        call wplus#lsp#_test_process_stdout('python',
            \ 'Content-Length: ' . strlen(l:body) . "\r\n\r\n" . l:body)

        call assert_equal(1, wplus#lsp#_test_server_initialized('python'),
            \ 'initialize response should mark the server initialized')
        call assert_true(has_key(wplus#lsp#_test_opened_uris('python'),
            \ wplus#lsp#protocol#get_buf_uri(bufnr('%'))),
            \ 'didOpen should be sent once initialize completes')
        call assert_notequal(0, wplus#lsp#rpc#send('python', 'textDocument/documentSymbol',
            \ {'textDocument': {'uri': wplus#lsp#protocol#get_buf_uri(bufnr('%'))}}),
            \ 'requests must be sent once initialize completes')
    finally
        call wplus#lsp#stop_all()
        let g:wplus_lsp_servers = l:saved_servers
        execute 'bwipeout!'
        call delete(l:tmp, 'rf')
    endtry
endfunction
