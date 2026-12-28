" test/test_run_nearest.vim — Nearest test detection, argv building, and inline markers

function! Test_run_nearest_detects_test_across_languages() abort
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile

    " Go
    setlocal filetype=go
    call setline(1, [
        \ 'package main',
        \ 'func TestParse(t *testing.T) {',
        \ '    x := 1',
        \ '}',
        \ ])
    let l:go = wplus#run#nearest#detect(bufnr('%'), 3)
    call assert_equal({'name': 'TestParse', 'lnum': 2, 'class': ''}, l:go)

    " Python (class + method)
    setlocal filetype=python
    call setline(1, [
        \ 'class TestOrder:',
        \ '    def test_discount(self):',
        \ '        assert 1 == 1',
        \ ])
    let l:py = wplus#run#nearest#detect(bufnr('%'), 3)
    call assert_equal({'name': 'test_discount', 'lnum': 2, 'class': 'TestOrder'}, l:py)

    " Rust (#[test] attribute + fn)
    setlocal filetype=rust
    call setline(1, [
        \ '#[test]',
        \ 'fn test_sum() {',
        \ '    assert_eq!(1, 1);',
        \ '}',
        \ ])
    let l:rs = wplus#run#nearest#detect(bufnr('%'), 3)
    call assert_equal({'name': 'test_sum', 'lnum': 2, 'class': ''}, l:rs)

    " JS/TS (it/test)
    setlocal filetype=javascript
    call setline(1, [
        \ "describe('cart', () => {",
        \ "  it('handles empty', () => {",
        \ '    expect(1).toBe(1);',
        \ '  });',
        \ '});',
        \ ])
    let l:js = wplus#run#nearest#detect(bufnr('%'), 3)
    call assert_equal({'name': 'handles empty', 'lnum': 2, 'class': ''}, l:js)

    " Vimscript
    setlocal filetype=vim
    call setline(1, [
        \ 'function! Test_sample() abort',
        \ '    call assert_true(1)',
        \ 'endfunction',
        \ ])
    let l:vm = wplus#run#nearest#detect(bufnr('%'), 2)
    call assert_equal({'name': 'Test_sample', 'lnum': 1, 'class': ''}, l:vm)

    bwipeout!
endfunction

function! Test_run_nearest_builds_safe_argv_commands() abort
    let l:go_cmd = wplus#run#nearest#build_command('/repo', '/repo/pkg/parser_test.go', 'go',
        \ {'name': 'TestParse', 'lnum': 2, 'class': ''})
    call assert_equal(['go', 'test', '-v', '-run', '^TestParse$', './pkg'], l:go_cmd)

    let l:py_cmd = wplus#run#nearest#build_command('/repo', '/repo/tests/test_order.py', 'python',
        \ {'name': 'test_discount', 'lnum': 2, 'class': 'TestOrder'})
    call assert_equal(['pytest', '-q', 'tests/test_order.py::TestOrder::test_discount'], l:py_cmd)

    let l:rs_cmd = wplus#run#nearest#build_command('/repo', '/repo/src/lib.rs', 'rust',
        \ {'name': 'test_sum', 'lnum': 2, 'class': ''})
    call assert_equal(['cargo', 'test', 'test_sum', '--', '--exact'], l:rs_cmd)

    let l:vim_cmd = wplus#run#nearest#build_command('/repo', '/repo/test/test_foo.vim', 'vim',
        \ {'name': 'Test_sample', 'lnum': 1, 'class': ''})
    call assert_equal(['bash', '/repo/test/run.sh', 'foo'], l:vim_cmd)
endfunction

function! Test_run_nearest_stale_exit_does_not_mark_failure() abort
    call wplus#run#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, ['def test_ok():', '    assert True'])
    let l:buf = bufnr('%')

    let l:old_seq = wplus#run#nearest#_test_bump_job_seq()
    let l:new_seq = wplus#run#nearest#_test_bump_job_seq()
    call wplus#run#nearest#_test_apply_exit(l:old_seq, l:buf, 1, 'test_ok', reltime(), ['killed'], 1)
    let l:signs = sign_getplaced(l:buf, {'group': 'wplus_test_nearest'})[0].signs
    call assert_equal(0, len(l:signs), 'A killed job exit must not mark the test failed')

    call wplus#run#nearest#_test_apply_exit(l:new_seq, l:buf, 1, 'test_ok', reltime(), [], 0)
    let l:signs = sign_getplaced(l:buf, {'group': 'wplus_test_nearest'})[0].signs
    call assert_equal(1, len(l:signs), 'The current job exit must still mark the test')
    call assert_equal('WplusTestPass', l:signs[0].name)
    bwipeout!
endfunction

function! Test_run_nearest_inline_pass_and_fail_markers() abort
    call wplus#run#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, ['def test_ok():', '    assert True', 'def test_bad():', '    assert False'])
    let l:buf = bufnr('%')

    call wplus#run#nearest#_test_apply_result(l:buf, 1, 'pass', '12ms')
    call wplus#run#nearest#_test_apply_result(l:buf, 3, 'fail', '45ms')

    let l:signs = sign_getplaced(l:buf, {'group': 'wplus_test_nearest'})[0].signs
    call assert_equal(2, len(l:signs), 'Both pass and fail signs should be placed')
    call assert_equal('WplusTestPass', l:signs[0].name)
    call assert_equal('WplusTestFail', l:signs[1].name)

    let l:props = prop_list(1, {'bufnr': l:buf})
    call assert_true(!empty(filter(copy(l:props), 'v:val.type ==# "WplusTestPass"')),
        \ 'Pass virtual textprop must be attached to line 1')

    call wplus#run#nearest#clear()
    let l:after_signs = sign_getplaced(l:buf, {'group': 'wplus_test_nearest'})[0].signs
    call assert_equal(0, len(l:after_signs), 'clear() must remove all test signs')
    let l:after_props = prop_list(1, {'bufnr': l:buf})
    call assert_equal(0, len(filter(copy(l:after_props), 'v:val.type =~# "^WplusTest"')),
        \ 'clear() must remove all test textprops')

    bwipeout!
endfunction
