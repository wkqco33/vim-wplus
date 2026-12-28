" test/test_explorer_meta.vim — Explorer Git status badges, LSP diagnostics rollup, and tree filter

function! Test_explorer_meta_git_status_quoted_and_korean_paths() abort
    let l:root = '/tmp/wplus_exp_meta_quoted'
    let l:lines = [
        \ 'A  "한글 파일.txt"',
        \ '?? "quote\"name.txt"',
        \ ' M "back\\slash.txt"',
        \ ]
    let l:map = wplus#explorer#meta#parse_git_status(l:root, l:lines)
    call assert_equal('A', get(l:map, l:root . '/한글 파일.txt', ''),
        \ 'Quoted UTF-8 paths must match the real filename')
    call assert_equal('?', get(l:map, l:root . '/quote"name.txt', ''),
        \ 'Escaped quotes in git output must be unescaped')
    call assert_equal('M', get(l:map, l:root . '/back\slash.txt', ''),
        \ 'Escaped backslashes in git output must be unescaped')
endfunction

function! Test_explorer_meta_ignores_stale_git_callback() abort
    call wplus#explorer#meta#_test_set_request_id(2)
    let l:stale = []
    call wplus#explorer#meta#_test_on_git_close(1, '/tmp/root', [' M a.go'], {m -> add(l:stale, m)})
    call assert_equal([], l:stale, 'A callback from an older git request must be ignored')

    let l:fresh = []
    call wplus#explorer#meta#_test_on_git_close(2, '/tmp/root', [' M a.go'], {m -> add(l:fresh, m)})
    call assert_equal(1, len(l:fresh), 'The current git request callback must run')
    call assert_equal('M', get(l:fresh[0], '/tmp/root/a.go', ''))
endfunction

function! Test_explorer_meta_git_status_and_dir_rollup() abort
    let l:root = '/tmp/wplus_exp_meta_git'
    let l:lines = [
        \ ' M src/a.go',
        \ '?? src/new.go',
        \ 'A  pkg/b.go',
        \ ' D old.go',
        \ ]
    let l:map = wplus#explorer#meta#parse_git_status(l:root, l:lines)

    call assert_equal('M', get(l:map, l:root . '/src/a.go', ''))
    call assert_equal('?', get(l:map, l:root . '/src/new.go', ''))
    call assert_equal('A', get(l:map, l:root . '/pkg/b.go', ''))
    call assert_equal('D', get(l:map, l:root . '/old.go', ''))
    call assert_equal('M', get(l:map, l:root . '/src', ''), 'Directory should roll up M over ?')
    call assert_equal('A', get(l:map, l:root . '/pkg', ''), 'Directory should roll up A')
endfunction

function! Test_explorer_meta_lsp_diag_rollup() abort
    let l:root = tempname()
    let l:save_cwd = getcwd()
    let l:bufs = []
    try
        call mkdir(l:root . '/src', 'p')
        let l:fa = l:root . '/src/a.go'
        let l:fb = l:root . '/src/b.go'
        call writefile(['package main'], l:fa)
        call writefile(['package main'], l:fb)

        execute 'edit!' fnameescape(l:fa)
        setlocal bufhidden=hide
        let b:wplus_lsp_diag_counts = {'error': 2, 'warn': 1}
        call add(l:bufs, bufnr('%'))

        execute 'edit!' fnameescape(l:fb)
        setlocal bufhidden=hide
        let b:wplus_lsp_diag_counts = {'error': 0, 'warn': 3}
        call add(l:bufs, bufnr('%'))

        let l:dmap = wplus#explorer#meta#collect_diag_map(l:root)
        call assert_equal('E', get(l:dmap, resolve(l:fa), ''))
        call assert_equal('W', get(l:dmap, resolve(l:fb), ''))
        call assert_equal('E', get(l:dmap, resolve(l:root . '/src'), ''), 'Directory should roll up E over W')
    finally
        silent! execute 'cd' fnameescape(l:save_cwd)
        for l:b in l:bufs
            silent! execute 'bwipeout!' l:b
        endfor
        call delete(l:root, 'rf')
    endtry
