" test/test_format.vim — Unit tests for smart formatter

function! Test_format_fallback_to_indent() abort
    call wplus#format#setup()
    enew!
    setlocal buftype= noswapfile
    setlocal modifiable
    setlocal filetype=unknownft
    setlocal expandtab shiftwidth=2 indentexpr=2
    try
        call setline(1, ['if true', 'x = 1', 'end'])
        Wformat
        call assert_equal('  x = 1', getline(2), 'Use Vim indent when LSP does not handle formatting')
    finally
        bwipeout!
    endtry
endfunction

function! Test_format_on_save_uses_sync_mode_and_empty_buf_allowed() abort
    call wplus#format#setup()
    call wplus#lsp#setup()
    call wplus#lsp#_test_set_caps('python', {'documentFormattingProvider': v:true})

    enew!
    setlocal buftype= noswapfile modifiable filetype=python
    setlocal expandtab shiftwidth=2 indentexpr=2
    call setline(1, ['if True:', 'x = 1'])
    " sync_only=1 (used by BufWritePre) must not return 1 via async LSP
    call assert_equal(0, wplus#format#_test_try_lsp(1),
        \ 'BufWritePre sync formatting must skip async LSP formatting')

    " Empty buffer must not emit false failure in stdin formatter path
    silent %delete _
    call assert_equal(1, wplus#format#_test_empty_stdin_ok(),
        \ 'Empty buffer should not be flagged as empty formatter output')

    bwipeout!
endfunction
