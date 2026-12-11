" test/test_gitgutter.vim — Test gitgutter unified-diff parsers

function! Test_gitgutter_parse_diff_empty() abort
    call assert_equal([], wplus#gitgutter#_test_parse_diff([]), 'Empty diff should produce no hunks')
endfunction

function! Test_gitgutter_parse_diff_additions() abort
    let l:diff = [
        \ 'diff --git a/a.go b/a.go',
        \ 'index 0000000..1111111',
        \ '--- a/a.go',
        \ '+++ b/a.go',
        \ '@@ -1,0 +1,3 @@',
        \ '+line1',
        \ '+line2',
        \ '+line3',
        \ ]
    let l:result = wplus#gitgutter#_test_parse_diff(l:diff)
    call assert_equal([
        \ {'lnum': 1, 'type': 'WplusGGAdd'},
        \ {'lnum': 2, 'type': 'WplusGGAdd'},
        \ {'lnum': 3, 'type': 'WplusGGAdd'},
        \ ], l:result, 'Three added lines should yield three Add signs')
endfunction

function! Test_gitgutter_parse_diff_change() abort
    let l:diff = [
        \ 'diff --git a/a.go b/a.go',
        \ '--- a/a.go',
        \ '+++ b/a.go',
        \ '@@ -1,3 +1,3 @@',
        \ '-old',
        \ '+new',
        \ ]
    let l:result = wplus#gitgutter#_test_parse_diff(l:diff)
    call assert_equal([{'lnum': 1, 'type': 'WplusGGChange'}], l:result, 'Delete+Add at the same line should merge into a Change')
endfunction

function! Test_gitgutter_parse_diff_deletion() abort
    let l:diff = [
        \ 'diff --git a/a.go b/a.go',
        \ '--- a/a.go',
        \ '+++ b/a.go',
        \ '@@ -1,3 +1,2 @@',
        \ '-gone',
        \ ' keep',
        \ ]
    let l:result = wplus#gitgutter#_test_parse_diff(l:diff)
    call assert_equal([{'lnum': 1, 'type': 'WplusGGDelete'}], l:result, 'A deleted line should yield a Delete sign')
endfunction

function! Test_gitgutter_parse_hunks() abort
    let l:diff = [
        \ 'diff --git a/a.go b/a.go',
        \ '--- a/a.go',
        \ '+++ b/a.go',
        \ '@@ -1,3 +1,3 @@',
        \ '-old',
        \ '+new',
        \ '@@ -10,2 +11,2 @@',
        \ ' context',
        \ ]
    let l:hunks = wplus#gitgutter#_test_parse_hunks(l:diff)
    call assert_equal(2, len(l:hunks), 'Two hunks expected')
    call assert_equal(1, l:hunks[0].new_start, 'First hunk new_start should be 1')
    call assert_equal(3, l:hunks[0].new_count, 'First hunk new_count should be 3')
    call assert_equal(11, l:hunks[1].new_start, 'Second hunk new_start should be 11')
    call assert_equal(2, l:hunks[1].new_count, 'Second hunk new_count should be 2')
endfunction

function! s:git(dir, args) abort
    let l:output = tempname()
    try
        let l:job = job_start(['git', '-C', a:dir] + a:args,
            \ {'out_io': 'file', 'out_name': l:output, 'err_io': 'null', 'in_io': 'null'})
        let l:start = reltime()
        while job_status(l:job) ==# 'run' && reltimefloat(reltime(l:start)) < 2.0
            sleep 10m
        endwhile
        call assert_equal('dead', job_status(l:job), string(a:args))
        call assert_equal(0, job_info(l:job).exitval, string(a:args))
        return readfile(l:output)
    finally
        call delete(l:output)
    endtry
endfunction

function! s:refresh(bufnr) abort
    call wplus#gitgutter#refresh(a:bufnr)
    call wplus#gitgutter#refresh(a:bufnr)
    let l:start = reltime()
    while empty(getbufvar(a:bufnr, 'wplus_gitgutter_hunks', [])) && reltimefloat(reltime(l:start)) < 2.0
        sleep 10m
    endwhile
endfunction

function! Test_gitgutter_refresh_publishes_hunks_for_changed_file() abort
    if !executable('git') || !has('job') | return | endif
    let l:dir = tempname()
    let l:file = l:dir . '/fixture.txt'
    call mkdir(l:dir)
    try
        call writefile(['before'], l:file)
        call s:git(l:dir, ['init', '-q'])
        call s:git(l:dir, ['add', '--', 'fixture.txt'])
        call s:git(l:dir, ['-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test',
            \ '-c', 'commit.gpgsign=false', 'commit', '-qm', 'Fixture'])
        call writefile(['after'], l:file)
        execute 'noautocmd edit' fnameescape(l:file)
        let l:buf = bufnr('%')
        call s:refresh(l:buf)
        let l:hunks = get(b:, 'wplus_gitgutter_hunks', [])
        call assert_equal(1, len(l:hunks))
        call assert_equal(1, get(get(l:hunks, 0, {}), 'new_start', 0))

        call wplus#gitgutter#refresh(l:buf)
        execute 'file' fnameescape(l:dir . '/renamed.txt')
        call assert_equal([], b:wplus_gitgutter_hunks, 'Changing the buffer name clears the old file diff')
        call assert_equal([], sign_getplaced(l:buf, {'group': 'wplus_gitgutter'})[0].signs)
    finally
        if exists('l:buf') | execute 'bwipeout!' l:buf | endif
        call delete(l:dir, 'rf')
    endtry
endfunction

function! Test_gitgutter_stages_and_reverts_only_the_fresh_selected_hunk() abort
    if !executable('git') || !has('job') | return | endif
    let l:dir = tempname()
    let l:file = l:dir . '/fixture.txt'
    let l:base = map(range(1, 15), '"line " . v:val')
    call mkdir(l:dir)
    try
        call writefile(l:base, l:file)
        call s:git(l:dir, ['init', '-q'])
        if has('unix')
            call s:git(l:dir, ['config', 'core.filemode', 'true'])
            call setfperm(l:file, 'rw-r--r--')
        endif
        call s:git(l:dir, ['add', '--', 'fixture.txt'])
        call s:git(l:dir, ['-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test',
            \ '-c', 'commit.gpgsign=false', 'commit', '-qm', 'Fixture'])
        let l:working = copy(l:base)
        let l:working[4] = 'stage this'
        let l:working[10] = 'revert this'
        call writefile(l:working, l:file)
        if has('unix') | call setfperm(l:file, 'rwxr-xr-x') | endif
        execute 'noautocmd edit' fnameescape(l:file)
        let l:buf = bufnr('%')
        call s:refresh(l:buf)
        call cursor(5, 1)
        WplusGitStageHunk
        let l:staged = copy(l:base)
        let l:staged[4] = l:working[4]
        call assert_equal(l:staged, s:git(l:dir, ['show', ':fixture.txt']))
        call assert_equal([], s:git(l:dir, ['diff', '--cached', '--summary']), 'Text staging must not stage mode changes')
        call assert_equal(l:working, readfile(l:file))

        let l:working[10] = 'later disk edit'
        call writefile(l:working, l:file)
        call cursor(11, 1)
        WplusGitRevertHunk
        call assert_equal(l:working, readfile(l:file), 'A stale hunk must not overwrite newer disk content')

        noautocmd edit!
        unlet! b:wplus_gitgutter_hunks
        call s:refresh(l:buf)
        call cursor(11, 1)
        WplusGitRevertHunk
        call assert_equal(l:staged, readfile(l:file))
        call assert_equal(l:staged, s:git(l:dir, ['show', ':fixture.txt']))
        if has('unix') | call assert_equal('rwxr-xr-x', getfperm(l:file)) | endif
    finally
        if exists('l:buf') | execute 'bwipeout!' l:buf | endif
        call delete(l:dir, 'rf')
    endtry
endfunction

function! Test_gitgutter_clears_cached_changes_when_refresh_skips_a_large_file() abort
    if !has('job') | return | endif
    let l:file = tempname()
    let l:previous = get(g:, 'wplus_gitgutter_file_size_limit', v:null)
    try
        call writefile(['now over size limit'], l:file)
        execute 'noautocmd edit' fnameescape(l:file)
        let l:buf = bufnr('%')
        let b:wplus_gitgutter_hunks = [{'new_start': 1, 'new_count': 1}]
        let b:wplus_gitgutter_diff_header = ['old header']
        call sign_place(0, 'wplus_gitgutter', 'WplusGGChange', l:buf, {'lnum': 1})
        let g:wplus_gitgutter_file_size_limit = 5

        call wplus#gitgutter#refresh(l:buf)
        call assert_equal([], b:wplus_gitgutter_hunks)
        call assert_equal([], b:wplus_gitgutter_diff_header)
        call assert_equal([], sign_getplaced(l:buf, {'group': 'wplus_gitgutter'})[0].signs)
    finally
        if l:previous is v:null
            unlet! g:wplus_gitgutter_file_size_limit
        else
            let g:wplus_gitgutter_file_size_limit = l:previous
        endif
        if exists('l:buf') | execute 'bwipeout!' l:buf | endif
        call delete(l:file)
    endtry
endfunction

function! Test_gitgutter_top_of_file_deletion_anchored_at_line_1() abort
    let l:diff = [
        \ 'diff --git a/a.go b/a.go',
        \ '--- a/a.go',
        \ '+++ b/a.go',
        \ '@@ -1,2 +0,0 @@',
        \ '-deleted1',
        \ '-deleted2',
        \ ]
    let l:signs = wplus#gitgutter#_test_parse_diff(l:diff)
    call assert_equal([{'lnum': 1, 'type': 'WplusGGDelete'}], l:signs,
        \ 'Deleting from line 1 (new_start=0) must anchor delete sign at line 1')
endfunction
