" Error/logging policy: message format, redaction, file sink, health view.

function! s:save_opts() abort
    return {
        \ 'level': get(g:, 'wplus_log_level', v:null),
        \ 'file': get(g:, 'wplus_log_file', v:null),
        \ 'max': get(g:, 'wplus_log_max_bytes', v:null),
        \ 'payload': get(g:, 'wplus_log_payload', v:null),
        \ 'lsp_log': get(g:, 'wplus_lsp_log_enabled', v:null),
        \ 'lsp_debug': get(g:, 'wplus_lsp_debug', v:null),
        \ }
endfunction

function! s:restore_opts(saved) abort
    for [l:key, l:val] in items(a:saved)
        let l:name = 'wplus_' . (l:key ==# 'max' ? 'log_max_bytes' : l:key ==# 'file' ? 'log_file' : l:key ==# 'level' ? 'log_level' : l:key ==# 'payload' ? 'log_payload' : l:key ==# 'lsp_log' ? 'lsp_log_enabled' : 'lsp_debug')
        if l:val is v:null
            silent! execute 'unlet! g:' . l:name
        else
            let g:[l:name] = l:val
        endif
    endfor
endfunction

function! Test_util_error_msg_sets_prefix_errmsg_and_recent() abort
    let l:saved = s:save_opts()
    let l:saved_errmsg = v:errmsg
    try
        let g:wplus_log_level = 0
        call wplus#log#clear_recent()
        call wplus#util#error_msg('demo', 'boom')
        call assert_true(v:errmsg =~# '\m\[wplus-demo\] boom', 'error_msg must set v:errmsg with module prefix')
        let l:recent = wplus#log#recent()
        call assert_equal(1, len(l:recent))
        call assert_equal('error', get(l:recent[0], 'level', ''))
        call assert_equal('demo', get(l:recent[0], 'module', ''))
        call assert_equal('boom', get(l:recent[0], 'message', ''))
    finally
        let v:errmsg = l:saved_errmsg
        call wplus#log#clear_recent()
        call s:restore_opts(l:saved)
    endtry
endfunction

function! Test_log_file_sink_redacts_and_restricts_permissions() abort
    let l:saved = s:save_opts()
    let l:dir = tempname()
    let l:path = l:dir . '/nested/wplus.log'
    try
        let g:wplus_log_level = 4
        let g:wplus_log_file = l:path
        let g:wplus_log_max_bytes = 1048576
        call wplus#log#log('error', 'demo', 'Authorization: Bearer supersecret-token sk-abcdefghijklmnop')
        call assert_true(filereadable(l:path), 'log file must be created')
        let l:lines = readfile(l:path)
        call assert_equal(1, len(l:lines))
        call assert_false(l:lines[0] =~# '\msupersecret-token', 'log must redact bearer tokens')
        call assert_false(l:lines[0] =~# '\msk-abcdefghijklmnop', 'log must redact sk- keys')
        call assert_true(l:lines[0] =~# '\m\[REDACTED\]')
        call assert_true(l:lines[0] =~# '\m\[ERROR\]\[demo\]')
        if !has('win32')
            call assert_match('rw-------', getfperm(l:path))
        endif
    finally
        call delete(l:dir, 'rf')
        call s:restore_opts(l:saved)
    endtry
endfunction

function! Test_log_file_rotates_when_large() abort
    let l:saved = s:save_opts()
    let l:dir = tempname()
    let l:path = l:dir . '/wplus.log'
    try
        call mkdir(l:dir, 'p')
        call writefile([repeat('a', 1200)], l:path)
        let g:wplus_log_level = 4
        let g:wplus_log_file = l:path
        let g:wplus_log_max_bytes = 1024
        call wplus#log#log('warn', 'demo', 'after rotation')
        call assert_true(filereadable(l:path . '.1'), 'oversized log must be rotated')
        call assert_equal(1, len(readfile(l:path)), 'new log starts with the new line')
        call assert_true(join(readfile(l:path), "\n") =~# 'after rotation')
    finally
        call delete(l:dir, 'rf')
        call s:restore_opts(l:saved)
    endtry
endfunction

function! Test_lsp_log_uses_configured_file_not_cwd() abort
    let l:saved = s:save_opts()
    let l:dir = tempname()
    let l:work = l:dir . '/work'
    let l:path = l:dir . '/state/wplus.log'
    let l:saved_cwd = getcwd()
    try
        call mkdir(l:work, 'p')
        let g:wplus_log_level = 0
        let g:wplus_log_file = l:path
        let g:wplus_lsp_log_enabled = 1
        execute 'cd ' . fnameescape(l:work)
        call wplus#lsp#rpc#log('python', 'HOVER_SKIP', 'translation rejected')
        call assert_false(filereadable(l:work . '/lsp.log'), 'lsp log must not be written into cwd')
        call assert_true(filereadable(l:path), 'configured log file must receive lsp lines')
        call assert_true(join(readfile(l:path), "\n") =~# 'HOVER_SKIP')
    finally
        execute 'cd ' . fnameescape(l:saved_cwd)
        call delete(l:dir, 'rf')
        call s:restore_opts(l:saved)
    endtry
endfunction

function! Test_log_payload_is_opt_in() abort
    let l:saved = s:save_opts()
    try
        silent! unlet g:wplus_log_payload
        call assert_equal(0, wplus#log#payload())
        let g:wplus_log_payload = 1
        call assert_equal(1, wplus#log#payload())
    finally
        call s:restore_opts(l:saved)
    endtry
endfunction

function! Test_health_reports_logging_and_recent_errors() abort
    let l:saved = s:save_opts()
    let l:dir = tempname()
    let l:path = l:dir . '/wplus.log'
    try
        let g:wplus_log_level = 0
        let g:wplus_log_file = l:path
        call wplus#log#clear_recent()
        call wplus#util#error_msg('demo', 'visible failure')
        call wplus#health#check()
        let l:buf = bufnr('__WplusHealth__')
        call assert_true(l:buf > 0, 'health buffer must open')
        let l:text = join(getbufline(l:buf, 1, '$'), "\n")
        call assert_true(l:text =~# '\mLog file: ', 'health must show the log file location')
        call assert_true(stridx(l:text, l:path) >= 0, 'health must show configured log path')
        call assert_true(stridx(l:text, 'visible failure') >= 0, 'health must list recent errors')
        call assert_true(stridx(l:text, 'wplus-demo') >= 0, 'health must include module')
    finally
        silent! execute 'bwipeout! ' . bufnr('__WplusHealth__')
        call delete(l:dir, 'rf')
        call wplus#log#clear_recent()
        call s:restore_opts(l:saved)
    endtry
endfunction

function! Test_log_show_opens_scratch_buffer() abort
    let l:saved = s:save_opts()
    let l:dir = tempname()
    try
        let g:wplus_log_level = 0
        let g:wplus_log_file = l:dir . '/wplus.log'
        call wplus#log#show(10)
        let l:buf = bufnr('__WplusLog__')
        call assert_true(l:buf > 0, 'log buffer must open')
        let l:text = join(getbufline(l:buf, 1, '$'), "\n")
        call assert_true(l:text =~# '\mRecent errors/warnings:')
    finally
        silent! execute 'bwipeout! ' . bufnr('__WplusLog__')
        call delete(l:dir, 'rf')
        call s:restore_opts(l:saved)
    endtry
endfunction

function! Test_log_options_validate() abort
    let l:saved = s:save_opts()
    try
        let g:wplus_log_level = 9
        let g:wplus_log_max_bytes = 10
        let g:wplus_log_payload = 'yes'
        let l:warnings = wplus#config#validate()
        call assert_equal(0, g:wplus_log_level)
        call assert_equal(1048576, g:wplus_log_max_bytes)
        call assert_equal(0, g:wplus_log_payload)
        call assert_equal(3, len(l:warnings), 'each invalid log option must warn')
    finally
        call s:restore_opts(l:saved)
    endtry
endfunction
