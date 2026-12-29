" wplus/lsp/server.vim — LSP server module

if exists('g:autoloaded_wplus_lsp_server') | finish | endif
let g:autoloaded_wplus_lsp_server = 1

function! wplus#lsp#server#did_open(ft, ...) abort
    let l:__st_active_root_keys = wplus#lsp#state#get('active_root_keys')
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:buf = a:0 ? a:1 : bufnr('%')
    if getbufvar(l:buf, 'wplus_largefile', 0) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(l:buf)
    if empty(l:uri) || !has_key(l:__st_servers, a:ft) | return | endif
    let l:server = l:__st_servers[a:ft]
    let l:key = get(l:server, 'key', get(l:__st_active_root_keys, a:ft, ''))
    call setbufvar(l:buf, 'wplus_lsp_server_key', l:key)
    call setbufvar(l:buf, 'wplus_lsp_uri', l:uri)
    if has_key(get(l:server, 'opened_uris', {}), l:uri) | return | endif
    " The initialize handshake must finish first; servers like gopls create
    " their workspace view on `initialized` and report bogus diagnostics if
    " didOpen arrives earlier. handle_request_result opens pending buffers.
    if !get(l:server, 'initialized', 0) | return | endif

    let l:lines = getbufline(l:buf, 1, '$')
    if empty(l:lines) | let l:lines = [''] | endif
    call setbufvar(l:buf, 'wplus_lsp_version', 1)
    call setbufvar(l:buf, 'wplus_lsp_prev_lines', l:lines)
    let l:server.opened_uris[l:uri] = 1
    let l:language = wplus#lsp#protocol#language_id(getbufvar(l:buf, '&filetype'))
    let l:params = {'textDocument': {'uri': l:uri, 'languageId': l:language, 'version': 1, 'text': join(l:lines, "\n") . "\n"}}
    call wplus#lsp#rpc#send(a:ft, 'textDocument/didOpen', l:params, 1)
    if l:buf == bufnr('%')
        call wplus#lsp#diagnostics#request_inlay_hints()
        call wplus#lsp#diagnostics#request_semantic_tokens()
        call wplus#lsp#navigation#request_document_links()
    endif
endfunction

function! wplus#lsp#server#did_close(bufnr) abort
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:timer = getbufvar(a:bufnr, 'wplus_lsp_change_timer', -1)
    if l:timer != -1
        silent! call timer_stop(l:timer)
        call setbufvar(a:bufnr, 'wplus_lsp_change_timer', -1)
    endif
    let l:uri = getbufvar(a:bufnr, 'wplus_lsp_uri', '')
    let l:ft  = getbufvar(a:bufnr, '&filetype', '')
    let l:key = getbufvar(a:bufnr, 'wplus_lsp_server_key', '')
    if !empty(l:uri) && !empty(l:ft) && has_key(l:__st_root_servers, l:key)
        call wplus#lsp#rpc#send_on_server(l:key, l:ft, 'textDocument/didClose', {'textDocument': {'uri': l:uri}}, 1)
        if has_key(l:__st_root_servers[l:key].opened_uris, l:uri)
            call remove(l:__st_root_servers[l:key].opened_uris, l:uri)
        endif
        call setbufvar(a:bufnr, 'wplus_lsp_server_key', '')
    endif
endfunction

