" test/test_ai_commit.vim — Async commit-message pipeline regressions

let s:captured = []

function! s:capture_request(prompt, ...) abort
    let s:captured = [a:prompt]
endfunction

function! s:git(dir, args) abort
    let l:cmd = ['git', '-C', a:dir] + a:args
    let l:out = system(join(map(copy(l:cmd), 'shellescape(v:val)'), ' '))
    if v:shell_error != 0
        throw 'git failed: ' . l:out
    endif
    return l:out
endfunction

function! Test_ai_commit_pipeline_invokes_send_callback() abort
    if !has('job') || !executable('git')
        return
    endif
    call wplus#ai#setup()
    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    let l:saved_cwd = getcwd()
    let l:saved_provider = g:wplus_ai_provider
    let l:saved_model = g:wplus_ai_model
    let l:saved_key = g:wplus_ai_api_key
    let s:captured = []
    try
        call s:git(l:tmp, ['init', '-q'])
        call writefile(['hello'], l:tmp . '/a.txt')
        call s:git(l:tmp, ['add', 'a.txt'])
        execute 'cd ' . fnameescape(l:tmp)
        let g:wplus_ai_provider = 'ollama'
        let g:wplus_ai_model = 'test-model'
        let v:errmsg = ''
        call wplus#ai#commit#start(function('s:capture_request'))
        call WaitUntil({-> !empty(s:captured)}, 3000)
        call assert_equal(1, len(s:captured),
            \ 'Commit pipeline must reach SendFn without callback errors (v:errmsg=' . v:errmsg . ')')
        if !empty(s:captured)
            call assert_match('\mdiff --git a/a\.txt', s:captured[0],
                \ 'Commit prompt should include the staged diff')
            call assert_match('\ma\.txt', s:captured[0],
                \ 'Commit prompt should include the staged stat')
        endif
    finally
        call wplus#ai#commit#cancel()
        execute 'cd ' . fnameescape(l:saved_cwd)
        let g:wplus_ai_provider = l:saved_provider
        let g:wplus_ai_model = l:saved_model
        let g:wplus_ai_api_key = l:saved_key
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_ai_commit_cancel_drops_in_flight_pipeline() abort
    if !has('job') || !executable('git')
        return
    endif
    call wplus#ai#setup()
    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    let l:saved_cwd = getcwd()
    let l:saved_provider = g:wplus_ai_provider
    let l:saved_model = g:wplus_ai_model
    let s:captured = []
    try
        call s:git(l:tmp, ['init', '-q'])
        call writefile(['hello'], l:tmp . '/a.txt')
        call s:git(l:tmp, ['add', 'a.txt'])
        execute 'cd ' . fnameescape(l:tmp)
        let g:wplus_ai_provider = 'ollama'
        let g:wplus_ai_model = 'test-model'
        call wplus#ai#commit#start(function('s:capture_request'))
        call wplus#ai#commit#cancel()
        call WaitUntil({-> 0}, 400)
        call assert_equal([], s:captured, 'Cancelled commit pipeline must not send a request')
    finally
        call wplus#ai#commit#cancel()
        execute 'cd ' . fnameescape(l:saved_cwd)
        let g:wplus_ai_provider = l:saved_provider
        let g:wplus_ai_model = l:saved_model
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_ai_commit_truncate_diff_zero_budget() abort
    let l:diff = "diff --git a/a.rs b/a.rs\n+line\n"
    call assert_equal('', wplus#ai#_test_truncate_diff(l:diff, 0),
        \ 'A zero byte budget must not return part of the diff')
endfunction
