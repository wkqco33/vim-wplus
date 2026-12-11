" Tests for autoload/wplus/update.vim (self-update module)

function! s:git(dir, args) abort
    let l:cmd = ['git', '-C', a:dir] + a:args
    let l:out = system(join(map(copy(l:cmd), 'shellescape(v:val)'), ' '))
    if v:shell_error != 0
        throw 'git failed (' . join(l:cmd, ' ') . '): ' . l:out
    endif
    return trim(l:out)
endfunction

function! s:make_fixture() abort
    let l:base = tempname()
    call mkdir(l:base, 'p')
    let l:remote = l:base . '/remote.git'
    let l:seed = l:base . '/seed'
    let l:client = l:base . '/client'

    call mkdir(l:remote, 'p')
    call s:git(l:remote, ['init', '--bare', '-q'])

    call mkdir(l:seed . '/doc', 'p')
    call s:git(l:seed, ['init', '-q'])
    call s:git(l:seed, ['config', 'user.email', 'test@example.com'])
    call s:git(l:seed, ['config', 'user.name', 'Test'])
    call writefile(['*wplus.txt*  Initial help'], l:seed . '/doc/wplus.txt')
    call writefile(['v1'], l:seed . '/README.md')
    call s:git(l:seed, ['add', '-A'])
    call s:git(l:seed, ['commit', '-q', '-m', 'initial commit'])
    call s:git(l:seed, ['remote', 'add', 'origin', l:remote])
    let l:branch = s:git(l:seed, ['rev-parse', '--abbrev-ref', 'HEAD'])
    call s:git(l:seed, ['push', '-q', '-u', 'origin', l:branch])

    let l:clone_out = system(join(map(['git', 'clone', '-q', l:remote, l:client], 'shellescape(v:val)'), ' '))
    if v:shell_error != 0
        throw 'git clone failed: ' . l:clone_out
    endif
    call s:git(l:client, ['config', 'user.email', 'test@example.com'])
    call s:git(l:client, ['config', 'user.name', 'Test'])

    return {'base': l:base, 'remote': l:remote, 'seed': l:seed, 'client': l:client, 'branch': l:branch}
endfunction

function! s:push_new_commit(fx, msg, content) abort
    call writefile([a:content], a:fx.seed . '/README.md')
    call writefile(['*wplus.txt*  Updated help', '*:WplusUpdate*  Self update'], a:fx.seed . '/doc/wplus.txt')
    call s:git(a:fx.seed, ['add', '-A'])
    call s:git(a:fx.seed, ['commit', '-q', '-m', a:msg])
    call s:git(a:fx.seed, ['push', '-q', 'origin', a:fx.branch])
endfunction

function! s:cleanup_fixture(fx) abort
    call wplus#update#_test_reset()
    call delete(a:fx.base, 'rf')
endfunction

