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
