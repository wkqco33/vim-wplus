" test/test_diffview.vim — Unit tests for diffview module

function! Test_diffview_setup_and_empty_guard() abort
    call wplus#diffview#setup()
    enew!
    setlocal buftype=nofile noswapfile
    
    " Opening diff without valid file should warn and not crash
    call wplus#diffview#open()
    
    let l:diffbuf = bufnr('__WplusDiff__')
    call assert_equal(-1, l:diffbuf, 'Diff buffer should not open for empty unnamed file')
    
    bwipeout!
endfunction

function! Test_diffview_find_target() abort
    let l:diff_lines = [
        \ 'diff --git a/foo.txt b/foo.txt',
        \ '--- a/foo.txt',
        \ '+++ b/foo.txt',
        \ '@@ -10,5 +20,6 @@',
        \ ' unchanged line 20',
        \ '+added line 21',
        \ '+second added 22',
        \ ' unchanged line 23',
        \ ]

    " Line index 6 in buffer (1-based: '+++ b/foo.txt' is line 3, '@@' is line 4, line 7 is '+second added 22')
    let l:target = wplus#diffview#_test_parse_diff_location(l:diff_lines, 7)
    call assert_equal('foo.txt', l:target.file)
    call assert_equal(22, l:target.lnum)
endfunction

function! s:git(dir, args) abort
    let l:job = job_start(['git', '-C', a:dir] + a:args,
        \ {'out_io': 'null', 'err_io': 'null', 'in_io': 'null'})
    let l:start = reltime()
    while job_status(l:job) ==# 'run' && reltimefloat(reltime(l:start)) < 2.0
        sleep 10m
    endwhile
    call assert_equal('dead', job_status(l:job), string(a:args))
    call assert_equal(0, job_info(l:job).exitval, string(a:args))
endfunction

function! s:display_diff(command) abort
    execute a:command
    let l:buf = bufnr('%')
    call assert_equal('__WplusDiff__', bufname(l:buf), a:command)
    if bufname(l:buf) !=# '__WplusDiff__' | return [] | endif
    try
        let l:start = reltime()
        while index(['', '(loading diff...)'], get(getbufline(l:buf, 1), 0, '')) >= 0
            \ && reltimefloat(reltime(l:start)) < 2.0
            sleep 10m
        endwhile
        return getbufline(l:buf, 1, '$')
    finally
        close
    endtry
endfunction

function! Test_diffview_shows_staged_and_working_content_before_the_first_commit() abort
    if !executable('git') || !has('job') | return | endif
    let l:repo = tempname()
    let l:file = l:repo . '/first file.txt'
    call mkdir(l:repo)
    try
        call s:git(l:repo, ['init', '-q'])
        call writefile(['staged content'], l:file)
        call s:git(l:repo, ['add', '--', 'first file.txt'])
        call writefile(['working content'], l:file)
        execute 'noautocmd edit' fnameescape(l:file)
        let l:source = bufnr('%')
        let l:staged = s:display_diff('WdiffviewStaged')
        call assert_true(index(l:staged, '+staged content') >= 0, string(l:staged))
        call assert_equal(-1, index(l:staged, '+working content'))
        for l:command in ['WdiffviewFile', 'WdiffviewRepo']
            let l:working = s:display_diff(l:command)
            call assert_true(index(l:working, '+working content') >= 0, string(l:working))
            call assert_equal(-1, index(l:working, '+staged content'))
        endfor
    finally
        if exists('l:source') | execute 'bwipeout!' l:source | endif
        call delete(l:repo, 'rf')
    endtry
endfunction

function! Test_diffview_displays_git_failures_separately_from_a_clean_diff() abort
    if !executable('git') || !has('job') | return | endif
    let l:repo = tempname()
    let l:file = l:repo . '/fixture.txt'
    call mkdir(l:repo)
    try
        call s:git(l:repo, ['init', '-q'])
        call writefile(['content'], l:file)
        execute 'noautocmd edit' fnameescape(l:file)
        let l:source = bufnr('%')
        call assert_equal(['(no changes)'], s:display_diff('WdiffviewRepo'))
        " A corrupt detached HEAD is not an unborn branch.
        call writefile([repeat('1', 40)], l:repo . '/.git/HEAD')
        let l:failure = s:display_diff('WdiffviewRepo')
        call assert_match('\m^Git diff failed (exit \d\+)$', get(l:failure, 0, ''))
        call assert_true(len(l:failure) > 1, string(l:failure))
    finally
        if exists('l:source') | execute 'bwipeout!' l:source | endif
        call delete(l:repo, 'rf')
    endtry
endfunction

function! Test_diffview_recognizes_gitfiles_in_linked_worktrees() abort
    if !executable('git') || !has('job') | return | endif
    let l:repo = tempname()
    let l:worktree = l:repo . '/linked worktree'
    call mkdir(l:repo)
    try
        call s:git(l:repo, ['init', '-q'])
        call mkdir(l:repo . '/nested')
        call writefile(['before'], l:repo . '/nested/fixture.txt')
        call s:git(l:repo, ['add', '--', 'nested/fixture.txt'])
        call s:git(l:repo, ['-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test',
            \ '-c', 'commit.gpgsign=false', 'commit', '-qm', 'Fixture'])
        call s:git(l:repo, ['worktree', 'add', '-q', '--detach', l:worktree])
        call assert_true(filereadable(l:worktree . '/.git'))
        call assert_equal(l:worktree, wplus#util#find_git_root(l:worktree . '/nested'))
        call writefile(['after'], l:worktree . '/nested/fixture.txt')
        execute 'noautocmd edit' fnameescape(l:worktree . '/nested/fixture.txt')
        let l:source = bufnr('%')
        let l:diff = s:display_diff('WdiffviewFile')
        call assert_true(index(l:diff, '+after') >= 0, string(l:diff))
    finally
        if exists('l:source') | execute 'bwipeout!' l:source | endif
        call delete(l:repo, 'rf')
    endtry
endfunction

function! Test_diffview_parse_ignores_no_newline_marker_and_dev_null() abort
    let l:diff_lines = [
        \ 'diff --git a/foo.txt b/foo.txt',
        \ '--- a/foo.txt',
        \ '+++ b/foo.txt',
        \ '@@ -1,2 +1,2 @@',
        \ '-old',
        \ '\ No newline at end of file',
        \ '+new',
        \ ' after',
        \ ]
    let l:target = wplus#diffview#_test_parse_diff_location(l:diff_lines, 8)
    call assert_equal('foo.txt', l:target.file)
    call assert_equal(2, l:target.lnum, '\ No newline marker must not shift jump line number by +1')

    let l:deleted = [
        \ 'diff --git a/gone.txt b/gone.txt',
        \ 'deleted file mode 100644',
        \ '--- a/gone.txt',
        \ '+++ /dev/null',
        \ '@@ -1,1 +0,0 @@',
        \ '-bye',
        \ ]
    call assert_equal({}, wplus#diffview#_test_parse_diff_location(l:deleted, 6),
        \ 'Deleted file (+++ /dev/null) must not return /dev/null as jump target')
endfunction
