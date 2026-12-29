" wplus/lsp/rpc.vim — JSON-RPC transport, framing and request dispatch

if exists('g:autoloaded_wplus_lsp_rpc') | finish | endif
let g:autoloaded_wplus_lsp_rpc = 1

function! wplus#lsp#rpc#log(ft, type, msg) abort
    if !wplus#log#enabled('debug', 'lsp') | return | endif
    let l:msg = wplus#log#redact(a:msg, 1024)
    call wplus#log#log('debug', 'lsp', printf('[%s][%s] %s', a:ft, a:type, l:msg))
endfunction

function! wplus#lsp#rpc#supports(ft, method, ...) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:__st_warned_caps = wplus#lsp#state#get('warned_caps')
    let l:silent = a:0 > 0 ? a:1 : 0
    let l:s = a:0 > 1 ? a:2 : get(l:__st_servers, a:ft, {})
    if empty(l:s) | return 0 | endif
    if !get(l:s, 'initialized', 0) | return 1 | endif
    let l:caps = get(l:s, 'caps', {})
    if empty(l:caps) | return 1 | endif

    let l:cap_map = {
        \ 'textDocument/hover': 'hoverProvider',
        \ 'textDocument/definition': 'definitionProvider',
        \ 'textDocument/references': 'referencesProvider',
        \ 'textDocument/completion': 'completionProvider',
        \ 'textDocument/formatting': 'documentFormattingProvider',
        \ 'textDocument/rangeFormatting': 'documentRangeFormattingProvider',
        \ 'textDocument/documentSymbol': 'documentSymbolProvider',
        \ 'textDocument/documentHighlight': 'documentHighlightProvider',
        \ 'textDocument/foldingRange': 'foldingRangeProvider',
        \ 'textDocument/signatureHelp': 'signatureHelpProvider',
        \ 'textDocument/inlayHint': 'inlayHintProvider',
        \ 'textDocument/codeAction': 'codeActionProvider',
        \ 'textDocument/rename': 'renameProvider',
        \ 'textDocument/prepareRename': 'renameProvider',
        \ 'textDocument/typeDefinition': 'typeDefinitionProvider',
        \ 'textDocument/implementation': 'implementationProvider',
        \ 'workspace/symbol': 'workspaceSymbolProvider',
        \ 'textDocument/semanticTokens': 'semanticTokensProvider',
        \ 'textDocument/documentLink': 'documentLinkProvider',
        \ 'textDocument/prepareCallHierarchy': 'callHierarchyProvider',
        \ 'callHierarchy/incomingCalls': 'callHierarchyProvider',
        \ 'callHierarchy/outgoingCalls': 'callHierarchyProvider',
        \ }

    if has_key(l:cap_map, a:method)
        let l:cap_key = l:cap_map[a:method]
        let l:val = get(l:caps, l:cap_key, v:true)
        let l:ok = 1
        if type(l:val) == v:t_bool
            let l:ok = l:val
        elseif type(l:val) == v:t_dict
            let l:ok = !empty(l:val)
        endif
        if !l:ok
            let l:wkey = a:ft . ':' . a:method
            if !l:silent && !has_key(l:__st_warned_caps, l:wkey)
                let l:__st_warned_caps[l:wkey] = 1
                call wplus#util#warn_msg('lsp', 'LSP server for ' . a:ft . ' does not support ' . a:method)
            endif
            return 0
        endif
    endif

    return 1
endfunction

