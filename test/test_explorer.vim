" test/test_explorer.vim — Unit tests for wplus file explorer

function! Test_explorer_normalize_and_item_at() abort
    call wplus#explorer#setup()
    
    " Test toggle opens explorer buffer
    call wplus#explorer#toggle()
    let l:buf = bufnr('^WplusExplorer$')
    call assert_true(l:buf != -1, 'Explorer buffer should be created on toggle')
    call assert_equal('wplus-explorer', getbufvar(l:buf, '&filetype'), 'Filetype should be wplus-explorer')
    
    " Close explorer
    call wplus#explorer#toggle()
    call assert_equal(-1, bufwinid(l:buf), 'Explorer window should be closed on second toggle')
endfunction

function! Test_explorer_ignore_files() abort
    let g:wplus_explorer_ignore = ['test_ignore_file.txt']
    call wplus#explorer#setup()
    
    " Create temp test directory
    let l:tmpdir = tempname()
    call mkdir(l:tmpdir, 'p')
    call writefile(['hello'], l:tmpdir . '/visible.txt')
    call writefile(['secret'], l:tmpdir . '/test_ignore_file.txt')
    
    let l:save_cwd = getcwd()
    execute 'cd' fnameescape(l:tmpdir)
    
    call wplus#explorer#toggle()
    let l:lines = getline(1, '$')
    
    let l:has_visible = 0
    let l:has_ignored = 0
    for l:line in l:lines
        if l:line =~# 'visible\.txt' | let l:has_visible = 1 | endif
        if l:line =~# 'test_ignore_file\.txt' | let l:has_ignored = 1 | endif
    endfor
    
    call assert_true(l:has_visible, 'visible.txt should be in the tree')
    call assert_false(l:has_ignored, 'Ignored file should not be rendered in the tree')
    
    call wplus#explorer#toggle()
    execute 'cd' fnameescape(l:save_cwd)
    call delete(l:tmpdir, 'rf')
    let g:wplus_explorer_ignore = []
endfunction

function! Test_explorer_reveal_current_file() abort
    call wplus#explorer#setup()
    let l:tmpdir = tempname()
    let l:nested = l:tmpdir . '/sub/deep'
    call mkdir(l:nested, 'p')
    let l:file = l:nested . '/target.txt'
    call writefile(['target'], l:file)

    let l:save_cwd = getcwd()
    execute 'cd' fnameescape(l:tmpdir)

    " Reveal target file
    call wplus#explorer#reveal(l:file)
    let l:buf = bufnr('^WplusExplorer$')
    call assert_true(l:buf != -1, 'Explorer should open on reveal')
    call assert_true(getline('.') =~# 'target\.txt', 'Cursor should land on the revealed target file')

    call wplus#explorer#toggle()
    execute 'cd' fnameescape(l:save_cwd)
    call delete(l:tmpdir, 'rf')
endfunction

function! Test_explorer_safe_add_delete_and_multibyte_truncation() abort
    call wplus#explorer#setup()
    let l:tmpdir = tempname()
    call mkdir(l:tmpdir . '/only_hidden', 'p')
    call writefile(['SECRET=1'], l:tmpdir . '/only_hidden/.env')
    call writefile(['keep me'], l:tmpdir . '/existing.txt')
    let l:long_kr = '한글매우긴파일이름테스트용문서입니다.txt'
    call writefile(['kr'], l:tmpdir . '/' . l:long_kr)

    let l:save_cwd = getcwd()
    let l:saved_width = g:wplus_explorer_width
    try
        execute 'cd' fnameescape(l:tmpdir)
        let g:wplus_explorer_width = 18
        call wplus#explorer#toggle()

        " Multibyte truncation must not leave invalid UTF-8 bytes
        let l:lines = getline(1, '$')
        let l:kr_lines = filter(copy(l:lines), 'v:val =~# "한글"')
        call assert_equal(1, len(l:kr_lines), 'Korean file should appear in explorer')
        call assert_true(strdisplaywidth(l:kr_lines[0]) <= 18, 'Rendered line must fit within explorer width')
        call assert_equal('', matchstr(l:kr_lines[0], '[\x80-\xff]\%$'), 'Truncated UTF-8 line must not end with partial byte')

        " Adding an already-existing file must be rejected without truncating it
        let l:created = wplus#explorer#_test_create_entry(l:tmpdir, 'existing.txt')
        call assert_equal(0, l:created, 'Creating an already existing file must abort')
        call assert_equal(['keep me'], readfile(l:tmpdir . '/existing.txt'), 'Existing file contents must stay intact')

        " Adding nested new path should create parent dir and file
        let l:nested_ok = wplus#explorer#_test_create_entry(l:tmpdir, 'newsub/child.txt')
        call assert_equal(1, l:nested_ok, 'Creating nested file should succeed')
        call assert_equal(1, filereadable(l:tmpdir . '/newsub/child.txt'))

        " Directory with only dotfiles must be detected as non-empty
        call assert_true(wplus#explorer#_test_dir_is_nonempty(l:tmpdir . '/only_hidden'),
            \ 'Directory containing only hidden dotfiles must require recursive confirmation')

        call wplus#explorer#toggle()
    finally
        let g:wplus_explorer_width = l:saved_width
        execute 'cd' fnameescape(l:save_cwd)
        call delete(l:tmpdir, 'rf')
    endtry
endfunction
