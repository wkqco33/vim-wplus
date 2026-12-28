" wplus/update.vim — Self-update module for vim-wplus

if exists('g:autoloaded_wplus_update') | finish | endif
let g:autoloaded_wplus_update = 1

let s:plugin_root = fnamemodify(expand('<sfile>:p'), ':h:h:h')
let s:root_override = ''
let s:state_file_override = ''
let s:busy = 0
let s:last_result = {}
let s:active_job = v:null
let s:active_timer = -1
let s:initialized = 0

function! s:root() abort
    return empty(s:root_override) ? s:plugin_root : s:root_override
endfunction

function! s:state_file() abort
    if !empty(s:state_file_override)
        return s:state_file_override
    endif
    return expand('~/.vim/.wplus_update_check')
endfunction

function! s:is_git_repo(dir) abort
    let l:marker = a:dir . '/.git'
    return isdirectory(l:marker) || (filereadable(l:marker)
        \ && get(readfile(l:marker, '', 1), 0, '') =~# '\m^gitdir: .')
endfunction

function! wplus#update#action_unavailable() abort
    if !executable('git')
        return 'Git required'
    endif
    if !s:is_git_repo(s:root())
        return 'Git install required'
    endif
    return ''
endfunction

function! s:stop_active_timer() abort
    if s:active_timer > 0 && !empty(timer_info(s:active_timer))
        call timer_stop(s:active_timer)
    endif
    let s:active_timer = -1
endfunction

function! s:finish(result, silent) abort
    call s:stop_active_timer()
    let s:busy = 0
    let s:active_job = v:null
    let s:last_result = a:result
    if a:silent && index(['update_available', 'updated'], get(a:result, 'status', '')) == -1
        return
    endif
    let l:msg = get(a:result, 'message', '')
    if empty(l:msg)
        return
    endif
    let l:status = get(a:result, 'status', '')
    if index(['error', 'dirty', 'diverged', 'busy'], l:status) >= 0
        call wplus#util#warn_msg('update', l:msg)
    else
        call wplus#util#info_msg('update', l:msg)
    endif
endfunction

function! s:reject_preflight(pre, silent) abort
    if a:pre.status ==# 'busy'
        let s:last_result = {'status': 'busy', 'message': a:pre.message}
        if !a:silent
            call wplus#util#warn_msg('update', a:pre.message)
        endif
        return
    endif
    call s:finish({'status': a:pre.status, 'message': a:pre.message}, a:silent)
endfunction

function! s:touch_check_state() abort
    let l:file = s:state_file()
    let l:dir = fnamemodify(l:file, ':h')
    if !isdirectory(l:dir)
        silent! call mkdir(l:dir, 'p')
    endif
    silent! call writefile([string(localtime())], l:file)
endfunction

function! s:maybe_complete(ctx) abort
    if a:ctx.done || !a:ctx.exited || !a:ctx.closed
        return
    endif
    let a:ctx.done = 1
    call s:stop_active_timer()
    call a:ctx.on_done(a:ctx.status, a:ctx.out, a:ctx.err)
endfunction

function! s:on_git_timeout(ctx, timer) abort
    let s:active_timer = -1
    if a:ctx.done
        return
    endif
    let a:ctx.done = 1
    if type(s:active_job) == v:t_job && job_status(s:active_job) ==# 'run'
        silent! call job_stop(s:active_job, 'kill')
    endif
    call a:ctx.on_done(124, a:ctx.out, ['git command timed out'])
endfunction

function! s:run_git(root, args, on_done) abort
    call s:stop_active_timer()
    let l:cmd = ['git', '-C', a:root] + a:args
    let l:ctx = {
        \ 'out': [],
        \ 'err': [],
        \ 'status': -1,
        \ 'exited': 0,
        \ 'closed': 0,
        \ 'done': 0,
        \ 'on_done': a:on_done,
        \ }

    let l:job = job_start(l:cmd, {
        \ 'in_io': 'null',
        \ 'env': {'GIT_TERMINAL_PROMPT': '0'},
        \ 'out_cb': {ch, msg -> add(l:ctx.out, msg)},
        \ 'err_cb': {ch, msg -> add(l:ctx.err, msg)},
        \ 'exit_cb': {job, status -> [extend(l:ctx, {'status': status, 'exited': 1}), s:maybe_complete(l:ctx)]},
        \ 'close_cb': {ch -> [extend(l:ctx, {'closed': 1}), s:maybe_complete(l:ctx)]},
        \ })
    let s:active_job = l:job
    if job_status(l:job) ==# 'fail'
        let l:ctx.done = 1
        call a:on_done(1, [], ['Failed to start git process'])
        return
    endif
    let s:active_timer = timer_start(30000, function('s:on_git_timeout', [l:ctx]))
endfunction

function! s:preflight(root) abort
    if s:busy
        return {'ok': 0, 'status': 'busy', 'message': 'Update already in progress.'}
    endif
    if !executable('git')
        return {'ok': 0, 'status': 'error', 'message': 'git executable not found.'}
    endif
    if !s:is_git_repo(a:root)
        return {'ok': 0, 'status': 'error', 'message': 'Install directory is not a git repository: ' . a:root}
    endif
    return {'ok': 1}
endfunction

function! s:parse_counts(lines) abort
    let l:raw = trim(join(a:lines, ' '))
    let l:parts = split(l:raw, '\m\s\+')
    if len(l:parts) < 2
        return [0, 0]
    endif
    return [str2nr(l:parts[0]), str2nr(l:parts[1])]
endfunction

function! s:err_summary(err_lines, fallback) abort
    let l:filtered = filter(copy(a:err_lines), '!empty(trim(v:val))')
    return empty(l:filtered) ? a:fallback : trim(l:filtered[0])
endfunction

" ── Check flow (:WplusUpdateCheck) ─────────────────────────────────────────

function! wplus#update#check(...) abort
    let l:silent = a:0 > 0 && a:1
    let l:root = s:root()
    let l:pre = s:preflight(l:root)
    if !l:pre.ok
        call s:reject_preflight(l:pre, l:silent)
        return
    endif

    let s:busy = 1
    call s:run_git(l:root, ['rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}'],
        \ {st, out, err -> s:check_on_upstream(l:root, l:silent, st, out, err)})
endfunction

function! s:check_on_upstream(root, silent, status, out, err) abort
    if a:status != 0 || empty(a:out)
        call s:finish({
            \ 'status': 'error',
            \ 'message': 'No upstream tracking branch configured (detached HEAD or no remote).',
            \ }, a:silent)
        return
    endif
    let l:upstream = trim(a:out[0])
    call s:run_git(a:root, ['fetch', '--quiet'],
        \ {st, out, err -> s:check_on_fetch(a:root, a:silent, l:upstream, st, out, err)})
endfunction

function! s:check_on_fetch(root, silent, upstream, status, out, err) abort
    if a:status != 0
        call s:finish({
            \ 'status': 'error',
            \ 'message': 'git fetch failed: ' . s:err_summary(a:err, 'network or remote error'),
            \ }, a:silent)
        return
    endif
    call s:touch_check_state()
    call s:run_git(a:root, ['rev-list', '--left-right', '--count', 'HEAD...@{u}'],
        \ {st, out, err -> s:check_on_count(a:root, a:silent, a:upstream, st, out, err)})
endfunction

function! s:check_on_count(root, silent, upstream, status, out, err) abort
    if a:status != 0
        call s:finish({
            \ 'status': 'error',
            \ 'message': 'Failed to compare with upstream: ' . s:err_summary(a:err, 'git rev-list error'),
            \ }, a:silent)
        return
    endif
    let [l:ahead, l:behind] = s:parse_counts(a:out)
    call s:run_git(a:root, ['rev-parse', '--short', 'HEAD'],
        \ {st, out, err -> s:check_done(a:silent, a:upstream, l:ahead, l:behind, st, out)})
endfunction

function! s:check_done(silent, upstream, ahead, behind, status, out) abort
    let l:hash = a:status == 0 && !empty(a:out) ? trim(a:out[0]) : ''
    if a:behind > 0
        call s:finish({
            \ 'status': 'update_available',
            \ 'ahead': a:ahead,
            \ 'behind': a:behind,
            \ 'hash': l:hash,
            \ 'upstream': a:upstream,
            \ 'message': printf('Update available: %d commit(s) behind %s. Run :WplusUpdate', a:behind, a:upstream),
            \ }, a:silent)
    else
        call s:finish({
            \ 'status': 'up_to_date',
            \ 'ahead': a:ahead,
            \ 'behind': 0,
            \ 'hash': l:hash,
            \ 'upstream': a:upstream,
            \ 'message': printf('Already up to date (%s).', l:hash),
            \ }, a:silent)
    endif
endfunction

" ── Update flow (:WplusUpdate) ─────────────────────────────────────────────

function! wplus#update#run() abort
    let l:root = s:root()
    let l:pre = s:preflight(l:root)
    if !l:pre.ok
        call s:reject_preflight(l:pre, 0)
        return
    endif

    let s:busy = 1
    call s:run_git(l:root, ['status', '--porcelain'],
        \ {st, out, err -> s:update_on_status(l:root, st, out, err)})
endfunction

function! s:update_on_status(root, status, out, err) abort
    if a:status != 0
        call s:finish({
            \ 'status': 'error',
            \ 'message': 'git status failed: ' . s:err_summary(a:err, 'unknown error'),
            \ }, 0)
        return
    endif
    let l:dirty = filter(copy(a:out), '!empty(trim(v:val))')
    if !empty(l:dirty)
        call s:finish({
            \ 'status': 'dirty',
            \ 'message': 'Working tree has uncommitted changes. Commit or stash before updating.',
            \ }, 0)
        return
    endif
    call s:run_git(a:root, ['rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}'],
        \ {st, out, err -> s:update_on_upstream(a:root, st, out, err)})
endfunction

function! s:update_on_upstream(root, status, out, err) abort
    if a:status != 0 || empty(a:out)
        call s:finish({
            \ 'status': 'error',
            \ 'message': 'No upstream tracking branch configured (detached HEAD or no remote).',
            \ }, 0)
        return
    endif
    let l:upstream = trim(a:out[0])
    call s:run_git(a:root, ['rev-parse', '--short', 'HEAD'],
        \ {st, out, err -> s:update_on_head(a:root, l:upstream, st, out, err)})
endfunction

function! s:update_on_head(root, upstream, status, out, err) abort
    if a:status != 0 || empty(a:out)
        call s:finish({
            \ 'status': 'error',
            \ 'message': 'Failed to read current HEAD: ' . s:err_summary(a:err, 'unknown error'),
            \ }, 0)
        return
    endif
    let l:old_hash = trim(a:out[0])
    call s:run_git(a:root, ['fetch', '--quiet'],
        \ {st, out, err -> s:update_on_fetch(a:root, a:upstream, l:old_hash, st, out, err)})
endfunction

function! s:update_on_fetch(root, upstream, old_hash, status, out, err) abort
    if a:status != 0
        call s:finish({
            \ 'status': 'error',
            \ 'message': 'git fetch failed: ' . s:err_summary(a:err, 'network or remote error'),
            \ }, 0)
        return
    endif
    call s:touch_check_state()
    call s:run_git(a:root, ['rev-list', '--left-right', '--count', 'HEAD...@{u}'],
        \ {st, out, err -> s:update_on_count(a:root, a:upstream, a:old_hash, st, out, err)})
endfunction

function! s:update_on_count(root, upstream, old_hash, status, out, err) abort
    if a:status != 0
        call s:finish({
            \ 'status': 'error',
            \ 'message': 'Failed to compare with upstream: ' . s:err_summary(a:err, 'git rev-list error'),
            \ }, 0)
        return
    endif
    let [l:ahead, l:behind] = s:parse_counts(a:out)
    if l:behind == 0
        call s:finish({
            \ 'status': 'up_to_date',
            \ 'old_hash': a:old_hash,
            \ 'new_hash': a:old_hash,
            \ 'behind': 0,
            \ 'ahead': l:ahead,
            \ 'message': printf('Already up to date (%s).', a:old_hash),
            \ }, 0)
        return
    endif
    if l:ahead > 0
        call s:finish({
            \ 'status': 'diverged',
            \ 'ahead': l:ahead,
            \ 'behind': l:behind,
            \ 'message': printf('Local branch has %d unpushed commit(s); fast-forward update aborted.', l:ahead),
            \ }, 0)
        return
    endif
    call s:run_git(a:root, ['pull', '--ff-only', '--quiet'],
        \ {st, out, err -> s:update_on_pull(a:root, a:old_hash, st, out, err)})
endfunction

function! s:update_on_pull(root, old_hash, status, out, err) abort
    if a:status != 0
        call s:finish({
            \ 'status': 'error',
            \ 'message': 'git pull --ff-only failed: ' . s:err_summary(a:err, 'unknown error'),
            \ }, 0)
        return
    endif
    call s:run_git(a:root, ['rev-parse', '--short', 'HEAD'],
        \ {st, out, err -> s:update_on_new_head(a:root, a:old_hash, st, out)})
endfunction

function! s:update_on_new_head(root, old_hash, status, out) abort
    let l:new_hash = a:status == 0 && !empty(a:out) ? trim(a:out[0]) : ''
    call s:run_git(a:root, ['log', '--oneline', a:old_hash . '..' . l:new_hash],
        \ {st, out, err -> s:update_done(a:root, a:old_hash, l:new_hash, st, out)})
endfunction

function! s:update_done(root, old_hash, new_hash, status, out) abort
    let l:commits = a:status == 0 ? filter(copy(a:out), '!empty(trim(v:val))') : []
    if isdirectory(a:root . '/doc')
        try
            execute 'helptags ' . fnameescape(a:root . '/doc')
        catch
            call wplus#log#log('debug', 'update', 'helptags failed: ' . v:exception)
        endtry
    endif
    let l:rollback = 'git -C ' . shellescape(a:root) . ' checkout ' . a:old_hash
    let l:msg = printf('Updated %s -> %s (%d commit(s)). Restart Vim to apply. Rollback: %s',
        \ a:old_hash, a:new_hash, len(l:commits), l:rollback)
    call s:finish({
        \ 'status': 'updated',
        \ 'old_hash': a:old_hash,
        \ 'new_hash': a:new_hash,
        \ 'commits': l:commits,
        \ 'rollback_cmd': l:rollback,
        \ 'message': l:msg,
        \ }, 0)
    for l:line in l:commits[0:4]
        call wplus#util#info_msg('update', '  ' . l:line)
    endfor
    if len(l:commits) > 5
        call wplus#util#info_msg('update', printf('  ... and %d more commit(s)', len(l:commits) - 5))
    endif
endfunction

" ── Auto-check on startup (opt-in) ─────────────────────────────────────────

function! s:maybe_auto_check() abort
    if !get(g:, 'wplus_update_auto_check', 0)
        return 0
    endif
    let l:interval = get(g:, 'wplus_update_check_interval', 86400)
    let l:file = s:state_file()
    if filereadable(l:file)
        let l:last = str2nr(get(readfile(l:file, '', 1), 0, '0'))
        if l:last > 0 && (localtime() - l:last) < l:interval
            return 0
        endif
    endif
    call wplus#update#check(1)
    return 1
endfunction

function! wplus#update#setup() abort
    let g:wplus_update_auto_check = get(g:, 'wplus_update_auto_check', 0)
    let g:wplus_update_check_interval = get(g:, 'wplus_update_check_interval', 86400)

    command! WplusUpdate call wplus#update#run()
    command! WplusUpdateCheck call wplus#update#check(0)

    if !s:initialized
        let s:initialized = 1
        augroup wplus_update
            autocmd!
            autocmd VimEnter * if get(g:, 'wplus_update_auto_check', 0)
                \ | call timer_start(1000, {-> s:maybe_auto_check()}) | endif
        augroup END
    endif
endfunction

" ── Test bridges ───────────────────────────────────────────────────────────

function! wplus#update#_test_set_root(dir) abort
    let s:root_override = a:dir
endfunction

function! wplus#update#_test_set_state_file(path) abort
    let s:state_file_override = a:path
endfunction

function! wplus#update#_test_set_busy(flag) abort
    let s:busy = a:flag ? 1 : 0
endfunction

function! wplus#update#_test_is_busy() abort
    return s:busy
endfunction

function! wplus#update#_test_last_result() abort
    return deepcopy(s:last_result)
endfunction

function! wplus#update#_test_maybe_auto_check() abort
    return s:maybe_auto_check()
endfunction

function! wplus#update#_test_wait(timeout_ms) abort
    let l:elapsed = 0
    while s:busy && l:elapsed < a:timeout_ms
        sleep 20m
        let l:elapsed += 20
    endwhile
    return !s:busy
endfunction

function! wplus#update#_test_reset() abort
    call s:stop_active_timer()
    if type(s:active_job) == v:t_job && job_status(s:active_job) ==# 'run'
        call job_stop(s:active_job, 'kill')
    endif
    let s:active_job = v:null
    let s:busy = 0
    let s:last_result = {}
    let s:root_override = ''
    let s:state_file_override = ''
endfunction
