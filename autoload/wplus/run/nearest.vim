" wplus/run/nearest.vim — Nearest test runner with inline pass/fail markers

if exists('g:autoloaded_wplus_run_nearest') | finish | endif
let g:autoloaded_wplus_run_nearest = 1

let s:SIGN_GROUP = 'wplus_test_nearest'
let s:active_job = v:null
let s:job_seq = 0

function! s:ensure_ui() abort
    if !hlexists('WplusTestPass')
        highlight default WplusTestPass ctermfg=2 guifg=#98c379
    endif
    if !hlexists('WplusTestFail')
        highlight default WplusTestFail ctermfg=1 guifg=#e06c75
    endif
    if !hlexists('WplusTestRunning')
        highlight default WplusTestRunning ctermfg=3 guifg=#e5c07b
    endif
    if has('signs')
        if empty(sign_getdefined('WplusTestPass'))
            call sign_define('WplusTestPass', {'text': '✓', 'texthl': 'WplusTestPass'})
        endif
        if empty(sign_getdefined('WplusTestFail'))
            call sign_define('WplusTestFail', {'text': '✗', 'texthl': 'WplusTestFail'})
        endif
        if empty(sign_getdefined('WplusTestRunning'))
            call sign_define('WplusTestRunning', {'text': '⟳', 'texthl': 'WplusTestRunning'})
        endif
    endif
    if has('textprop')
        for l:pair in [
            \ ['WplusTestPass', 'WplusTestPass'],
            \ ['WplusTestFail', 'WplusTestFail'],
            \ ['WplusTestRunning', 'WplusTestRunning'],
            \ ]
            if empty(prop_type_get(l:pair[0]))
                call prop_type_add(l:pair[0], {'highlight': l:pair[1]})
            endif
        endfor
    endif
endfunction

function! s:find_enclosing_py_class(lines, from_idx, func_indent) abort
    let l:i = a:from_idx
    while l:i >= 0
        let l:line = a:lines[l:i]
        let l:m = matchlist(l:line, '\v^\s*class\s+(\w+)')
        if !empty(l:m)
            let l:ind = strlen(matchstr(l:line, '\m^\s*'))
            if l:ind < a:func_indent
                return l:m[1]
            endif
        endif
        let l:i -= 1
    endwhile
    return ''
endfunction

function! s:has_rust_test_attr(lines, fn_idx) abort
    let l:checked = 0
    let l:i = a:fn_idx - 1
    while l:i >= 0 && l:checked < 3
        let l:t = trim(a:lines[l:i])
        if empty(l:t)
            let l:i -= 1
            continue
        endif
        if l:t =~# '\v^#\[%(\w+::)*test\s*\]'
            return 1
        endif
        if l:t !~# '\m^#\['
            break
        endif
        let l:checked += 1
        let l:i -= 1
    endwhile
    return 0
endfunction

function! wplus#run#nearest#detect(bufnr, lnum) abort
    let l:buf = a:bufnr == 0 ? bufnr('%') : a:bufnr
    let l:ft = getbufvar(l:buf, '&filetype', '')
    let l:lines = getbufline(l:buf, 1, a:lnum)
    if empty(l:lines) || empty(l:ft)
        return {}
    endif

    let l:i = len(l:lines) - 1
    while l:i >= 0
        let l:line = l:lines[l:i]
        let l:ln = l:i + 1
        if l:ft ==# 'go'
            let l:m = matchlist(l:line, '\v^\s*func\s+(%(Test|Benchmark|Example)\w+)\s*\(')
            if !empty(l:m)
                return {'name': l:m[1], 'lnum': l:ln, 'class': ''}
            endif
        elseif l:ft ==# 'python'
            let l:m = matchlist(l:line, '\v^\s*%(async\s+)?def\s+(test_\w+)\s*\(')
            if !empty(l:m)
                let l:ind = strlen(matchstr(l:line, '\m^\s*'))
                let l:cls = l:ind > 0 ? s:find_enclosing_py_class(l:lines, l:i - 1, l:ind) : ''
                return {'name': l:m[1], 'lnum': l:ln, 'class': l:cls}
            endif
        elseif l:ft ==# 'rust'
            let l:m = matchlist(l:line, '\v^\s*%(pub\s+)?%(async\s+)?fn\s+(\w+)\s*\(')
            if !empty(l:m) && s:has_rust_test_attr(l:lines, l:i)
                return {'name': l:m[1], 'lnum': l:ln, 'class': ''}
            endif
        elseif l:ft =~# '\v^(javascript|typescript|javascriptreact|typescriptreact)$'
            let l:m = matchlist(l:line, '\v^\s*%(it|test)%(\.only|\.skip)?\s*\(\s*[''"]([^''"]+)[''"]')
            if !empty(l:m)
                return {'name': l:m[1], 'lnum': l:ln, 'class': ''}
            endif
        elseif l:ft ==# 'vim'
            let l:m = matchlist(l:line, '\v^\s*fu%[nction]!=\s+(Test_\w+)\s*\(')
            if !empty(l:m)
                return {'name': l:m[1], 'lnum': l:ln, 'class': ''}
            endif
        endif
        let l:i -= 1
    endwhile
    return {}
