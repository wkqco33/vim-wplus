" Tests for indent guide scoping and Vim-native tabline rendering

function! Test_indent_matches_only_leading_spaces() abort
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile
    setlocal shiftwidth=4 expandtab
    syntax on
    call setline(1, [
        \ '            echo hello world',
        \ 'abcd efgh ijkl',
        \ '# ab cd efgh',
        \ ])
    call wplus#indent#enable()

    " Leading indent spaces at cols 5 and 9 on line 1 should match WplusIndentGuide
    call assert_equal('WplusIndentGuide', synIDattr(synID(1, 5, 1), 'name'))
    call assert_equal('WplusIndentGuide', synIDattr(synID(1, 9, 1), 'name'))

    " Mid-line spaces at col 5 on lines 2 and 3 must NOT match WplusIndentGuide
    call assert_notequal('WplusIndentGuide', synIDattr(synID(2, 5, 1), 'name'))
    call assert_notequal('WplusIndentGuide', synIDattr(synID(3, 5, 1), 'name'))

    bwipeout!
endfunction

function! Test_tabline_render_has_no_raw_click_syntax_in_vim() abort
    enew!
    setlocal buftype= bufhidden=wipe noswapfile
    let l:rendered = wplus#tabline#render()
    if !has('nvim')
        call assert_notmatch('wplus#tabline#click@', l:rendered,
            \ 'Vim tabline must not emit Neovim-only %@func@ click syntax')
    endif
    bwipeout!
endfunction
