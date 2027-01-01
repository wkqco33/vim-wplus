" Tests for indent guide scoping and Vim-native tabline rendering

" E28 only occurs while the groups are unregistered, and test/vimrc already
" registers them at startup, so the check needs a clean child Vim.
function! Test_indent_clear_leaves_no_errmsg() abort
    let l:script = tempname()
    let l:report = tempname()
    call writefile([
        \ 'set shiftwidth=4',
        \ 'let g:out = [hlexists("WplusIndentLead")]',
        \ 'let v:errmsg = ""',
        \ 'call wplus#indent#disable()',
        \ 'call add(g:out, v:errmsg)',
        \ 'let v:errmsg = ""',
        \ 'call wplus#indent#enable()',
        \ 'call add(g:out, v:errmsg)',
        \ 'call add(g:out, execute("syntax list") =~# "WplusIndentLead")',
        \ 'call wplus#indent#disable()',
        \ 'call add(g:out, v:errmsg)',
        \ 'call add(g:out, execute("syntax list") =~# "WplusIndentLead")',
        \ 'call writefile([json_encode(g:out)], ' . string(l:report) . ')',
        \ 'qa!',
        \ ], l:script)
    try
        call system(join(map([v:progpath, '-Nu', 'NONE', '-i', 'NONE', '-n', '-es',
            \ '--cmd', 'let &runtimepath = ' . string(&runtimepath),
            \ '-S', l:script], 'shellescape(v:val)'), ' ') . ' </dev/null')
        call assert_true(filereadable(l:report), 'Child Vim must write its report')
        if filereadable(l:report)
            call assert_equal([0, '', '', 1, '', 0], json_decode(readfile(l:report)[0]),
                \ '[registered, disable, enable, items, disable again, items]')
        endif
    finally
        call delete(l:script)
        call delete(l:report)
    endtry
endfunction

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
