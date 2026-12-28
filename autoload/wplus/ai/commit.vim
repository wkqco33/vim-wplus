" wplus/ai/commit.vim — Git staged diff collection and commit-message request pipeline

if exists('g:autoloaded_wplus_ai_commit') | finish | endif
let g:autoloaded_wplus_ai_commit = 1

let s:active_git_jobs = []
let s:commit_generation = 0

function! s:call_paths_done(generation, root, lines, SendFn) abort
    if a:generation !=# s:commit_generation | return | endif
    try
        call wplus#ai#commit#on_commit_paths_done(a:root, a:lines, a:SendFn)
    catch
        call wplus#util#log_exception('ai', 'commit path callback failed', v:exception)
        call wplus#util#warn_msg('ai', 'commit path callback failed: ' . v:exception)
    endtry
endfunction

function! s:call_stat_done(generation, root, lines, SendFn) abort
    if a:generation !=# s:commit_generation | return | endif
    try
        call wplus#ai#commit#on_commit_stat_done(a:root, a:lines, a:SendFn)
    catch
        call wplus#util#log_exception('ai', 'commit stat callback failed', v:exception)
        call wplus#util#warn_msg('ai', 'commit stat callback failed: ' . v:exception)
    endtry
endfunction

function! s:call_diff_collected(generation, stat, lines, SendFn) abort
    if a:generation !=# s:commit_generation | return | endif
    try
        call wplus#ai#commit#on_commit_diff_collected(a:stat, a:lines, a:SendFn)
    catch
        call wplus#util#log_exception('ai', 'commit diff callback failed', v:exception)
        call wplus#util#warn_msg('ai', 'commit diff callback failed: ' . v:exception)
    endtry
endfunction

function! wplus#ai#commit#start(SendFn) abort
    let l:file = expand('%:p')
    let l:root = !empty(l:file) ? wplus#util#find_git_root(fnamemodify(l:file, ':h')) : ''
    if empty(l:root)
        let l:root = wplus#util#find_git_root(getcwd())
    endif
    if empty(l:root)
        call wplus#util#error_msg('ai', 'not a git repository')
        return
    endif
    if g:wplus_ai_provider !=# 'ollama' && empty(g:wplus_ai_api_key)
        call wplus#util#error_msg('ai', 'API key not configured (g:wplus_ai_api_key)')
        return
    endif
    if empty(g:wplus_ai_model)
        call wplus#util#error_msg('ai', 'model not configured (g:wplus_ai_model)')
        return
    endif

    call wplus#ai#commit#cancel()
    let l:generation = s:commit_generation
    let l:path_lines = []
    let l:job = job_start(['git', '-C', l:root, 'diff', '--cached', '--name-only'], {
        \ 'out_cb':   {_, l -> add(l:path_lines, l)},
        \ 'close_cb': {_ -> s:call_paths_done(l:generation, l:root, l:path_lines, a:SendFn)},
        \ 'err_cb':   {_ch, _msg -> 0},
        \ })
    call add(s:active_git_jobs, l:job)
    call wplus#util#info_msg('ai', 'checking staged file paths...')
endfunction

function! wplus#ai#commit#on_commit_paths_done(root, path_lines, SendFn) abort
    let l:paths = filter(copy(a:path_lines), '!empty(v:val)')
    if empty(l:paths)
        call wplus#util#warn_msg('ai', 'no staged changes (git add first)')
        return
    endif
    for l:path in l:paths
        if wplus#ai#security#is_sensitive_file(l:path)
            call wplus#util#warn_msg('ai', 'commit message blocked: staged sensitive file (' . l:path . ')')
            return
        endif
    endfor

    let l:generation = s:commit_generation
    let l:stat_lines = []
    let l:job = job_start(['git', '-C', a:root, 'diff', '--cached', '--stat'], {
        \ 'out_cb':   {_, l -> add(l:stat_lines, l)},
        \ 'close_cb': {_ -> s:call_stat_done(l:generation, a:root, l:stat_lines, a:SendFn)},
        \ 'err_cb':   {_ch, _msg -> 0},
        \ })
    call add(s:active_git_jobs, l:job)
endfunction

function! wplus#ai#commit#on_commit_stat_done(root, stat_lines, SendFn) abort
    let l:stat = trim(join(a:stat_lines, "\n"))
    if empty(l:stat)
        call wplus#util#warn_msg('ai', 'no staged changes (git add first)')
        return
    endif
    let l:generation = s:commit_generation
    let l:diff_lines = []
    let l:job = job_start(['git', '-C', a:root, 'diff', '--cached'], {
        \ 'out_cb':   {_, l -> add(l:diff_lines, l)},
        \ 'close_cb': {_ -> s:call_diff_collected(l:generation, l:stat, l:diff_lines, a:SendFn)},
        \ 'err_cb':   {_ch, _msg -> 0},
        \ })
    call add(s:active_git_jobs, l:job)
endfunction

function! wplus#ai#commit#on_commit_diff_collected(stat, lines, SendFn) abort
    let l:diff = join(a:lines, "\n")
    if empty(trim(l:diff))
        call wplus#util#warn_msg('ai', 'no staged changes (git add first)')
        return
    endif
    let l:max = g:wplus_ai_commit_diff_max_bytes
    if len(l:diff) > l:max
        call wplus#util#warn_msg('ai', 'diff too large (' . (len(l:diff)/1024) . 'KB), truncating to ' . (l:max/1024) . 'KB')
        let l:diff = wplus#ai#commit#truncate_diff(l:diff, l:max)
    endif
    let l:prompt = wplus#ai#provider#build_commit_prompt(a:stat, l:diff)
    call call(a:SendFn, [l:prompt, function('wplus#ai#ui#preview_commit'), g:wplus_ai_commit_max_tokens, 0.3])
endfunction

function! wplus#ai#commit#truncate_diff(diff, max) abort
    if a:max <= 0
        return ''
    endif
    if len(a:diff) <= a:max
        return a:diff
    endif
    let l:cut = a:diff[:a:max - 1]
    let l:idx = strridx(l:cut, "\ndiff --git ")
    if l:idx > 0
        return l:cut[:l:idx]
    endif
    let l:last_nl = strridx(l:cut, "\n")
    if l:last_nl > 0
        return l:cut[:l:last_nl]
    endif
    return l:cut
endfunction

function! wplus#ai#commit#cancel() abort
    let s:commit_generation += 1
    for l:job in s:active_git_jobs
        silent! call job_stop(l:job, 'kill')
    endfor
    let s:active_git_jobs = []
endfunction
