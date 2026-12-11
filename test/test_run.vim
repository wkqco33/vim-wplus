" test/test_run.vim — Test run module (errorformat parsing, test command overrides)

function! Test_run_qf_add_parses_errorformat() abort
    call setqflist([], 'r')
    let l:orig_efm = &errorformat
    let &errorformat = '%f:%l:%m'

    " Call the qf_add helper
    call wplus#run#_test_qf_add('autoload/wplus/run.vim:42: syntax error')

    let l:qf = getqflist()
    call assert_equal(1, len(l:qf), 'One entry should be added')
    call assert_equal(1, l:qf[0].valid, 'Entry matching errorformat must have valid=1 for jump navigation')
    call assert_equal(42, l:qf[0].lnum, 'Line number should be parsed')

    let &errorformat = l:orig_efm
    call setqflist([], 'r')
endfunction

function! Test_run_test_command_resolution() abort
    let g:wplus_test_commands = {'test_marker.txt': 'my_custom_test_runner'}
    let l:cmd = wplus#run#_test_resolve_test_cmd('/some/path', ['test_marker.txt'])
    call assert_equal('my_custom_test_runner', l:cmd, 'Custom test command should override or resolve')
    let g:wplus_test_commands = {}
endfunction

function! Test_run_expand_cmd_uses_posix_subshell_and_escapes_ampersand() abort
    let l:c_cmd = wplus#run#_test_expand_cmd('cc %s -o %o && %o', '/tmp/hello.c')
    call assert_notmatch('l:status', l:c_cmd, 'Expanded shell command must not contain Vimscript l:status variable')
    call assert_match('^( .*; rc=\$?; rm -f .*; exit \$rc )$', l:c_cmd,
        \ 'Temp binary command should run inside POSIX subshell with rc cleanup')

    let l:py_cmd = wplus#run#_test_expand_cmd('python3 %s', '/tmp/a&b.py')
    call assert_match("a&b\\.py", l:py_cmd, 'Ampersand in filename must not expand %s in replacement')
    call assert_notmatch('%s', l:py_cmd, 'No literal %s placeholder may remain')
endfunction

function! Test_run_skips_write_on_nofile_and_readonly_buffers() abort
    call wplus#run#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=unknown_test_ft
    silent file /tmp/wplus_run_nofile_test
    call setline(1, ['print(1)'])
    " Modified named nofile buffer must not throw E382 when :Wrun runs
    call wplus#run#run()

    setlocal buftype= readonly
    " Modified readonly buffer must not throw E45 when :Wrun runs
    call wplus#run#run()
    call assert_true(1, 'Wrun on nofile/readonly buffer should not throw write errors')
    bwipeout!
endfunction