" True when a request for this buffer/method/tag is still awaiting a response.
function! wplus#lsp#rpc#request_pending(ft, method, bufnr, tag) abort
    let l:s = get(wplus#lsp#state#get('servers'), a:ft, {})
    for l:req in values(get(l:s, 'requests', {}))
        if type(l:req) == v:t_dict
                    \ && get(l:req, 'method', '') ==# a:method
                    \ && get(l:req, 'bufnr', -1) == a:bufnr
                    \ && get(l:req, 'tag', '') ==# a:tag
            return 1
        endif
    endfor
    return 0
endfunction

function! wplus#lsp#rpc#send(ft, method, params, ...) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if wplus#lsp#state#get('callback_server_ft') !=# a:ft
        call wplus#lsp#server#activate_server(a:ft)
    endif
    if !has_key(l:__st_servers, a:ft) | return 0 | endif
    let l:is_notify = a:0 > 0 ? a:1 : 0
    let l:is_user   = a:0 > 1 ? a:2 : 0
    let l:tag       = a:0 > 2 ? a:3 : ''

    if !l:is_notify && !wplus#lsp#rpc#supports(a:ft, a:method)
        return 0
    endif

    let l:s = l:__st_servers[a:ft]
    if !wplus#lsp#config#job_running(l:s.job) | return 0 | endif

    " LSP forbids any message except the initialize handshake (and teardown)
    " before the initialize response. Servers such as gopls create their
    " workspace view on `initialized`; early didOpen or requests produce bogus
    " diagnostics or dropped requests.
    if !get(l:s, 'initialized', 0)
                \ && index(['initialize', 'initialized', 'shutdown', 'exit'], a:method) < 0
        call wplus#lsp#rpc#log(a:ft, 'PRE_INIT_DROP', a:method)
        return 0
    endif

    let l:req = {'jsonrpc': '2.0', 'method': a:method, 'params': a:params}
    if !l:is_notify
        let l:s.last_id += 1
        let l:req.id = l:s.last_id
        let l:req_uri = get(get(a:params, 'textDocument', {}), 'uri', '')
        let l:req_buf = !empty(l:req_uri) ? bufnr(wplus#lsp#protocol#decode_uri_path(l:req_uri)) : bufnr('%')
        if l:req_buf <= 0 | let l:req_buf = bufnr('%') | endif
        let l:s.requests[l:req.id] = {
            \ 'method': a:method,
            \ 'tag': l:tag,
            \ 'at': localtime(),
            \ 'is_user': l:is_user,
            \ 'uri': l:req_uri,
            \ 'bufnr': l:req_buf,
            \ 'changedtick': getbufvar(l:req_buf, 'changedtick', b:changedtick),
            \ 'lnum': line('.'),
            \ 'col': col('.'),
            \ }
    endif

    let l:payload = json_encode(l:req)
    let l:msg = 'Content-Length: ' . strlen(l:payload) . "\r\n\r\n" . l:payload
    call wplus#lsp#rpc#log(a:ft, 'SEND', wplus#log#payload()
                \ ? l:payload
                \ : printf('%s (%d bytes)', a:method, strlen(l:payload)))
    try
        call ch_sendraw(l:s.channel, l:msg)
        return l:is_notify ? 1 : l:s.last_id
    catch
        call wplus#lsp#rpc#log(a:ft, 'SEND_ERR', v:exception)
        return 0
    endtry
endfunction

function! wplus#lsp#rpc#send_on_server(key, ft, method, params, ...) abort
    let l:__st_active_root_keys = wplus#lsp#state#get('active_root_keys')
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !has_key(l:__st_root_servers, a:key) | return 0 | endif
    let l:had_active = has_key(l:__st_servers, a:ft)
    let l:old_server = get(l:__st_servers, a:ft, {})
    let l:old_key = get(l:__st_active_root_keys, a:ft, '')
    let l:old_callback_key = wplus#lsp#state#get('callback_server_key')
    let l:old_callback_ft = wplus#lsp#state#get('callback_server_ft')
    let l:__st_servers[a:ft] = l:__st_root_servers[a:key]
    let l:__st_active_root_keys[a:ft] = a:key
    call wplus#lsp#state#set('callback_server_key', a:key)
    call wplus#lsp#state#set('callback_server_ft', a:ft)
    try
        return call(function('wplus#lsp#rpc#send'), [a:ft, a:method, a:params] + a:000)
    finally
        if has_key(l:__st_root_servers, a:key) && has_key(l:__st_servers, a:ft)
            let l:__st_root_servers[a:key] = l:__st_servers[a:ft]
        endif
        if l:had_active
            let l:__st_servers[a:ft] = l:old_server
        elseif has_key(l:__st_servers, a:ft)
            call remove(l:__st_servers, a:ft)
        endif
        if empty(l:old_key)
            if has_key(l:__st_active_root_keys, a:ft) | call remove(l:__st_active_root_keys, a:ft) | endif
        else
            let l:__st_active_root_keys[a:ft] = l:old_key
        endif
        call wplus#lsp#state#set('callback_server_key', l:old_callback_key)
        call wplus#lsp#state#set('callback_server_ft', l:old_callback_ft)
    endtry
endfunction

function! wplus#lsp#rpc#on_stdout(ft, key, channel, msg) abort
    let l:__st_active_root_keys = wplus#lsp#state#get('active_root_keys')
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !has_key(l:__st_root_servers, a:key) | return | endif
    let l:had_active = has_key(l:__st_servers, a:ft)
    let l:old_server = get(l:__st_servers, a:ft, {})
    let l:old_key = get(l:__st_active_root_keys, a:ft, '')
    let l:old_callback_key = wplus#lsp#state#get('callback_server_key')
    let l:old_callback_ft = wplus#lsp#state#get('callback_server_ft')
    let l:__st_servers[a:ft] = l:__st_root_servers[a:key]
    let l:__st_active_root_keys[a:ft] = a:key
    call wplus#lsp#state#set('callback_server_key', a:key)
    call wplus#lsp#state#set('callback_server_ft', a:ft)
    try
        call wplus#lsp#rpc#process_stdout(a:ft, a:msg)
    catch
        call wplus#util#log_exception('lsp', 'stdout dispatch failed', v:exception)
    finally
        if has_key(l:__st_root_servers, a:key) && has_key(l:__st_servers, a:ft)
            let l:__st_root_servers[a:key] = l:__st_servers[a:ft]
        endif
        if l:had_active
            let l:__st_servers[a:ft] = l:old_server
        elseif has_key(l:__st_servers, a:ft)
            call remove(l:__st_servers, a:ft)
        endif
        if empty(l:old_key)
            if has_key(l:__st_active_root_keys, a:ft) | call remove(l:__st_active_root_keys, a:ft) | endif
        else
            let l:__st_active_root_keys[a:ft] = l:old_key
        endif
        call wplus#lsp#state#set('callback_server_key', l:old_callback_key)
        call wplus#lsp#state#set('callback_server_ft', l:old_callback_ft)
    endtry
endfunction

function! wplus#lsp#rpc#process_stdout(ft, msg) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !has_key(l:__st_servers, a:ft) | return | endif
    let l:s = l:__st_servers[a:ft]
    let l:s.buffer .= a:msg
    while 1
        let l:idx = stridx(l:s.buffer, 'Content-Length: ')
        if l:idx == -1 | break | endif
        if l:idx > 0
            let l:s.buffer = strpart(l:s.buffer, l:idx)
            let l:idx = 0
        endif
        let l:end = stridx(l:s.buffer, "\r\n\r\n")
        if l:end == -1 | break | endif
        let l:len_str = strpart(l:s.buffer, len(wplus#lsp#state#get('CONTENT_LENGTH_PREFIX')), l:end - len(wplus#lsp#state#get('CONTENT_LENGTH_PREFIX')))
        let l:len = str2nr(l:len_str)
        if l:len <= 0
            let l:s.buffer = strpart(l:s.buffer, l:end + 4)
            continue
        endif
        if strlen(l:s.buffer) < l:end + 4 + l:len | break | endif
        let l:body = strpart(l:s.buffer, l:end + 4, l:len)
        let l:s.buffer = strpart(l:s.buffer, l:end + 4 + l:len)
        call wplus#lsp#rpc#handle_message(a:ft, l:body)
    endwhile
endfunction

function! wplus#lsp#rpc#handle_message(ft, body) abort
    call wplus#lsp#rpc#log(a:ft, 'RECV', wplus#log#payload()
                \ ? a:body
                \ : printf('%d bytes', strlen(a:body)))
    try
        let l:resp = json_decode(a:body)
    catch
        call wplus#lsp#rpc#log(a:ft, 'JSON_ERR', wplus#log#payload()
                    \ ? a:body
                    \ : printf('malformed JSON (%d bytes)', strlen(a:body)))
        return
    endtry
    if type(l:resp) != v:t_dict | return | endif
    call wplus#lsp#rpc#handle_response(a:ft, l:resp)
endfunction

function! wplus#lsp#rpc#handle_notification(ft, resp) abort
    if get(a:resp, 'method', '') ==# 'textDocument/publishDiagnostics'
        call wplus#lsp#diagnostics#update_diagnostics(a:ft, a:resp.params)
    endif
endfunction

function! wplus#lsp#rpc#request_is_current(req, method) abort
    if a:method !~# '\m^textDocument/' | return 1 | endif
    if type(a:req) != v:t_dict | return 1 | endif
    let l:buf = get(a:req, 'bufnr', -1)
    let l:uri = get(a:req, 'uri', '')
    if l:buf <= 0 || !bufloaded(l:buf) || empty(l:uri)
        return 0
    endif
    if wplus#lsp#protocol#get_buf_uri(l:buf) !=# l:uri || getbufvar(l:buf, 'changedtick', -1) != get(a:req, 'changedtick', -2)
        return 0
    endif
    if get(a:req, 'is_user', 0) && a:method =~# '\m^textDocument/\%(hover\|completion\|signatureHelp\|definition\|references\)$'
        return bufnr('%') == l:buf && line('.') == get(a:req, 'lnum', -1) && col('.') == get(a:req, 'col', -1)
    endif
    return 1
endfunction

function! wplus#lsp#rpc#handle_request_result(ft, method, result, ...) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:__st_symbol_cache = wplus#lsp#state#get('symbol_cache')
    let l:req = a:0 ? a:1 : {}
    let l:req_uri = type(l:req) == v:t_dict ? get(l:req, 'uri', '') : ''
    if a:method ==# 'initialize'
        let l:__st_servers[a:ft].caps = type(a:result) == v:t_dict ? get(a:result, 'capabilities', {}) : {}
        let l:__st_servers[a:ft].initialized = 1
        call wplus#lsp#rpc#send(a:ft, 'initialized', {}, 1)
        let l:py = get(l:__st_servers[a:ft], 'python_path', '')
        if a:ft ==# 'python' && !empty(l:py)
            call wplus#lsp#rpc#send(a:ft, 'workspace/didChangeConfiguration', {'settings': {'python': {'pythonPath': l:py}}}, 1)
        endif
        let l:init_buf = get(l:req, 'bufnr', bufnr('%'))
        call wplus#lsp#server#did_open(a:ft, l:init_buf)
        let l:key = get(l:__st_servers[a:ft], 'key', '')
        if !empty(l:key)
            for l:binfo in getbufinfo({'bufloaded': 1})
                if l:binfo.bufnr != l:init_buf && getbufvar(l:binfo.bufnr, 'wplus_lsp_server_key', '') ==# l:key
                    call wplus#lsp#server#did_open(a:ft, l:binfo.bufnr)
                endif
            endfor
        endif
        silent! redrawstatus
    elseif a:method ==# 'textDocument/definition'
        if get(l:req, 'tag', '') ==# 'peek'
            call wplus#lsp#navigation#peek_definition(a:result)
        else
            call wplus#lsp#navigation#goto_location(a:result)
        endif
    elseif a:method ==# 'textDocument/typeDefinition' || a:method ==# 'textDocument/implementation'
        call wplus#lsp#navigation#goto_location(a:result)
    elseif a:method ==# 'textDocument/hover'
        let l:server = get(get(l:__st_servers, a:ft, {}), 'name', '')
        call wplus#lsp#hover#show_hover(a:result, get(l:req, 'tag', '') ==# 'auto_hover', l:server)
    elseif a:method ==# 'textDocument/references'
        call wplus#lsp#navigation#show_references(a:result)
    elseif a:method ==# 'textDocument/completion'
        call wplus#lsp#completion#show_completion(a:result, l:req)
    elseif a:method ==# 'textDocument/rename'
        call wplus#lsp#edits#preview_rename(a:result)
    elseif a:method ==# 'textDocument/prepareRename'
        call wplus#lsp#edits#on_prepare_rename(a:ft, a:result, l:req)
    elseif a:method ==# 'textDocument/codeAction'
        if get(l:req, 'tag', '') ==# 'organize_imports'
            call wplus#lsp#edits#execute_organize_imports(a:ft, a:result)
        else
            call wplus#lsp#edits#show_code_actions(a:ft, a:result)
        endif
    elseif a:method ==# 'textDocument/signatureHelp'
        call wplus#lsp#completion#show_signature_help(a:result, l:req)
    elseif a:method ==# 'textDocument/inlayHint'
        call wplus#lsp#diagnostics#show_inlay_hints(a:result, l:req)
    elseif a:method ==# 'textDocument/formatting'
        if !empty(a:result) && !empty(l:req_uri)
            let l:buf = get(l:req, 'bufnr', -1)
            if l:buf > 0 && bufloaded(l:buf) && getbufvar(l:buf, 'changedtick', -1) == get(l:req, 'changedtick', -2)
                call wplus#lsp#edits#apply_text_edits(wplus#lsp#protocol#decode_uri_path(l:req_uri), a:result)
            elseif get(l:req, 'is_user', 0)
                call wplus#util#warn_msg('lsp', 'format result discarded: buffer changed or unloaded')
            endif
        endif
    elseif a:method ==# 'textDocument/documentSymbol'
        let l:uri = !empty(l:req_uri) ? l:req_uri : wplus#lsp#protocol#get_buf_uri(bufnr('%'))
        if !empty(l:uri)
            let l:__st_symbol_cache[l:uri] = type(a:result) == v:t_list ? a:result : []
            try
                doautocmd User WplusLspSymbolsUpdate
            catch
                call wplus#log#log('debug', 'lsp', 'WplusLspSymbolsUpdate autocmd failed: ' . v:exception)
            endtry
            redrawstatus
            if wplus#lsp#state#get('pending_doc_symbols_buf') == bufnr('%')
                call wplus#lsp#state#set('pending_doc_symbols_buf', -1)
                if empty(l:__st_symbol_cache[l:uri])
                    call wplus#util#info_msg('lsp', 'No document symbols found')
                else
                    call wplus#lsp#navigation#doc_symbols()
                endif
            endif
        endif
    elseif a:method ==# 'textDocument/foldingRange'
        let l:fold_buf = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
        if type(a:result) == v:t_list && !empty(a:result) && l:fold_buf > 0 && bufloaded(l:fold_buf)
            call setbufvar(l:fold_buf, 'wplus_lsp_fold_ranges', a:result)
            if l:fold_buf == bufnr('%')
                try
                    doautocmd User WplusLspFoldsUpdate
                catch
                    call wplus#log#log('debug', 'lsp', 'WplusLspFoldsUpdate autocmd failed: ' . v:exception)
                endtry
            elseif exists('*wplus#fold#on_lsp_ranges')
                call wplus#fold#on_lsp_ranges(l:fold_buf, a:result)
            endif
        endif
    elseif a:method ==# 'textDocument/documentHighlight'
        call wplus#lsp#diagnostics#show_document_highlights(a:result, l:req)
    elseif a:method ==# 'workspace/symbol'
        call wplus#lsp#navigation#show_workspace_symbols(a:result)
    elseif a:method ==# 'textDocument/semanticTokens/full'
        call wplus#lsp#diagnostics#show_semantic_tokens(a:result, l:req)
    elseif a:method ==# 'textDocument/documentLink'
        call wplus#lsp#navigation#store_document_links(a:result, l:req)
    elseif a:method ==# 'textDocument/prepareCallHierarchy'
        call wplus#lsp#navigation#on_prepare_call_hierarchy(a:ft, get(l:req, 'tag', 'incoming'), a:result)
    elseif a:method ==# 'callHierarchy/incomingCalls'
        call wplus#lsp#navigation#show_call_hierarchy(a:result, 'incoming')
    elseif a:method ==# 'callHierarchy/outgoingCalls'
        call wplus#lsp#navigation#show_call_hierarchy(a:result, 'outgoing')
    endif
endfunction

function! wplus#lsp#rpc#send_response(ft, id, result) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !has_key(l:__st_servers, a:ft) | return | endif
    let l:s = l:__st_servers[a:ft]
    if !wplus#lsp#config#job_running(l:s.job) | return | endif
    let l:resp = {'jsonrpc': '2.0', 'id': a:id, 'result': a:result}
    let l:payload = json_encode(l:resp)
    let l:msg = 'Content-Length: ' . strlen(l:payload) . "\r\n\r\n" . l:payload
    call wplus#lsp#rpc#log(a:ft, 'SEND_RESP', wplus#log#payload()
                \ ? l:payload
                \ : printf('%d bytes', strlen(l:payload)))
    try
        call ch_sendraw(l:s.channel, l:msg)
    catch
        call wplus#lsp#rpc#log(a:ft, 'SEND_RESP_ERR', v:exception)
    endtry
