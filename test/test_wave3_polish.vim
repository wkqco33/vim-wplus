" test/test_wave3_polish.vim — Tests for Feature Wave 3 enhancements

function! Test_markdown_scroll_sync_ratio_and_live_script() abort
    call wplus#markdown#setup()

    call assert_equal('0.0000', wplus#markdown#scroll_ratio(1, 1))
    call assert_equal('0.0000', wplus#markdown#scroll_ratio(1, 11))
    call assert_equal('0.5000', wplus#markdown#scroll_ratio(6, 11))
    call assert_equal('1.0000', wplus#markdown#scroll_ratio(11, 11))

    let l:doc_sync = wplus#markdown#render_document(['# Hi'], {'live': 1, 'scroll_sync': 1})
    call assert_match('/scroll', l:doc_sync)
    call assert_match('window\.scrollTo', l:doc_sync)

    let l:doc_nosync = wplus#markdown#render_document(['# Hi'], {'live': 1, 'scroll_sync': 0})
    call assert_notmatch('/scroll', l:doc_nosync)

    let l:srv = join(wplus#markdown#_test_server_script(), "\n")
    call assert_match('"/scroll"', l:srv)
    call assert_match('"scroll\.txt"', l:srv)
endfunction

function! Test_terminal_multi_slot_commands_and_prune() abort
    call wplus#terminal#setup()
    call assert_equal(2, exists(':WterminalToggle'))
    call assert_equal(2, exists(':WplusTerminalToggle'))
    call assert_equal(2, exists(':WterminalNext'))
    call assert_equal(2, exists(':WterminalList'))

    call wplus#terminal#_test_reset()
    try
        call wplus#terminal#_test_set_slot(1, 999999)
        call assert_equal([], wplus#terminal#slots(),
            \ 'Dead or nonexistent terminal buffers must be pruned from slots()')
    finally
        call wplus#terminal#_test_reset()
    endtry
endfunction

function! Test_vscode_extended_keymaps_and_health_hygiene() abort
    call wplus#keys#setup()
    call wplus#commentary#setup()
    call wplus#multicursor#setup()

    let l:saved = get(g:, 'wplus_vscode_keymaps', 0)
    let g:wplus_vscode_keymaps = 1
    call wplus#vscode#setup()

    try
        call assert_match('WplusActions', maparg('<F1>', 'n'))
        call assert_match('WplusActions', maparg('<C-S-P>', 'n'))
        call assert_match(':m \.-2', maparg('<A-Up>', 'n'))
        call assert_match(':m \.+1', maparg('<A-Down>', 'n'))
        call assert_equal('yyP', maparg('<S-A-Up>', 'n'))
        call assert_equal('yyp', maparg('<S-A-Down>', 'n'))
        call assert_match('wplus#commentary#toggle_line', maparg('<C-/>', 'n'))
        call assert_match('wplus#commentary#toggle_line', maparg('<C-_>', 'n'))
        call assert_match('wplus#commentary#toggle_range', maparg('<C-/>', 'x'))
        call assert_match('WmulticursorAddNext', maparg('<C-d>', 'n'))

        " VS Code keymaps must remain free of native-key hijacks and prefix shadows
        call assert_equal([], wplus#health#hijacked_native_keys())
        call assert_equal([], wplus#health#shadowed_maps('n'))
        call assert_equal([], wplus#health#shadowed_maps('x'))
    finally
        let g:wplus_vscode_keymaps = l:saved
        for l:k in ['<F12>', '<S-F12>', '<A-F12>', '<F2>', '<C-.>', '<C-S-Space>',
                    \ '<C-S-M>', '<C-T>', '<C-S-H>', '<C-S-F>', '<C-p>', '<C-S-O>',
                    \ '<C-S-E>', '<C-`>', '<C-S-C>', '<C-S-K>', '<C-Enter>',
                    \ '<C-S-Enter>', '<C-S-\>', '<C-S-[>', '<C-S-]>', '<C-Tab>',
                    \ '<C-S-Tab>', '<C-PageDown>', '<C-PageUp>', '<F1>', '<C-S-P>',
                    \ '<A-Up>', '<A-Down>', '<S-A-Up>', '<S-A-Down>', '<C-/>',
                    \ '<C-_>', '<C-d>']
            silent! execute 'nunmap' l:k
        endfor
        for l:k in ['<C-S-F>', '<A-Up>', '<A-Down>', '<C-/>', '<C-_>']
            silent! execute 'xunmap' l:k
        endfor
        for l:k in ['<C-S-Space>', '<C-Space>', '<C-@>']
            silent! execute 'iunmap' l:k
        endfor
    endtry
endfunction
