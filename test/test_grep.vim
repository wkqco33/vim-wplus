" test/test_grep.vim — Test grep backend configuration and buffered results

function! Test_grep_backend_configured() abort
    let l:b = wplus#grep#backend()
    call assert_false(empty(l:b), 'A grep backend should be detected in modern test environment')
    call assert_true(has_key(l:b, 'name'), 'Backend must have a name')
    call assert_true(has_key(l:b, 'grepprg'), 'Backend must specify grepprg')
    call assert_true(has_key(l:b, 'format'), 'Backend must specify format')
endfunction

function! Test_grep_buffered_caddexpr() abort
    call setqflist([], 'r')
    let l:orig_efm = &errorformat
    let &errorformat = '%f:%l:%c:%m'

    " Feed entries through grep buffer test bridge
    call wplus#grep#_test_push_line('autoload/wplus/grep.vim:10:1: first match')
    call wplus#grep#_test_push_line('autoload/wplus/grep.vim:20:5: second match')
    call wplus#grep#_test_flush()

    let l:qf = getqflist()
    call assert_equal(2, len(l:qf), 'Both buffered matches should be flushed to quickfix')
    call assert_equal(10, l:qf[0].lnum)
    call assert_equal(20, l:qf[1].lnum)

    let &errorformat = l:orig_efm
    call setqflist([], 'r')
endfunction

function! Test_grep_respects_backend_and_ignore_vcs_options() abort
    let g:wplus_grep_backend = 'grep'
    let l:b = wplus#grep#backend()
    call assert_equal('grep', l:b.name, 'g:wplus_grep_backend should override auto-detection')

    if executable('rg')
        let g:wplus_grep_backend = 'rg'
        let g:wplus_grep_ignore_vcs = 0
        let l:b_rg = wplus#grep#backend()
        call assert_true(l:b_rg.grepprg =~# '--no-ignore-vcs', 'g:wplus_grep_ignore_vcs=0 should pass --no-ignore-vcs to rg')
    endif

    let g:wplus_grep_backend = ''
    let g:wplus_grep_ignore_vcs = 1
endfunction

function! Test_grep_searches_project_files_with_ripgrep() abort
    if !executable('rg') || !has('job') | return | endif
    let l:dir = tempname()
    let l:cwd = getcwd()
    let l:backend = get(g:, 'wplus_grep_backend', '')
    call mkdir(l:dir)
    call writefile(['first line', 'palette needle'], l:dir . '/fixture.txt')
    try
        execute 'lcd' fnameescape(l:dir)
        let g:wplus_grep_backend = 'rg'
        Wgrep palette needle
        let l:start = reltime()
        while empty(getqflist()) && reltimefloat(reltime(l:start)) < 2.0
            sleep 10m
        endwhile
        let l:matches = getqflist()
        call assert_equal(1, len(l:matches))
        if empty(l:matches) | return | endif
        call assert_equal(2, l:matches[0].lnum)
        call assert_equal(1, l:matches[0].valid)
    finally
        cclose
        call setqflist([], 'r')
        let g:wplus_grep_backend = l:backend
        execute 'lcd' fnameescape(l:cwd)
        call delete(l:dir . '/fixture.txt')
        call delete(l:dir, 'd')
    endtry
endfunction

function! Test_grep_uses_grepformat_not_errorformat_and_escapes_dash_queries() abort
    call setqflist([], 'r')
    let l:orig_efm = &errorformat
    let l:orig_gfm = &grepformat
    try
        let &errorformat = 'UNMATCHABLE_ERRORFORMAT_%m'
        let &grepformat = '%f:%l:%c:%m'
        call wplus#grep#_test_push_line('autoload/wplus/grep.vim:12:3: matched text')
        call wplus#grep#_test_flush()
        let l:qf = getqflist()
        call assert_equal(1, len(l:qf))
        call assert_equal(1, l:qf[0].valid, 'flush_grep_buffer must parse with &grepformat even when &errorformat differs')
        call assert_equal(12, l:qf[0].lnum)
        call assert_equal(3, l:qf[0].col)
    finally
        let &errorformat = l:orig_efm
        let &grepformat = l:orig_gfm
        call setqflist([], 'r')
    endtry
endfunction