endfunction

function! wplus#lsp#rpc#handle_server_request(ft, req) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:id = a:req.id
    let l:method = get(a:req, 'method', '')
    let l:params = get(a:req, 'params', {})
    if l:method ==# 'workspace/configuration'
        let l:py = has_key(l:__st_servers, a:ft) ? get(l:__st_servers[a:ft], 'python_path', '') : ''
        let l:res = wplus#lsp#config#workspace_configuration_items(a:ft, l:py, type(l:params) == v:t_dict ? get(l:params, 'items', []) : [])
        call wplus#lsp#rpc#send_response(a:ft, l:id, l:res)
    else
        call wplus#lsp#rpc#send_response(a:ft, l:id, v:null)
    endif
endfunction

function! wplus#lsp#rpc#handle_response(ft, resp) abort
    let l:__st_def_cache = wplus#lsp#state#get('def_cache')
    let l:__st_ref_cache = wplus#lsp#state#get('ref_cache')
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !has_key(a:resp, 'id')
        call wplus#lsp#rpc#handle_notification(a:ft, a:resp)
        return
    endif
    if has_key(a:resp, 'method') && !has_key(a:resp, 'result') && !has_key(a:resp, 'error')
        let l:pending = has_key(l:__st_servers, a:ft) ? get(l:__st_servers[a:ft].requests, a:resp.id, {}) : {}
        if empty(l:pending) || (type(l:pending) == v:t_dict ? get(l:pending, 'method', '') : l:pending) !=# a:resp.method
            call wplus#lsp#rpc#handle_server_request(a:ft, a:resp)
            return
        endif
    endif
    let l:id = a:resp.id
    if !has_key(l:__st_servers, a:ft) | return | endif
    let l:req_info = get(l:__st_servers[a:ft].requests, l:id, {})
    if empty(l:req_info) | return | endif
    unlet l:__st_servers[a:ft].requests[l:id]

    let l:method = type(l:req_info) == v:t_dict ? get(l:req_info, 'method', '') : l:req_info
    let l:is_user = type(l:req_info) == v:t_dict ? get(l:req_info, 'is_user', 0) : 0

    if has_key(a:resp, 'error')
        let l:err_msg = type(a:resp.error) == v:t_dict ? get(a:resp.error, 'message', string(a:resp.error)) : string(a:resp.error)
        call wplus#lsp#rpc#log(a:ft, 'ERROR_RESP', l:err_msg)
        if l:is_user
            call wplus#util#warn_msg('lsp', 'LSP error (' . l:method . '): ' . l:err_msg)
        endif
        return
    endif

    if !wplus#lsp#rpc#request_is_current(l:req_info, l:method)
        if l:is_user
            call wplus#util#warn_msg('lsp', 'stale response discarded: ' . l:method)
        endif
        return
    endif

    let l:result = get(a:resp, 'result', {})

    if (l:method ==# 'textDocument/definition' || l:method ==# 'textDocument/references') && !empty(l:result)
        let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
        if !empty(l:uri)
            let l:cache = l:method ==# 'textDocument/definition' ? l:__st_def_cache : l:__st_ref_cache
            call wplus#lsp#protocol#store_cache(l:cache, l:uri, line('.') - 1, col('.') - 1, l:result)
        endif
    endif

    call wplus#lsp#rpc#handle_request_result(a:ft, l:method, l:result, l:req_info)
endfunction
