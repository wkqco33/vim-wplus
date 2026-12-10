" Tests for LSP status indicator in statusline

function! Test_lsp_status_states_and_statusline() abort
    call wplus#theme#setup()
    call wplus#statusline#setup()

    enew!
    setlocal buftype= bufhidden=wipe noswapfile filetype=wplustestlang
    let l:saved_enabled = get(g:, 'wplus_lsp_enabled', 1)
    let l:saved_servers = deepcopy(get(g:, 'wplus_lsp_servers', {}))
    try
        let g:wplus_lsp_servers = {'wplustestlang': {'cmd': ['fake-lsp-srv']}}

        " 1. Disabled
        let g:wplus_lsp_enabled = 0
        let l:st = wplus#lsp#status()
        call assert_equal('disabled', l:st.state)
        call assert_match('LSP:off', wplus#statusline#active())

        " 2. Enabled, not running -> inactive
        let g:wplus_lsp_enabled = 1
        call wplus#lsp#_test_set_status_override({})
        let l:st = wplus#lsp#status()
        call assert_equal('inactive', l:st.state)
        call assert_equal('fake-lsp-srv', l:st.server)
        call assert_match('LSP:off', wplus#statusline#active())

        " 3. Starting
        call wplus#lsp#_test_set_status_override({'state': 'starting', 'server': 'fake-lsp-srv'})
        call assert_equal('starting', wplus#lsp#status().state)
        call assert_match('LSP:fake-lsp-srv…', wplus#statusline#active())

        " 4. Active
        call wplus#lsp#_test_set_status_override({'state': 'active', 'server': 'fake-lsp-srv'})
        call assert_equal('active', wplus#lsp#status().state)
        call assert_match('LSP:fake-lsp-srv', wplus#statusline#active())

        " 5. Special buffer omits LSP indicator
        setlocal buftype=nofile
        call assert_notmatch('LSP:', wplus#statusline#active())
    finally
        call wplus#lsp#_test_set_status_override({})
        let g:wplus_lsp_enabled = l:saved_enabled
        let g:wplus_lsp_servers = l:saved_servers
        bwipeout!
    endtry
endfunction

function! Test_lsp_fallback_picks_first_executable_candidate() abort
    let l:saved_servers = deepcopy(get(g:, 'wplus_lsp_servers', {}))
    let l:saved_enabled = get(g:, 'wplus_lsp_enabled', 1)
    try
        let g:wplus_lsp_enabled = 1
        let g:wplus_lsp_servers = {
            \ 'wplusfallbackft': [
            \   {'cmd': ['nonexistent_lsp_primary_xyz', '--stdio']},
            \   {'cmd': ['sh', '-c', 'exit 0']},
            \ ],
            \ }
        enew!
        setlocal buftype= bufhidden=wipe noswapfile filetype=wplusfallbackft
        call wplus#lsp#_test_set_status_override({})
        let l:st = wplus#lsp#status()
        call assert_equal('sh', l:st.server, 'Should fall back to first executable candidate')
        bwipeout!
    finally
        call wplus#lsp#_test_set_status_override({})
        let g:wplus_lsp_servers = l:saved_servers
        let g:wplus_lsp_enabled = l:saved_enabled
    endtry
endfunction
