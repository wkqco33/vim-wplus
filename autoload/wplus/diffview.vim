" wplus/diffview.vim — Git diff viewer + hunk navigation
" Mappings:
"   <leader>gd  — open diff for current file (git diff HEAD)
"   <leader>gD  — open full repo diff (git diff HEAD)
"   ]h          — next hunk (uses gitgutter signs)
"   [h          — prev hunk

if exists('g:autoloaded_wplus_diffview') | finish | endif
let g:autoloaded_wplus_diffview = 1

let s:buf_name = '__WplusDiff__'
let s:diff_buf = -1
let s:job      = v:null
let s:request  = {}

" ── diff buffer rendering ─────────────────────────────────────────────────

function! s:parse_diff_location(lines, lnum) abort
    if a:lnum < 1 || a:lnum > len(a:lines)
        return {}
    endif

    let l:hunk_idx = -1
    let l:new_start = 0
    let l:i = a:lnum - 1
    while l:i >= 0
        let l:line = a:lines[l:i]
        if l:line =~# '\m^@@'
            let l:m = matchlist(l:line, '\m^@@ -\d\+\%(,\d\+\)\? +\(\d\+\)')
            if !empty(l:m)
                let l:hunk_idx = l:i
                let l:new_start = str2nr(l:m[1])
                break
            endif
        endif
        let l:i -= 1
    endwhile

    if l:hunk_idx == -1 | return {} | endif

    let l:offset = 0
    let l:curr = l:hunk_idx + 1
    while l:curr < a:lnum - 1
        let l:prefix = a:lines[l:curr][0]
        if l:prefix !=# '-' && l:prefix !=# '\'
            let l:offset += 1
        endif
        let l:curr += 1
    endwhile

    let l:cur_line = a:lines[a:lnum - 1]
    let l:target_lnum = max([1, l:new_start + (l:cur_line[0] ==# '-' ? max([l:offset - 1, 0]) : l:offset)])

    let l:target_file = ''
    let l:i = l:hunk_idx
    while l:i >= 0
        let l:line = a:lines[l:i]
        if l:line =~# '\m^+++ '
            if l:line ==# '+++ /dev/null'
                return {}
            endif
            let l:target_file = substitute(l:line, '\m^+++ [ab]/', '', '')
            break
        endif
        let l:i -= 1
    endwhile

    if empty(l:target_file) | return {} | endif
    return {'file': l:target_file, 'lnum': l:target_lnum}
endfunction

function! s:on_jump() abort
    let l:target = s:parse_diff_location(getline(1, '$'), line('.'))
    if empty(l:target) || empty(l:target.file)
        return
    endif
    let l:root = get(b:, 'wplus_diff_root', '')
    let l:path = !empty(l:root) ? l:root . '/' . l:target.file : l:target.file

    call wplus#util#goto_edit_window()
    execute 'edit +' . l:target.lnum . ' ' . fnameescape(l:path)
endfunction

function! s:open_diff_buf() abort
    let l:existing = bufnr(s:buf_name)
    execute 'botright vsplit'
    if l:existing != -1 && bufexists(l:existing)
        execute 'buffer' l:existing
    else
        enew
        silent! execute 'file ' . s:buf_name
    endif
    let s:diff_buf = bufnr('%')
    setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted
    setlocal nonumber norelativenumber nowrap
    setfiletype diff
    nnoremap <buffer> <silent> q :close<CR>
    nnoremap <buffer> <silent> <CR> :call <SID>on_jump()<CR>
endfunction

function! s:fill_buf(lines) abort
    let l:winid = bufwinid(s:diff_buf)
    if l:winid == -1 | return | endif
    call win_execute(l:winid, 'setlocal modifiable')
    call win_execute(l:winid, 'silent %delete _')
    call setbufline(s:diff_buf, 1, empty(a:lines) ? ['(no changes)'] : a:lines)
    call win_execute(l:winid, 'setlocal nomodifiable')
    call win_execute(l:winid, 'call cursor(1, 1)')
endfunction

" ── open diff (async) ─────────────────────────────────────────────────────

function! s:finish_request(request) abort
    " Git can exit before Vim has delivered all channel output.
    if a:request isnot s:request || !a:request.closed || a:request.status is v:null
        return
    endif
    let s:request = {}
    let s:job = v:null
    if bufwinid(s:diff_buf) != -1
        try
            call call(a:request.done, [a:request.status, a:request.lines, a:request.errors])
        catch
            call wplus#util#log_exception('diffview', 'diff result handler failed', v:exception)
            call wplus#util#warn_msg('diffview', 'diff result handler failed: ' . v:exception)
        endtry
    endif
endfunction

function! s:on_close(request, channel) abort
    let a:request.closed = 1
    call s:finish_request(a:request)
endfunction

function! s:on_exit(request, job, status) abort
    let a:request.status = a:status
    call s:finish_request(a:request)
endfunction

function! s:run_git(root, args, Done) abort
    let l:previous = s:job
    let l:request = {'lines': [], 'errors': [], 'closed': 0, 'status': v:null, 'done': a:Done}
    let s:request = l:request
    if l:previous isnot v:null && job_status(l:previous) ==# 'run'
        call job_stop(l:previous)
    endif
    let s:job = job_start(['git', '-c', 'core.quotePath=false', '-C', a:root] + a:args, {
        \ 'in_io': 'null',
        \ 'out_cb': {_, line -> add(l:request.lines, line)},
        \ 'err_cb': {_, line -> add(l:request.errors, line)},
        \ 'close_cb': function('s:on_close', [l:request]),
        \ 'exit_cb': function('s:on_exit', [l:request]),
        \ })
    if job_status(s:job) ==# 'fail'
        let s:job = v:null
        let s:request = {}
        call s:fill_buf(['Failed to start Git'])
    endif
endfunction

function! s:show_result(status, lines, errors) abort
    call s:fill_buf(a:status == 0 ? a:lines : ['Git diff failed (exit ' . a:status . ')'] + a:errors)
endfunction

function! s:diff_args(options, paths, base) abort
    return ['diff', '--no-ext-diff'] + a:options + [a:base, '--'] + a:paths
endfunction

function! s:on_empty_tree(root, options, paths, failure, status, lines, errors) abort
    let l:tree = get(a:lines, 0, '')
    if a:status != 0 || l:tree !~# '\m^\x\+$'
        call s:show_result(a:failure.status, [], a:failure.errors)
        return
    endif
    call s:run_git(a:root, s:diff_args(a:options, a:paths, l:tree), function('s:show_result'))
endfunction

function! s:on_branch_refs(root, options, paths, failure, branch, status, lines, errors) abort
    " A missing branch ref is normal. An invalid ref can emit a warning even
    " when for-each-ref returns success, so preserve the original diff error.
    if a:status != 0 || !empty(a:errors) || index(a:lines, a:branch) >= 0
        call s:show_result(a:failure.status, [], a:failure.errors)
        return
    endif
    " Hash the empty tree using the repository's object format without writing it.
    call s:run_git(a:root, ['hash-object', '-t', 'tree', '--stdin'],
        \ function('s:on_empty_tree', [a:root, a:options, a:paths, a:failure]))
endfunction

function! s:on_symbolic_head(root, options, paths, failure, status, lines, errors) abort
    let l:branch = get(a:lines, 0, '')
    if a:status != 0 || stridx(l:branch, 'refs/heads/') != 0
        call s:show_result(a:failure.status, [], a:failure.errors)
        return
    endif
    call s:run_git(a:root, ['for-each-ref', '--format=%(refname)', l:branch],
        \ function('s:on_branch_refs', [a:root, a:options, a:paths, a:failure, l:branch]))
endfunction

function! s:on_head_diff(root, options, paths, status, lines, errors) abort
    if a:status == 0
        call s:show_result(a:status, a:lines, a:errors)
        return
    endif
    let l:failure = {'status': a:status, 'errors': a:errors}
    call s:run_git(a:root, ['symbolic-ref', '--quiet', 'HEAD'],
        \ function('s:on_symbolic_head', [a:root, a:options, a:paths, l:failure]))
endfunction

function! s:open(mode) abort
    let l:file = expand('%:p')
    if empty(l:file) | call wplus#util#warn_msg('diffview', 'No file') | return | endif

    let l:root = wplus#util#find_git_root(fnamemodify(l:file, ':h'))
    if empty(l:root) | call wplus#util#warn_msg('diffview', 'Not a git repository') | return | endif

    let l:options = a:mode ==# 'staged' ? ['--staged'] : []
    let l:paths = a:mode ==# 'all' ? [] : [wplus#util#relpath(l:root, l:file)]
    call s:open_diff_buf()
    let b:wplus_diff_root = l:root
    call s:fill_buf(['(loading diff...)'])
    call s:run_git(l:root, s:diff_args(l:options, l:paths, 'HEAD'),
        \ function('s:on_head_diff', [l:root, l:options, l:paths]))
endfunction

function! wplus#diffview#open(...) abort
    call s:open(get(a:, 1, '') ==# 'all' ? 'all' : 'file')
endfunction

function! wplus#diffview#open_all() abort
    call s:open('all')
endfunction

function! wplus#diffview#open_staged() abort
    call s:open('staged')
endfunction

function! wplus#diffview#commit(root, rev) abort
    if empty(a:root) || empty(a:rev) || !executable('git') | return | endif
    call s:open_diff_buf()
    let b:wplus_diff_root = a:root
    call s:fill_buf(['(loading commit ' . a:rev . '...)'])
    call s:run_git(a:root, ['show', '--no-ext-diff', a:rev], function('s:show_result'))
endfunction

function! wplus#diffview#_test_parse_diff_location(lines, lnum) abort
    return s:parse_diff_location(a:lines, a:lnum)
endfunction

" ── setup ─────────────────────────────────────────────────────────────────

function! wplus#diffview#setup() abort
    command! WdiffviewFile   call wplus#diffview#open()
    command! WdiffviewRepo   call wplus#diffview#open_all()
    command! WdiffviewStaged call wplus#diffview#open_staged()
    nnoremap <silent> <leader>gd :call wplus#diffview#open()<CR>
    nnoremap <silent> <leader>gD :call wplus#diffview#open_all()<CR>
endfunction