endfunction

function! wplus#run#nearest#build_command(root, file, ft, info) abort
    if empty(a:info) || empty(get(a:info, 'name', ''))
        return []
    endif
    let l:root = substitute(a:root, '\m/\+$', '', '')
    let l:prefix = l:root . '/'
    let l:rel = strpart(a:file, 0, strlen(l:prefix)) ==# l:prefix
        \ ? strpart(a:file, strlen(l:prefix))
        \ : a:file

    if a:ft ==# 'go'
        let l:dir = fnamemodify(l:rel, ':h')
        let l:pkg = (l:dir ==# '.' || empty(l:dir)) ? '.' : './' . substitute(l:dir, '\m^\./', '', '')
        return ['go', 'test', '-v', '-run', '^' . a:info.name . '$', l:pkg]
    elseif a:ft ==# 'python'
        let l:node = l:rel . (empty(get(a:info, 'class', '')) ? '' : '::' . a:info.class) . '::' . a:info.name
        return ['pytest', '-q', l:node]
    elseif a:ft ==# 'rust'
        return ['cargo', 'test', a:info.name, '--', '--exact']
    elseif a:ft =~# '\v^(javascript|typescript|javascriptreact|typescriptreact)$'
        return ['npx', 'jest', l:rel, '-t', a:info.name]
    elseif a:ft ==# 'vim'
        let l:short = substitute(fnamemodify(a:file, ':t:r'), '\m^test_', '', '')
        return ['bash', l:root . '/test/run.sh', l:short]
    endif
    return []
endfunction

function! s:clear_line_markers(bufnr, lnum) abort
    if has('signs')
        for l:placed in sign_getplaced(a:bufnr, {'group': s:SIGN_GROUP, 'lnum': a:lnum})
            for l:s in get(l:placed, 'signs', [])
                call sign_unplace(s:SIGN_GROUP, {'buffer': a:bufnr, 'id': l:s.id})
            endfor
        endfor
    endif
    if has('textprop')
        for l:t in ['WplusTestPass', 'WplusTestFail', 'WplusTestRunning']
            silent! call prop_remove({'type': l:t, 'bufnr': a:bufnr}, a:lnum, a:lnum)
        endfor
    endif
endfunction

function! s:apply_marker(bufnr, lnum, status, detail) abort
    if !bufloaded(a:bufnr)
        return
    endif
    call s:ensure_ui()
    call s:clear_line_markers(a:bufnr, a:lnum)

    if a:status ==# 'pass'
        let l:kind = 'WplusTestPass'
        let l:text = '  ✓ PASS' . (empty(a:detail) ? '' : ' (' . a:detail . ')')
    elseif a:status ==# 'fail'
        let l:kind = 'WplusTestFail'
        let l:text = '  ✗ FAIL' . (empty(a:detail) ? '' : ' (' . a:detail . ')')
    else
        let l:kind = 'WplusTestRunning'
        let l:text = '  ⟳ running...'
    endif

    if has('signs')
        call sign_place(0, s:SIGN_GROUP, l:kind, a:bufnr, {'lnum': a:lnum, 'priority': 20})
    endif
    if has('textprop')
        silent! call prop_add(a:lnum, 0, {
            \ 'type': l:kind,
            \ 'bufnr': a:bufnr,
            \ 'text': l:text,
            \ 'text_align': 'after',
            \ })
    endif
endfunction

function! wplus#run#nearest#clear() abort
    let l:buf = bufnr('%')
    if has('signs')
        call sign_unplace(s:SIGN_GROUP, {'buffer': l:buf})
    endif
    if has('textprop')
        for l:t in ['WplusTestPass', 'WplusTestFail', 'WplusTestRunning']
            silent! call prop_remove({'type': l:t, 'all': 1, 'bufnr': l:buf})
        endfor
    endif
endfunction

function! s:on_test_exit(seq, bufnr, lnum, name, started, output, job, code) abort
    if a:seq !=# s:job_seq
        return
    endif
    let s:active_job = v:null
    let l:ms = float2nr(reltimefloat(reltime(a:started)) * 1000) . 'ms'
    let l:status = a:code == 0 ? 'pass' : 'fail'
    try
        call s:apply_marker(a:bufnr, a:lnum, l:status, l:ms)
        if a:code == 0
            call wplus#util#info_msg('run', printf('PASS %s (%s)', a:name, l:ms))
        else
            call setqflist([], 'r', {'title': '[wplus-test] ' . a:name, 'lines': a:output})
            call wplus#util#error_msg('run', printf('FAIL %s (%s) — :copen for output', a:name, l:ms))
        endif
    catch
        call wplus#util#log_exception('run', 'test exit handler failed', v:exception)
        call wplus#util#warn_msg('run', 'test exit handler failed: ' . v:exception)
    endtry
endfunction

function! wplus#run#nearest#run() abort
    if &modified && !&readonly && empty(&buftype) && !empty(expand('%'))
        silent write
    endif
    let l:buf = bufnr('%')
    let l:file = expand('%:p')
    let l:ft = &filetype
    if empty(l:file)
        call wplus#util#warn_msg('run', 'no file to test')
        return
    endif
    let l:info = wplus#run#nearest#detect(l:buf, line('.'))
    if empty(l:info)
        call wplus#util#warn_msg('run', 'no test found at or above cursor')
        return
    endif
    let l:root = wplus#root#find_root()
    if empty(l:root)
        let l:root = getcwd()
    endif
    let l:argv = wplus#run#nearest#build_command(l:root, l:file, l:ft, l:info)
    if empty(l:argv)
        call wplus#util#warn_msg('run', 'nearest test not supported for filetype: ' . l:ft)
        return
    endif

    if type(s:active_job) == v:t_job
        let s:job_seq += 1
        silent! call job_stop(s:active_job, 'kill')
        let s:active_job = v:null
    endif
    let l:seq = s:job_seq
    call s:apply_marker(l:buf, l:info.lnum, 'running', '')
    let l:output = []
    let l:started = reltime()
    let l:job = job_start(l:argv, {
        \ 'cwd': l:root,
        \ 'out_cb': {_, msg -> add(l:output, msg)},
        \ 'err_cb': {_, msg -> add(l:output, msg)},
        \ 'exit_cb': function('s:on_test_exit', [l:seq, l:buf, l:info.lnum, l:info.name, l:started, l:output]),
        \ })
    if type(l:job) == v:t_job
        let s:active_job = l:job
        call wplus#util#info_msg('run', 'running ' . l:info.name . '...')
    else
        call s:apply_marker(l:buf, l:info.lnum, 'fail', 'spawn error')
    endif
endfunction

function! wplus#run#nearest#_test_apply_result(bufnr, lnum, status, detail) abort
    call s:apply_marker(a:bufnr, a:lnum, a:status, a:detail)
endfunction

function! wplus#run#nearest#_test_bump_job_seq() abort
    let s:job_seq += 1
    return s:job_seq
endfunction

function! wplus#run#nearest#_test_apply_exit(seq, bufnr, lnum, name, started, output, code) abort
    call s:on_test_exit(a:seq, a:bufnr, a:lnum, a:name, a:started, a:output, v:null, a:code)
endfunction