endfunction

function! Test_explorer_filter_and_badges_render_within_width() abort
    call wplus#explorer#setup()
    let l:tmpdir = tempname()
    let l:save_cwd = getcwd()
    let l:saved_width = g:wplus_explorer_width
    try
        call mkdir(l:tmpdir . '/src', 'p')
        call mkdir(l:tmpdir . '/docs', 'p')
        call writefile(['package main'], l:tmpdir . '/src/target_very_long_name.go')
        call writefile(['package main'], l:tmpdir . '/src/other.go')
        call writefile(['# doc'], l:tmpdir . '/docs/readme.md')

        execute 'cd' fnameescape(l:tmpdir)
        let g:wplus_explorer_width = 18
        call wplus#explorer#toggle()

        call wplus#explorer#_test_set_git_map({
            \ l:tmpdir . '/src/target_very_long_name.go': 'M',
            \ l:tmpdir . '/src': 'M',
            \ })
        call wplus#explorer#_test_set_filter('target')

        let l:lines = getline(1, '$')
        let l:joined = join(l:lines, "\n")
        call assert_match('\[filter: target\]', l:lines[0], 'Header should display active filter')
        call assert_match('target', l:joined, 'Matching file should appear')
        call assert_match('\[M\]', l:joined, 'Git badge should render alongside matching entry')
        call assert_notmatch('other\.go', l:joined, 'Non-matching file should be hidden when filter active')
        call assert_notmatch('readme\.md', l:joined, 'Non-matching directory/file should be hidden')

        for l:line in l:lines[1 :]
            call assert_true(strdisplaywidth(l:line) <= 18, 'Badged explorer line must fit within width: ' . l:line)
        endfor

        " Clearing filter restores full tree
        call wplus#explorer#_test_set_filter('')
        let l:restored = join(getline(1, '$'), "\n")
        call assert_match('docs', l:restored, 'Clearing filter must restore all entries')
        call assert_notmatch('\[filter:', getline(1), 'Header should drop filter indicator')
        call wplus#explorer#toggle()
    finally
        call wplus#explorer#_test_set_filter('')
        call wplus#explorer#_test_set_git_map({})
        let g:wplus_explorer_width = l:saved_width
        execute 'cd' fnameescape(l:save_cwd)
        call delete(l:tmpdir, 'rf')
    endtry
endfunction

function! Test_explorer_meta_matches_symlinked_git_map_paths() abort
    if !has('unix')
        return
    endif
    call wplus#explorer#setup()
    let l:base = tempname()
    let l:real_dir = l:base . '/real'
    let l:link_dir = l:base . '/link'
    let l:save_cwd = getcwd()
    try
        call mkdir(l:real_dir . '/src', 'p')
        call writefile(['package main'], l:real_dir . '/src/app.go')
        call system('ln -s ' . shellescape(l:real_dir) . ' ' . shellescape(l:link_dir))

        " Open explorer on the resolved real path, while git_map uses symlinked path
        execute 'cd' fnameescape(resolve(l:real_dir))
        call wplus#explorer#toggle()
        call wplus#explorer#_test_set_git_map({
            \ l:link_dir . '/src/app.go': 'M',
            \ l:link_dir . '/src': 'M',
            \ })
        call wplus#explorer#_test_set_filter('app')

        let l:joined = join(getline(1, '$'), "\n")
        call assert_match('\[M\]', l:joined, 'Badge must match even when map keys use symlink path')
        call wplus#explorer#toggle()
    finally
        call wplus#explorer#_test_set_filter('')
        call wplus#explorer#_test_set_git_map({})
        execute 'cd' fnameescape(l:save_cwd)
        call delete(l:base, 'rf')
    endtry
endfunction