function! wplus#lsp#server#did_change(ft, buf) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !has_key(l:__st_servers, a:ft) || getbufvar(a:buf, 'wplus_largefile', 0) | return | endif
    let l:timer = getbufvar(a:buf, 'wplus_lsp_change_timer', -1)
    if l:timer != -1 | silent! call timer_stop(l:timer) | endif
    let l:new_timer = timer_start(g:wplus_lsp_change_delay, {-> wplus#lsp#server#do_did_change(a:ft, a:buf)})
    call setbufvar(a:buf, 'wplus_lsp_change_timer', l:new_timer)
endfunction

function! wplus#lsp#server#do_did_change(ft, buf) abort
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    call setbufvar(a:buf, 'wplus_lsp_change_timer', -1)
    if !bufloaded(a:buf) || getbufvar(a:buf, 'wplus_largefile', 0) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(a:buf)
    if empty(l:uri) | return | endif
    let l:ver = getbufvar(a:buf, 'wplus_lsp_version', 1) + 1
    call setbufvar(a:buf, 'wplus_lsp_version', l:ver)

    let l:new_lines = getbufline(a:buf, 1, '$')
    let l:prev_lines = getbufvar(a:buf, 'wplus_lsp_prev_lines', [])
    let l:change = wplus#lsp#protocol#compute_change_range(l:prev_lines, l:new_lines)
    call setbufvar(a:buf, 'wplus_lsp_prev_lines', l:new_lines)

    if empty(l:change)
        return
    endif

    let l:content_change = {
        \ 'range': {
        \   'start': {'line': l:change.start, 'character': 0},
        \   'end':   {'line': l:change.end,   'character': 0},
        \ },
        \ 'rangeLength': l:change.rangeLength,
        \ 'text': l:change.text,
        \ }
    let l:params = {'textDocument': {'uri': l:uri, 'version': l:ver}, 'contentChanges': [l:content_change]}
    let l:key = getbufvar(a:buf, 'wplus_lsp_server_key', '')
    if has_key(l:__st_root_servers, l:key) && get(l:__st_root_servers[l:key], 'initialized', 0)
        call wplus#lsp#rpc#send_on_server(l:key, a:ft, 'textDocument/didChange', l:params, 1)
    endif
endfunction

function! wplus#lsp#server#flush_changes(...) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:buf = a:0 > 0 ? a:1 : bufnr('%')
    let l:timer = getbufvar(l:buf, 'wplus_lsp_change_timer', -1)
    if l:timer != -1
        silent! call timer_stop(l:timer)
        call setbufvar(l:buf, 'wplus_lsp_change_timer', -1)
        let l:ft = getbufvar(l:buf, '&filetype', '')
        if !empty(l:ft) && has_key(l:__st_servers, l:ft)
            call wplus#lsp#server#do_did_change(l:ft, l:buf)
        endif
    endif
endfunction

function! wplus#lsp#server#did_save(ft) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !has_key(l:__st_servers, a:ft) | return | endif
    if !get(l:__st_servers[a:ft], 'initialized', 0) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call wplus#lsp#rpc#send(a:ft, 'textDocument/didSave', {'textDocument': {'uri': l:uri}}, 1)
    call wplus#lsp#diagnostics#request_inlay_hints()
    call wplus#lsp#diagnostics#request_semantic_tokens()
    call wplus#lsp#navigation#request_document_links()
endfunction

function! wplus#lsp#server#status() abort
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    if !empty(wplus#lsp#state#get('status_override'))
        return copy(wplus#lsp#state#get('status_override'))
    endif
    if !get(g:, 'wplus_lsp_enabled', 1)
        return {'state': 'disabled', 'server': ''}
    endif
    let l:ft = &filetype
    let l:root = wplus#lsp#config#project_root()
    let l:cmd = wplus#lsp#config#resolve_server_config(l:ft, l:root)
    let l:name = !empty(l:cmd) ? fnamemodify(l:cmd[0], ':t') : ''
    let l:server = get(l:__st_root_servers, wplus#lsp#config#server_key(l:ft, l:root), {})
    if empty(l:server) || !wplus#lsp#config#job_running(l:server.job)
        return {'state': 'inactive', 'server': l:name}
    endif
    if !get(l:server, 'initialized', 0)
        return {'state': 'starting', 'server': l:name}
    endif
    return {'state': 'active', 'server': empty(l:name) ? l:ft : l:name}
endfunction

function! wplus#lsp#server#server_summary() abort
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:out = []
    for l:key in sort(keys(l:__st_root_servers))
        let l:srv = l:__st_root_servers[l:key]
        call add(l:out, {
            \ 'key': l:key,
            \ 'running': wplus#lsp#config#job_running(get(l:srv, 'job', v:null)),
            \ 'initialized': get(l:srv, 'initialized', 0),
            \ })
    endfor
    return l:out
endfunction

function! wplus#lsp#server#action_unavailable(method) abort
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:server = get(l:__st_root_servers, wplus#lsp#config#server_key(&filetype, wplus#lsp#config#project_root()), {})
    if empty(l:server) || !wplus#lsp#config#job_running(l:server.job)
        return 'LSP connection required'
    endif
    if empty(wplus#lsp#protocol#get_buf_uri(bufnr('%')))
        return 'File required'
    endif
    if !get(l:server, 'initialized', 0)
        return 'LSP server is starting'
    endif
    return wplus#lsp#rpc#supports(&filetype, a:method, 1, l:server) ? '' : 'LSP action unsupported'
endfunction

function! wplus#lsp#server#activate_server(ft) abort
    let l:__st_active_root_keys = wplus#lsp#state#get('active_root_keys')
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:key = wplus#lsp#config#server_key(a:ft, wplus#lsp#config#project_root())
    if has_key(l:__st_root_servers, l:key) && wplus#lsp#config#job_running(l:__st_root_servers[l:key].job)
        let l:__st_servers[a:ft] = l:__st_root_servers[l:key]
        let l:__st_active_root_keys[a:ft] = l:key
        call setbufvar(bufnr('%'), 'wplus_lsp_server_key', l:key)
        return 1
    endif
    if has_key(l:__st_servers, a:ft) | call remove(l:__st_servers, a:ft) | endif
    if has_key(l:__st_active_root_keys, a:ft) | call remove(l:__st_active_root_keys, a:ft) | endif
    return 0
endfunction

function! wplus#lsp#server#on_server_exit(ft, key, job, status) abort
    let l:__st_active_root_keys = wplus#lsp#state#get('active_root_keys')
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:__st_server_crashes = wplus#lsp#state#get('server_crashes')
    let l:__st_servers = wplus#lsp#state#get('servers')
    if has_key(l:__st_root_servers, a:key) && get(l:__st_root_servers[a:key], 'job', v:null) is a:job
        let l:srv = remove(l:__st_root_servers, a:key)
        for [l:id, l:req] in items(get(l:srv, 'requests', {}))
            if type(l:req) == v:t_dict && get(l:req, 'is_user', 0)
                call wplus#util#warn_msg('lsp', 'LSP server exited during ' . get(l:req, 'method', 'request'))
            endif
        endfor
    endif
    if get(l:__st_active_root_keys, a:ft, '') ==# a:key
        if has_key(l:__st_active_root_keys, a:ft) | call remove(l:__st_active_root_keys, a:ft) | endif
        if has_key(l:__st_servers, a:ft) | call remove(l:__st_servers, a:ft) | endif
    endif
    if a:status != 0
        let l:now = localtime()
        let l:rec = get(l:__st_server_crashes, a:key, {'count': 0, 'window_start': l:now, 'blocked_until': 0})
        if (l:now - l:rec.window_start) > 60
            let l:rec = {'count': 1, 'window_start': l:now, 'blocked_until': 0}
        else
            let l:rec.count += 1
        endif
        if l:rec.count >= 3
            let l:rec.blocked_until = l:now + 60
            call wplus#util#warn_msg('lsp', printf('LSP server (%s) crashed %d times; pausing restart for 60s', a:ft, l:rec.count))
        endif
        let l:__st_server_crashes[a:key] = l:rec
    endif
    silent! redrawstatus
endfunction

function! wplus#lsp#server#start_server(ft) abort
    let l:__st_active_root_keys = wplus#lsp#state#get('active_root_keys')
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:__st_server_crashes = wplus#lsp#state#get('server_crashes')
    let l:__st_servers = wplus#lsp#state#get('servers')
    if get(b:, 'wplus_largefile', 0) | return | endif
    let l:root = wplus#lsp#config#project_root()
    let l:key = wplus#lsp#config#server_key(a:ft, l:root)
    let l:crash = get(l:__st_server_crashes, l:key, {})
    if !empty(l:crash) && localtime() < get(l:crash, 'blocked_until', 0)
        return
    endif
    if has_key(l:__st_root_servers, l:key) && wplus#lsp#config#job_running(l:__st_root_servers[l:key].job)
        let l:__st_servers[a:ft] = l:__st_root_servers[l:key]
        let l:__st_active_root_keys[a:ft] = l:key
        call setbufvar(bufnr('%'), 'wplus_lsp_server_key', l:key)
        if get(l:__st_root_servers[l:key], 'initialized', 0)
            call wplus#lsp#server#did_open(a:ft)
        endif
        return
    endif
    if has_key(l:__st_root_servers, l:key)
        call remove(l:__st_root_servers, l:key)
    endif
    let l:cmd = wplus#lsp#config#resolve_server_config(a:ft, l:root)
    if type(l:cmd) != v:t_list || empty(l:cmd) || !executable(l:cmd[0])
        call wplus#lsp#server#activate_server(a:ft)
        return
    endif
    let l:job_opts = {
        \ 'in_mode': 'raw',
        \ 'out_mode': 'raw',
        \ 'out_cb': {c, m -> wplus#lsp#rpc#on_stdout(a:ft, l:key, c, m)},
        \ 'err_cb': {c, m -> wplus#lsp#rpc#log(a:ft, 'STDERR', m)},
        \ 'exit_cb': {j, st -> wplus#lsp#server#on_server_exit(a:ft, l:key, j, st)},
        \ }
    let l:env = wplus#lsp#config#build_server_env(a:ft, l:root)
    if !empty(l:env)
        let l:job_opts.env = l:env
    endif
    let l:venv = a:ft ==# 'python' ? wplus#lsp#config#find_python_venv(l:root) : ''
    let l:python_path = !empty(l:venv) ? wplus#lsp#config#venv_python_bin(l:venv) : ''
    let l:job = job_start(l:cmd, l:job_opts)
    if type(l:job) != v:t_job | return | endif
    let l:__st_root_servers[l:key] = {
        \ 'key': l:key,
        \ 'ft': a:ft,
        \ 'name': fnamemodify(l:cmd[0], ':t'),
        \ 'job': l:job,
        \ 'root': l:root,
        \ 'python_path': l:python_path,
        \ 'opened_uris': {},
        \ 'channel': job_getchannel(l:job),
        \ 'last_id': 0,
        \ 'requests': {},
        \ 'buffer': '',
        \ 'caps': {},
        \ 'initialized': 0,
        \ }
    let l:__st_servers[a:ft] = l:__st_root_servers[l:key]
    let l:__st_active_root_keys[a:ft] = l:key
    call setbufvar(bufnr('%'), 'wplus_lsp_server_key', l:key)
    let l:root_uri = wplus#lsp#protocol#get_uri(l:root)
    call wplus#lsp#rpc#send(a:ft, 'initialize', {
        \ 'processId': getpid(),
        \ 'rootUri': l:root_uri,
        \ 'workspaceFolders': [{'uri': l:root_uri, 'name': fnamemodify(l:root, ':t')}],
        \ 'capabilities': {
        \   'workspace': {'configuration': v:true, 'workspaceFolders': v:true},
        \   'textDocument': {
        \   'synchronization': {'didChange': 1, 'willSave': v:true, 'didSave': v:true},
        \   'hover': {'contentFormat': g:wplus_lsp_hover_translate is# 1 ? ['markdown', 'plaintext'] : ['plaintext', 'markdown']},
        \   'definition': {'dynamicRegistration': v:true},
        \   'references': {'dynamicRegistration': v:true},
        \   'completion': {'completionItem': {'snippetSupport': v:true, 'documentationFormat': ['plaintext', 'markdown']}},
        \   'rename': {'dynamicRegistration': v:true, 'prepareSupport': v:false},
        \   'codeAction': {'dynamicRegistration': v:true, 'codeActionLiteralSupport': {'codeActionKind': {'valueSet': []}}},
        \   'signatureHelp': {'signatureInformation': {'documentationFormat': ['plaintext', 'markdown']}},
        \   'inlayHint': {'dynamicRegistration': v:true},
        \   'documentSymbol': {'hierarchicalDocumentSymbolSupport': v:true},
        \   'formatting': {'dynamicRegistration': v:true},
        \   'rangeFormatting': {'dynamicRegistration': v:true},
        \   'documentHighlight': {'dynamicRegistration': v:true},
        \   'foldingRange': {'dynamicRegistration': v:true},
        \   'publishDiagnostics': {'relatedInformation': v:true},
        \ }}})
endfunction

function! wplus#lsp#server#stop(ft) abort
    let l:__st_active_root_keys = wplus#lsp#state#get('active_root_keys')
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:key = get(l:__st_active_root_keys, a:ft, wplus#lsp#config#server_key(a:ft, wplus#lsp#config#project_root()))
    if !has_key(l:__st_root_servers, l:key) | return | endif
    let l:server = l:__st_root_servers[l:key]
    if wplus#lsp#config#job_running(l:server.job)
        call wplus#lsp#rpc#send_on_server(l:key, a:ft, 'shutdown', {})
        call wplus#lsp#rpc#send_on_server(l:key, a:ft, 'exit', {}, 1)
        silent! call job_stop(l:server.job)
    endif
    call remove(l:__st_root_servers, l:key)
    if get(l:__st_active_root_keys, a:ft, '') ==# l:key
        if has_key(l:__st_active_root_keys, a:ft) | call remove(l:__st_active_root_keys, a:ft) | endif
        if has_key(l:__st_servers, a:ft) | call remove(l:__st_servers, a:ft) | endif
    endif
endfunction

function! wplus#lsp#server#stop_all() abort
    let l:__st_diag_timers = wplus#lsp#state#get('diag_timers')
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    for [l:key, l:server] in items(copy(l:__st_root_servers))
        let l:ft = get(l:server, 'ft', '')
        if wplus#lsp#config#job_running(l:server.job)
            call wplus#lsp#rpc#send_on_server(l:key, l:ft, 'shutdown', {})
            call wplus#lsp#rpc#send_on_server(l:key, l:ft, 'exit', {}, 1)
            let l:i = 0
            while l:i < 10 && wplus#lsp#config#job_running(l:server.job)
                sleep 20m
                let l:i += 1
            endwhile
            if wplus#lsp#config#job_running(l:server.job)
                silent! call job_stop(l:server.job)
            endif
        endif
    endfor
    call wplus#lsp#state#set('servers', {})
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#state#set('root_servers', {})
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    call wplus#lsp#state#set('active_root_keys', {})
    let l:__st_active_root_keys = wplus#lsp#state#get('active_root_keys')
    if wplus#lsp#state#get('timeout_timer') > 0
        call timer_stop(wplus#lsp#state#get('timeout_timer'))
        call wplus#lsp#state#set('timeout_timer', -1)
    endif
    for l:t in values(l:__st_diag_timers)
        silent! call timer_stop(l:t)
    endfor
    call wplus#lsp#state#set('diag_timers', {})
    let l:__st_diag_timers = wplus#lsp#state#get('diag_timers')
    call wplus#lsp#hover#cancel_auto_hover_timer()
    call wplus#lsp#completion#cancel_auto_complete_timer()
    call wplus#lsp#state#set('hover_focused', 0)
    call wplus#lsp#state#set('hover_lines', [])
    call wplus#lsp#state#set('pending_doc_symbols_buf', -1)
endfunction

function! wplus#lsp#server#restart() abort
    let l:__st_server_crashes = wplus#lsp#state#get('server_crashes')
    let l:ft = &filetype
    if empty(l:ft)
        call wplus#util#warn_msg('lsp', 'No filetype in current buffer')
        return
    endif
    let l:root = wplus#lsp#config#project_root()
    let l:key = wplus#lsp#config#server_key(l:ft, l:root)
    if has_key(l:__st_server_crashes, l:key)
        call remove(l:__st_server_crashes, l:key)
    endif
    call wplus#lsp#server#stop(l:ft)
    call wplus#lsp#server#start_server(l:ft)
    call wplus#util#info_msg('lsp', 'Restarted LSP server for ' . l:ft)
endfunction

function! wplus#lsp#server#info() abort
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:ft = &filetype
    let l:root = wplus#lsp#config#project_root()
    let l:cmd = !empty(l:ft) ? wplus#lsp#config#resolve_server_config(l:ft, l:root) : []
    let l:lines = [
        \ '=== vim-wplus LSP Info ===',
        \ '',
        \ 'Current Buffer:',
        \ '  Filetype:      ' . (empty(l:ft) ? '(none)' : l:ft),
        \ '  Project root:  ' . (empty(l:root) ? '(none)' : l:root),
        \ '  Server cmd:    ' . (empty(l:cmd) ? '(not configured)' : join(l:cmd, ' ')),
        \ '  Python venv:   ' . (empty(g:wplus_python_venv) ? '(auto)' : g:wplus_python_venv),
        \ '  Virtual diag:  ' . (get(g:, 'wplus_lsp_virtual_diag', 1) ? 'on' : 'off'),
        \ '  Inlay hints:   ' . (get(g:, 'wplus_lsp_inlay_hints', 1) ? 'on' : 'off'),
        \ '  Auto hover:    ' . (get(g:, 'wplus_lsp_auto_hover', 1) ? 'on' : 'off'),
        \ '',
        \ 'Active Servers:',
        \ ]
    let l:summary = wplus#lsp#server#server_summary()
    if empty(l:summary)
        call add(l:lines, '  (none)')
    else
        for l:s in l:summary
            let l:st = l:s.running ? (l:s.initialized ? 'active' : 'starting') : 'stopped'
            let l:srv = get(l:__st_root_servers, l:s.key, {})
            let l:caps_n = type(get(l:srv, 'caps', {})) == v:t_dict ? len(l:srv.caps) : 0
            call add(l:lines, printf('  - %-26s [%s, caps=%d]', l:s.key, l:st, l:caps_n))
        endfor
    endif

    let l:existing = bufnr('__WplusLspInfo__')
    if l:existing != -1 && bufexists(l:existing)
        let l:win = bufwinid(l:existing)
        if l:win != -1
            call win_gotoid(l:win)
        elseif &modified || &buftype !=# ''
            execute 'botright sbuffer' l:existing
        else
            execute 'buffer' l:existing
        endif
    else
        if &modified || &buftype !=# ''
            botright new
        else
            enew
        endif
        try
            execute 'file __WplusLspInfo__'
        catch
            call wplus#log#log('debug', 'lsp', 'cannot name info buffer: ' . v:exception)
        endtry
    endif
    setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted
    setlocal modifiable
    silent %delete _
    call setline(1, l:lines)
    setlocal nomodifiable
    nnoremap <buffer> <silent> q :execute winnr('$') == 1 ? 'enew' : 'close'<CR>
endfunction

function! wplus#lsp#server#check_request_timeouts(timer) abort
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:now = localtime()
    for [l:key, l:server] in items(l:__st_root_servers)
        for [l:id, l:req] in items(l:server.requests)
            let l:at = type(l:req) == v:t_dict ? get(l:req, 'at', l:now) : l:now
            if (l:now - l:at) >= g:wplus_lsp_request_timeout
                call remove(l:server.requests, l:id)
                let l:method = type(l:req) == v:t_dict ? get(l:req, 'method', '') : l:req
                if type(l:req) == v:t_dict && get(l:req, 'is_user', 0)
                    call wplus#util#warn_msg('lsp', 'LSP request timed out: ' . l:method)
                endif
            endif
        endfor
    endfor
endfunction
