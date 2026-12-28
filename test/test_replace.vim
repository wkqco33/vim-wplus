" test/test_replace.vim — Project-wide search & replace with line diff preview

function! Test_replace_collect_matches_with_glob_and_literal_substitution() abort
    let l:root = tempname()
    try
        call mkdir(l:root . '/sub', 'p')
        call writefile(['val = foo_old(1)', 'other = 2'], l:root . '/a.py')
        call writefile(['res = foo_old(2)'], l:root . '/b.py')
        call writefile(['note foo_old here'], l:root . '/sub/c.txt')

        let l:matches = wplus#replace#collect_matches(l:root, 'foo_old', 'bar&baz\1', '*.py')
        call assert_equal(2, len(l:matches), 'Glob *.py must include only Python files')
        let l:files = sort(map(copy(l:matches), 'v:val.file'))
        call assert_equal(['a.py', 'b.py'], l:files)
        call assert_equal('val = bar&baz\1(1)', filter(copy(l:matches), 'v:val.file ==# "a.py"')[0].after,
            \ 'Replacement must treat &, ~, and backslashes literally')
    finally
        call delete(l:root, 'rf')
    endtry
endfunction

function! Test_replace_persists_hidden_loaded_buffer() abort
    call wplus#replace#setup()
    let l:base = tempname()
    let l:root = l:base . '/proj'
    let l:bufs = []
    try
        call mkdir(l:root, 'p')
        call writefile(['x = foo_old'], l:root . '/a.py')
        call writefile(['y = foo_old'], l:root . '/b.py')

        call wplus#replace#open_with(l:root, 'foo_old', 'foo_new', '')
        execute 'badd' fnameescape(l:root . '/a.py')
        let l:abuf = bufnr(fnameescape(l:root . '/a.py'))
        call bufload(l:abuf)
        call add(l:bufs, l:abuf)
        execute 'edit' fnameescape(l:root . '/b.py')
        call add(l:bufs, bufnr('%'))

        call wplus#replace#apply_selected(1)
        call assert_equal(['x = foo_new'], readfile(l:root . '/a.py'),
            \ 'Hidden loaded buffers must be written to disk')
        call assert_equal(['y = foo_new'], readfile(l:root . '/b.py'))
        call assert_equal([], wplus#replace#collect_matches(l:root, 'foo_old', 'foo_new', ''),
            \ 'Replacement must not leave matches after saving hidden buffers')
    finally
        let l:rbuf = bufnr('^WplusReplace$')
        if l:rbuf != -1
            silent! execute 'bwipeout!' l:rbuf
        endif
        for l:b in l:bufs
            silent! execute 'bwipeout!' l:b
        endfor
        call delete(l:base, 'rf')
    endtry
endfunction

function! Test_replace_toggle_and_apply_selected_only() abort
    call wplus#replace#setup()
    let l:base = tempname()
    let l:root = l:base . '/proj'
    let l:outside = l:base . '/outside.py'
    try
        call mkdir(l:root, 'p')
        call writefile(['x = foo_old'], l:root . '/a.py')
        call writefile(['y = foo_old'], l:root . '/b.py')
        call writefile(['z = foo_old'], l:outside)

        call wplus#replace#open_with(l:root, 'foo_old', 'foo_new', '')
        let l:rbuf = bufnr('^WplusReplace$')
        call assert_true(l:rbuf != -1, 'WplusReplace buffer should open')
        let l:text = join(getbufline(l:rbuf, 1, '$'), "\n")
        call assert_match('\[x\]', l:text, 'Preview should mark included matches with [x]')
        call assert_match('- x = foo_old', l:text, 'Preview should show before line')
        call assert_match('+ x = foo_new', l:text, 'Preview should show after line')

        " Uncheck item 0 (a.py) while keeping item 1 (b.py) checked
        call wplus#replace#_test_toggle_index(0)
        let l:text2 = join(getbufline(l:rbuf, 1, '$'), "\n")
        call assert_match('\[ \]', l:text2, 'Toggled item should render [ ]')

        call wplus#replace#apply_selected(1)
        call assert_equal(['x = foo_old'], readfile(l:root . '/a.py'), 'Unchecked match must not be modified')
        call assert_equal(['y = foo_new'], readfile(l:root . '/b.py'), 'Checked match must be replaced')

        " Path outside project root must be rejected
        call wplus#replace#_test_set_matches(l:root, 'foo_old', 'foo_new', [{
            \ 'file': '../outside.py',
            \ 'path': l:outside,
            \ 'lnum': 1,
            \ 'col': 5,
            \ 'line': 'z = foo_old',
            \ 'after': 'z = foo_new',
            \ 'included': 1,
            \ }])
        call wplus#replace#apply_selected(1)
        call assert_equal(['z = foo_old'], readfile(l:outside), 'Files outside root must never be modified')
    finally
        let l:rbuf = bufnr('^WplusReplace$')
        if l:rbuf != -1
            silent! execute 'bwipeout!' l:rbuf
        endif
        call delete(l:base, 'rf')
    endtry
endfunction
