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

function! Test_indent_skips_nomodifiable_and_quickfix() abort
    enew!
    setlocal buftype=quickfix bufhidden=wipe noswapfile
    syntax on
    call setline(1, ['    foo.c:1: err'])
    call wplus#indent#enable()
    call assert_notequal('WplusIndentGuide', synIDattr(synID(1, 1, 1), 'name'),
        \ 'Indent guide must skip quickfix buffers')
    bwipeout!

    enew!
    setlocal buftype= bufhidden=wipe noswapfile
    call setline(1, ['        nested line'])
    setlocal nomodifiable
    syntax on
    call wplus#indent#enable()
    call assert_notequal('WplusIndentGuide', synIDattr(synID(1, 5, 1), 'name'),
        \ 'Indent guide must skip nomodifiable buffers')
    bwipeout!
endfunction

function! Test_tabline_windows_around_active_buffer() abort
    let l:saved_cols = &columns
    let l:bufs = []
    try
        set columns=40
        for l:i in range(1, 8)
            enew
            setlocal buftype= bufhidden=hide noswapfile
            execute 'file' fnameescape('long_buffer_name_' . l:i . '.txt')
            call add(l:bufs, bufnr('%'))
        endfor
        execute 'buffer' l:bufs[4]
        let l:rendered = wplus#tabline#render()
        call assert_match('long_buffer_name_5\.txt', l:rendered,
            \ 'Tabline must keep active buffer visible when columns are narrow')
        call assert_match('«\|»', l:rendered,
            \ 'Tabline must show overflow indicator when buffers are clipped')
    finally
        let &columns = l:saved_cols
        for l:b in l:bufs
            if bufexists(l:b)
                execute 'silent! bwipeout!' l:b
            endif
        endfor
    endtry
endfunction