function! Test_update_commands_and_actions_registered() abort
    call wplus#update#setup()
    call assert_equal(2, exists(':WplusUpdate'))
    call assert_equal(2, exists(':WplusUpdateCheck'))

    let l:names = map(wplus#keys#actions#entries(), {_, e -> e.name})
    call assert_true(index(l:names, 'WplusUpdate') >= 0)
    call assert_true(index(l:names, 'WplusUpdateCheck') >= 0)
endfunction

function! Test_update_check_up_to_date() abort
    let l:fx = s:make_fixture()
    try
        call wplus#update#setup()
        call wplus#update#_test_set_root(l:fx.client)
        call wplus#update#_test_set_state_file(l:fx.base . '/state')

        call wplus#update#check(0)
        call assert_true(wplus#update#_test_wait(5000))

        let l:res = wplus#update#_test_last_result()
        call assert_equal('up_to_date', l:res.status)
        call assert_equal(0, l:res.behind)
    finally
        call s:cleanup_fixture(l:fx)
    endtry
endfunction

function! Test_update_check_behind_and_run_ff_only() abort
    let l:fx = s:make_fixture()
    try
        call wplus#update#setup()
        call wplus#update#_test_set_root(l:fx.client)
        call wplus#update#_test_set_state_file(l:fx.base . '/state')

        call s:push_new_commit(l:fx, 'feat: add self update', 'v2')

        call wplus#update#check(0)
        call assert_true(wplus#update#_test_wait(5000))
        let l:chk = wplus#update#_test_last_result()
        call assert_equal('update_available', l:chk.status)
        call assert_equal(1, l:chk.behind)

        call wplus#update#run()
        call assert_true(wplus#update#_test_wait(5000))
        let l:res = wplus#update#_test_last_result()
        call assert_equal('updated', l:res.status)
        call assert_notequal(l:res.old_hash, l:res.new_hash)
        call assert_equal(1, len(l:res.commits))
        call assert_match('feat: add self update', l:res.commits[0])
        call assert_match('git -C .* checkout ' . l:res.old_hash, l:res.rollback_cmd)
        call assert_equal(['v2'], readfile(l:fx.client . '/README.md'))
        call assert_equal(1, filereadable(l:fx.client . '/doc/tags'))
    finally
        call s:cleanup_fixture(l:fx)
    endtry
endfunction

function! Test_update_blocks_dirty_worktree() abort
    let l:fx = s:make_fixture()
    try
        call wplus#update#setup()
        call wplus#update#_test_set_root(l:fx.client)
        call s:push_new_commit(l:fx, 'feat: remote change', 'v2')

        " Make client dirty
        call writefile(['local edit'], l:fx.client . '/README.md')
        let l:before = s:git(l:fx.client, ['rev-parse', '--short', 'HEAD'])

        call wplus#update#run()
        call assert_true(wplus#update#_test_wait(5000))
        let l:res = wplus#update#_test_last_result()
        call assert_equal('dirty', l:res.status)
        call assert_equal(l:before, s:git(l:fx.client, ['rev-parse', '--short', 'HEAD']))
    finally
        call s:cleanup_fixture(l:fx)
    endtry
endfunction

function! Test_update_blocks_non_git_directory() abort
    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    try
        call wplus#update#setup()
        call wplus#update#_test_set_root(l:tmp)

        call assert_notequal('', wplus#update#action_unavailable())

        call wplus#update#run()
        call assert_true(wplus#update#_test_wait(5000))
        let l:res = wplus#update#_test_last_result()
        call assert_equal('error', l:res.status)
        call assert_match('not a git repository', l:res.message)
    finally
        call wplus#update#_test_reset()
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_update_blocks_diverged_branch() abort
    let l:fx = s:make_fixture()
    try
        call wplus#update#setup()
        call wplus#update#_test_set_root(l:fx.client)
        call s:push_new_commit(l:fx, 'remote commit', 'v2')

        " Create an unpushed local commit on client
        call writefile(['local commit'], l:fx.client . '/LOCAL.md')
        call s:git(l:fx.client, ['add', 'LOCAL.md'])
        call s:git(l:fx.client, ['commit', '-q', '-m', 'local work'])
        let l:before = s:git(l:fx.client, ['rev-parse', '--short', 'HEAD'])

        call wplus#update#run()
        call assert_true(wplus#update#_test_wait(5000))
        let l:res = wplus#update#_test_last_result()
        call assert_equal('diverged', l:res.status)
        call assert_equal(l:before, s:git(l:fx.client, ['rev-parse', '--short', 'HEAD']))
    finally
        call s:cleanup_fixture(l:fx)
    endtry
endfunction

function! Test_update_prevents_concurrent_runs() abort
    let l:fx = s:make_fixture()
    try
        call wplus#update#setup()
        call wplus#update#_test_set_root(l:fx.client)
        call wplus#update#_test_set_busy(1)

        call wplus#update#run()
        let l:res = wplus#update#_test_last_result()
        call assert_equal('busy', l:res.status)
        call assert_equal(1, wplus#update#_test_is_busy(),
            \ 'Rejected concurrent run must keep s:busy=1 while active job is running')

        call wplus#update#check(1)
        call assert_equal(1, wplus#update#_test_is_busy(),
            \ 'Silent concurrent check must also preserve s:busy=1')
    finally
        call s:cleanup_fixture(l:fx)
    endtry
endfunction

function! Test_update_auto_check_interval_throttle() abort
    let l:fx = s:make_fixture()
    let l:saved_auto = get(g:, 'wplus_update_auto_check', 0)
    let l:saved_interval = get(g:, 'wplus_update_check_interval', 86400)
    try
        call wplus#update#setup()
        call wplus#update#_test_set_root(l:fx.client)
        let l:state = l:fx.base . '/state'
        call wplus#update#_test_set_state_file(l:state)
        let g:wplus_update_auto_check = 1
        let g:wplus_update_check_interval = 3600

        " Recent timestamp -> should skip
        call writefile([string(localtime())], l:state)
        call assert_equal(0, wplus#update#_test_maybe_auto_check())

        " Stale timestamp -> should trigger check
        call writefile([string(localtime() - 7200)], l:state)
        call assert_equal(1, wplus#update#_test_maybe_auto_check())
        call assert_true(wplus#update#_test_wait(5000))
    finally
        let g:wplus_update_auto_check = l:saved_auto
        let g:wplus_update_check_interval = l:saved_interval
        call s:cleanup_fixture(l:fx)
    endtry
endfunction
