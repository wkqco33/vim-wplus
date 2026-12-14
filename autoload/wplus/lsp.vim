" wplus/lsp.vim — built-in Language Server Protocol client
" Requires: Vim 9.1+ with +job +channel +json +popupwin +signs

if exists('g:autoloaded_wplus_lsp') | finish | endif
let g:autoloaded_wplus_lsp = 1

let s:servers   = {} " active alias: ft -> server instance for current buffer
let s:root_servers = {} " (ft, root) key -> persistent server instance
let s:active_root_keys = {} " ft -> active root-server key
let s:callback_server_key = ''
let s:callback_server_ft = ''
let s:diag_timers = {} " uri -> timer_id
let s:auto_hover_timer = -1
let s:auto_hover_popup = 0
let s:hover_winid = -1
let s:hover_focused = 0
let s:hover_lines = []
let s:hover_translation = {}
let s:sig_winid   = -1
let s:def_cache   = {} " uri:line:col -> {result, timestamp} (with TTL)
let s:ref_cache   = {} " uri:line:col -> {result, timestamp} (with TTL)
let s:symbol_cache = {} " uri -> symbols
let s:pending_doc_symbols_buf = -1
let s:warned_caps = {} " ft:method -> 1
let s:server_crashes = {} " key -> {count, window_start, blocked_until}

let g:wplus_lsp_log_enabled     = get(g:, 'wplus_lsp_log_enabled',     0)
let g:wplus_lsp_signcolumn      = get(g:, 'wplus_lsp_signcolumn',      'yes')
let g:wplus_lsp_cache_ttl       = get(g:, 'wplus_lsp_cache_ttl',       300)
let g:wplus_lsp_sig_delay       = get(g:, 'wplus_lsp_sig_delay',       100)
let g:wplus_lsp_change_delay    = get(g:, 'wplus_lsp_change_delay',    800)
let g:wplus_lsp_diag_delay      = get(g:, 'wplus_lsp_diag_delay',      300)
let g:wplus_lsp_request_timeout = get(g:, 'wplus_lsp_request_timeout', 10)
let g:wplus_lsp_definition_split = get(g:, 'wplus_lsp_definition_split', 0)
let g:wplus_lsp_native_keymaps = get(g:, 'wplus_lsp_native_keymaps', 0)
let g:wplus_lsp_auto_complete   = get(g:, 'wplus_lsp_auto_complete',   1)
let g:wplus_lsp_auto_hover      = get(g:, 'wplus_lsp_auto_hover',      1)
let g:wplus_lsp_hover_delay     = get(g:, 'wplus_lsp_hover_delay',     1000)
let g:wplus_lsp_hover_translate = get(g:, 'wplus_lsp_hover_translate', 0)
let g:wplus_lsp_complete_delay  = get(g:, 'wplus_lsp_complete_delay',  300)
let g:wplus_lsp_virtual_diag    = get(g:, 'wplus_lsp_virtual_diag',    1)
" Show identifier completion after a short token, while still relying on
" server triggerCharacters for punctuation-driven member completion.
let g:wplus_lsp_complete_min_chars = get(g:, 'wplus_lsp_complete_min_chars', 2)
let g:wplus_python_venv            = get(g:, 'wplus_python_venv',            '')
let s:default_lsp_servers = {
    \ 'go': ['gopls'],
    \ 'c': ['clangd'],
    \ 'cpp': ['clangd'],
    \ 'python': ['pyright-langserver', '--stdio'],
    \ 'dart': ['dart', 'language-server', '--protocol=lsp'],
    \ 'rust': ['rust-analyzer'],
    \ 'typescript': ['typescript-language-server', '--stdio'],
    \ 'javascript': ['typescript-language-server', '--stdio'],
    \ 'typescriptreact': ['typescript-language-server', '--stdio'],
    \ 'javascriptreact': ['typescript-language-server', '--stdio'],
    \ 'html': ['vscode-html-language-server', '--stdio'],
    \ 'css': ['vscode-css-language-server', '--stdio'],
    \ 'json': ['vscode-json-language-server', '--stdio'],
    \ 'yaml': ['yaml-language-server', '--stdio'],
    \ 'sh': ['bash-language-server', 'start'],
    \ 'bash': ['bash-language-server', 'start'],
    \ 'lua': ['lua-language-server'],
    \ 'markdown': ['marksman', 'server'],
    \ 'cs': [
    \   {'cmd': ['csharp-ls']},
    \   {'cmd': ['omnisharp', '--languageserver']},
    \   {'cmd': ['OmniSharp', '--languageserver']},
    \ ],
    \ }
let s:user_lsp_servers = get(g:, 'wplus_lsp_servers', {})
let g:wplus_lsp_servers = extend(
    \ deepcopy(s:default_lsp_servers),
    \ type(s:user_lsp_servers) == v:t_dict ? s:user_lsp_servers : {})
let s:language_id_map = {
    \ 'cs': 'csharp',
    \ }

function! s:language_id(ft) abort
    return get(s:language_id_map, a:ft, a:ft)
endfunction
let s:CONTENT_LENGTH_PREFIX     = 'Content-Length: '
let s:timeout_timer             = -1
let s:auto_complete_timer       = -1
let s:semantic_prop_types       = {}
let s:token_type_hl = {
    \ 0: 'Identifier', 1: 'Type', 2: 'Type', 3: 'Type', 4: 'Type', 5: 'Type',
    \ 6: 'Identifier', 7: 'Identifier', 8: 'Identifier', 9: 'Identifier',
    \ 10: 'Constant', 11: 'Function', 12: 'Function', 13: 'Function',
    \ 14: 'PreProc', 15: 'Statement', 16: 'Special', 17: 'Comment',
    \ 18: 'String', 19: 'Number', 20: 'String', 21: 'Operator', 22: 'PreProc',
    \ }

function! s:log(ft, type, msg) abort
    if !g:wplus_lsp_log_enabled && !get(g:, 'wplus_lsp_debug', 0) | return | endif
    let l:log_file = getcwd() . '/lsp.log'
    let l:line = printf('[%s][%s][%s] %s', strftime('%H:%M:%S'), a:ft, a:type, a:msg)
    call writefile([l:line], l:log_file, 'a')
endfunction

function! s:encode_uri_path(path) abort
    let l:out = ''
    for l:char in split(a:path, '\zs')
        let l:cp = char2nr(l:char)
        if (l:cp >= 48 && l:cp <= 57) || (l:cp >= 65 && l:cp <= 90)
                    \ || (l:cp >= 97 && l:cp <= 122) || index(['-', '.', '_', '~', '/', ':'], l:char) >= 0
            let l:out .= l:char
        else
            if l:cp < 128
                let l:bytes = [l:cp]
            elseif l:cp < 2048
                let l:bytes = [192 + float2nr(l:cp / 64), 128 + (l:cp % 64)]
            elseif l:cp < 65536
                let l:bytes = [224 + float2nr(l:cp / 4096), 128 + (float2nr(l:cp / 64) % 64), 128 + (l:cp % 64)]
            else
                let l:bytes = [240 + float2nr(l:cp / 262144), 128 + (float2nr(l:cp / 4096) % 64), 128 + (float2nr(l:cp / 64) % 64), 128 + (l:cp % 64)]
            endif
            for l:byte in l:bytes
                let l:out .= printf('%%%02X', l:byte)
            endfor
        endif
    endfor
    return l:out
endfunction

function! s:decode_uri_bytes(encoded) abort
    let l:bytes = []
    let l:i = 0
    while l:i < strlen(a:encoded)
        if strpart(a:encoded, l:i, 1) ==# '%'
            call add(l:bytes, str2nr(strpart(a:encoded, l:i + 1, 2), 16))
            let l:i += 3
        else
            let l:i += 1
        endif
    endwhile

    let l:out = ''
    let l:i = 0
    while l:i < len(l:bytes)
        let l:b0 = l:bytes[l:i]
        if l:b0 < 128
            let l:cp = l:b0
            let l:i += 1
        elseif l:b0 >= 194 && l:b0 < 224 && l:i + 1 < len(l:bytes)
            let l:cp = (l:b0 - 192) * 64 + (l:bytes[l:i + 1] - 128)
            let l:i += 2
        elseif l:b0 >= 224 && l:b0 < 240 && l:i + 2 < len(l:bytes)
            let l:cp = (l:b0 - 224) * 4096 + (l:bytes[l:i + 1] - 128) * 64 + (l:bytes[l:i + 2] - 128)
            let l:i += 3
        elseif l:b0 >= 240 && l:b0 < 245 && l:i + 3 < len(l:bytes)
            let l:cp = (l:b0 - 240) * 262144 + (l:bytes[l:i + 1] - 128) * 4096 + (l:bytes[l:i + 2] - 128) * 64 + (l:bytes[l:i + 3] - 128)
            let l:i += 4
        else
            let l:cp = l:b0
            let l:i += 1
        endif
        let l:out .= nr2char(l:cp)
    endwhile
    return l:out
endfunction

function! s:get_uri(path) abort
    let l:p = fnamemodify(a:path, ':p')
    if has('win32')
        let l:p = substitute(l:p, '\\', '/', 'g')
        if l:p !~# '^/' | let l:p = '/' . l:p | endif
    endif
    return 'file://' . s:encode_uri_path(l:p)
endfunction

function! s:get_buf_uri(buf) abort
    let l:path = bufname(a:buf)
    return empty(l:path) ? '' : s:get_uri(l:path)
endfunction

function! s:decode_uri_path(uri) abort
    let l:path = substitute(a:uri, '^file://', '', '')
    " Decode runs of percent-encoded UTF-8 bytes (%20 -> space, etc.).
    let l:path = substitute(l:path, '\%(%\x\x\)\+', '\=s:decode_uri_bytes(submatch(0))', 'g')
    if has('win32')
        if l:path =~# '\m^/[a-zA-Z]:'
            let l:path = l:path[1:]
        endif
        let l:path = substitute(l:path, '/', '\\', 'g')
    endif
    return l:path
endfunction

function! s:supports(ft, method, ...) abort
    let l:silent = a:0 > 0 ? a:1 : 0
    let l:s = a:0 > 1 ? a:2 : get(s:servers, a:ft, {})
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
            if !l:silent && !has_key(s:warned_caps, l:wkey)
                let s:warned_caps[l:wkey] = 1
                call wplus#util#warn_msg('lsp', 'LSP server for ' . a:ft . ' does not support ' . a:method)
            endif
            return 0
        endif
    endif

    return 1
endfunction

function! s:did_open(ft, ...) abort
    let l:buf = a:0 ? a:1 : bufnr('%')
    if getbufvar(l:buf, 'wplus_largefile', 0) | return | endif
    let l:uri = s:get_buf_uri(l:buf)
    if empty(l:uri) || !has_key(s:servers, a:ft) | return | endif
    let l:server = s:servers[a:ft]
    let l:key = get(l:server, 'key', get(s:active_root_keys, a:ft, ''))
    call setbufvar(l:buf, 'wplus_lsp_server_key', l:key)
    call setbufvar(l:buf, 'wplus_lsp_uri', l:uri)
    if has_key(get(l:server, 'opened_uris', {}), l:uri) | return | endif

    let l:lines = getbufline(l:buf, 1, '$')
    if empty(l:lines) | let l:lines = [''] | endif
    call setbufvar(l:buf, 'wplus_lsp_version', 1)
    call setbufvar(l:buf, 'wplus_lsp_prev_lines', l:lines)
    let l:server.opened_uris[l:uri] = 1
    let l:language = s:language_id(getbufvar(l:buf, '&filetype'))
    let l:params = {'textDocument': {'uri': l:uri, 'languageId': l:language, 'version': 1, 'text': join(l:lines, "\n") . "\n"}}
    call s:send(a:ft, 'textDocument/didOpen', l:params, 1)
    if l:buf == bufnr('%')
        call wplus#lsp#request_inlay_hints()
        call wplus#lsp#request_semantic_tokens()
        call wplus#lsp#request_document_links()
    endif
endfunction

function! s:did_close(bufnr) abort
    let l:timer = getbufvar(a:bufnr, 'wplus_lsp_change_timer', -1)
    if l:timer != -1
        silent! call timer_stop(l:timer)
        call setbufvar(a:bufnr, 'wplus_lsp_change_timer', -1)
    endif
    let l:uri = getbufvar(a:bufnr, 'wplus_lsp_uri', '')
    let l:ft  = getbufvar(a:bufnr, '&filetype', '')
    let l:key = getbufvar(a:bufnr, 'wplus_lsp_server_key', '')
    if !empty(l:uri) && !empty(l:ft) && has_key(s:root_servers, l:key)
        call s:send_on_server(l:key, l:ft, 'textDocument/didClose', {'textDocument': {'uri': l:uri}}, 1)
        if has_key(s:root_servers[l:key].opened_uris, l:uri)
            call remove(s:root_servers[l:key].opened_uris, l:uri)
        endif
        call setbufvar(a:bufnr, 'wplus_lsp_server_key', '')
    endif
endfunction

function! s:did_change(ft, buf) abort
    if !has_key(s:servers, a:ft) || getbufvar(a:buf, 'wplus_largefile', 0) | return | endif
    let l:timer = getbufvar(a:buf, 'wplus_lsp_change_timer', -1)
    if l:timer != -1 | silent! call timer_stop(l:timer) | endif
    let l:new_timer = timer_start(g:wplus_lsp_change_delay, {-> s:do_did_change(a:ft, a:buf)})
    call setbufvar(a:buf, 'wplus_lsp_change_timer', l:new_timer)
endfunction

" Compute the minimal changed range between two line lists for LSP incremental
" (range-based) didChange. Returns a dict {start, end, text, rangeLength} with
" 0-based LSP line numbers, or {} when the documents are identical.
"
"   start       first differing line (0-based)
"   end         exclusive end line in the OLD document (0-based)
"   text        replacement for old_lines[start:end] (with trailing newline)
"   rangeLength character length of the replaced old text (incl. newlines)
"
" The range always refers to the OLD document per the LSP spec, so a pure
" insertion or append yields a zero-width range (start == end).
function! s:compute_change_range(old_lines, new_lines) abort
    let l:old_len = len(a:old_lines)
    let l:new_len = len(a:new_lines)
    let l:common = min([l:old_len, l:new_len])

    " First differing line (0-based).
    let l:start = 0
    while l:start < l:common && a:old_lines[l:start] ==# a:new_lines[l:start]
        let l:start += 1
    endwhile

    " Last differing line, walking back from the end (exclusive).
    let l:old_end = l:old_len
    let l:new_end = l:new_len
    while l:old_end > l:start && l:new_end > l:start
        if a:old_lines[l:old_end - 1] ==# a:new_lines[l:new_end - 1]
            let l:old_end -= 1
            let l:new_end -= 1
        else
            break
        endif
    endwhile

    if l:start == l:old_end && l:start == l:new_end
        return {}
    endif

    " Range end is in the OLD document.
    let l:end = l:old_end

    let l:text = ''
    if l:new_end > l:start
        let l:text = join(a:new_lines[l:start : l:new_end - 1], "\n") . "\n"
    endif

    let l:rangeLength = 0
    for l:i in range(l:start, l:old_end - 1)
        let l:rangeLength += s:utf16_len(a:old_lines[l:i]) + 1
    endfor

    return {'start': l:start, 'end': l:end, 'text': l:text, 'rangeLength': l:rangeLength}
endfunction

function! s:do_did_change(ft, buf) abort
    call setbufvar(a:buf, 'wplus_lsp_change_timer', -1)
    if !bufloaded(a:buf) || getbufvar(a:buf, 'wplus_largefile', 0) | return | endif
    let l:uri = s:get_buf_uri(a:buf)
    if empty(l:uri) | return | endif
    let l:ver = getbufvar(a:buf, 'wplus_lsp_version', 1) + 1
    call setbufvar(a:buf, 'wplus_lsp_version', l:ver)

    let l:new_lines = getbufline(a:buf, 1, '$')
    let l:prev_lines = getbufvar(a:buf, 'wplus_lsp_prev_lines', [])
    let l:change = s:compute_change_range(l:prev_lines, l:new_lines)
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
    if has_key(s:root_servers, l:key)
        call s:send_on_server(l:key, a:ft, 'textDocument/didChange', l:params, 1)
    endif
endfunction

function! wplus#lsp#flush_changes(...) abort
    let l:buf = a:0 > 0 ? a:1 : bufnr('%')
    let l:timer = getbufvar(l:buf, 'wplus_lsp_change_timer', -1)
    if l:timer != -1
        silent! call timer_stop(l:timer)
        call setbufvar(l:buf, 'wplus_lsp_change_timer', -1)
        let l:ft = getbufvar(l:buf, '&filetype', '')
        if !empty(l:ft) && has_key(s:servers, l:ft)
            call s:do_did_change(l:ft, l:buf)
        endif
    endif
endfunction

function! s:did_save(ft) abort
    if !has_key(s:servers, a:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call s:send(a:ft, 'textDocument/didSave', {'textDocument': {'uri': l:uri}}, 1)
    call wplus#lsp#request_inlay_hints()
    call wplus#lsp#request_semantic_tokens()
    call wplus#lsp#request_document_links()
endfunction

function! s:job_running(job) abort
    return type(a:job) == v:t_job && job_status(a:job) ==# 'run'
endfunction

function! s:project_root() abort
    let l:root = exists('*wplus#root#find_root') ? wplus#root#find_root() : ''
    return empty(l:root) ? getcwd() : resolve(fnamemodify(l:root, ':p'))
endfunction

" Resolve the server command list for a filetype at a given project root.
" Supports three shapes for g:wplus_lsp_servers[ft]:
"   ['cmd', ...]                          plain command list
"   {'cmd': [...], 'root': '/proj'}       dict, optionally scoped to a root
"   [{'root': '/a', 'cmd': [...]}, ...]   list of dicts; first matching root
"                                          (or first without a root) wins
" Returns [] when nothing applies to the current root.
function! s:server_key(ft, root) abort
    return a:ft . "\n" . a:root
endfunction

let s:status_override = {}

function! wplus#lsp#_test_set_status_override(dict) abort
    let s:status_override = copy(a:dict)
endfunction

function! wplus#lsp#status() abort
    if !empty(s:status_override)
        return copy(s:status_override)
    endif
    if !get(g:, 'wplus_lsp_enabled', 1)
        return {'state': 'disabled', 'server': ''}
    endif
    let l:ft = &filetype
    let l:root = s:project_root()
    let l:cmd = s:resolve_server_config(l:ft, l:root)
    let l:name = !empty(l:cmd) ? fnamemodify(l:cmd[0], ':t') : ''
    let l:server = get(s:root_servers, s:server_key(l:ft, l:root), {})
    if empty(l:server) || !s:job_running(l:server.job)
        return {'state': 'inactive', 'server': l:name}
    endif
    if !get(l:server, 'initialized', 0)
        return {'state': 'starting', 'server': l:name}
    endif
    return {'state': 'active', 'server': empty(l:name) ? l:ft : l:name}
endfunction

function! wplus#lsp#server_summary() abort
    let l:out = []
    for l:key in sort(keys(s:root_servers))
        let l:srv = s:root_servers[l:key]
        call add(l:out, {
            \ 'key': l:key,
            \ 'running': s:job_running(get(l:srv, 'job', v:null)),
            \ 'initialized': get(l:srv, 'initialized', 0),
            \ })
    endfor
    return l:out
endfunction

function! wplus#lsp#action_unavailable(method) abort
    let l:server = get(s:root_servers, s:server_key(&filetype, s:project_root()), {})
    if empty(l:server) || !s:job_running(l:server.job)
        return 'LSP connection required'
    endif
    if empty(s:get_buf_uri(bufnr('%')))
        return 'File required'
    endif
    if !get(l:server, 'initialized', 0)
        return 'LSP server is starting'
    endif
    return s:supports(&filetype, a:method, 1, l:server) ? '' : 'LSP action unsupported'
endfunction

function! s:activate_server(ft) abort
    let l:key = s:server_key(a:ft, s:project_root())
    if has_key(s:root_servers, l:key) && s:job_running(s:root_servers[l:key].job)
        let s:servers[a:ft] = s:root_servers[l:key]
        let s:active_root_keys[a:ft] = l:key
        call setbufvar(bufnr('%'), 'wplus_lsp_server_key', l:key)
        return 1
    endif
    if has_key(s:servers, a:ft) | call remove(s:servers, a:ft) | endif
    if has_key(s:active_root_keys, a:ft) | call remove(s:active_root_keys, a:ft) | endif
    return 0
endfunction

function! s:resolve_server_config(ft, root) abort
    let l:configured = get(g:wplus_lsp_servers, a:ft, [])
    if type(l:configured) == v:t_dict
        let l:root = get(l:configured, 'root', '')
        if !empty(l:root) && l:root !=# a:root
            return []
        endif
        return get(l:configured, 'cmd', [])
    elseif type(l:configured) == v:t_list
        " A plain command list (all strings) is returned as-is.
        if !empty(l:configured) && type(l:configured[0]) != v:t_dict
            return l:configured
        endif
        let l:fallback = []
        for l:cand in l:configured
            if type(l:cand) == v:t_dict
                let l:root = get(l:cand, 'root', '')
                if empty(l:root) || l:root ==# a:root
                    let l:cmd = get(l:cand, 'cmd', [])
                    if empty(l:fallback)
                        let l:fallback = l:cmd
                    endif
                    if type(l:cmd) == v:t_list && !empty(l:cmd) && executable(l:cmd[0])
                        return l:cmd
                    endif
                endif
            endif
        endfor
        return l:fallback
    endif
    return l:configured
endfunction

function! s:venv_python_bin(venv) abort
    if empty(a:venv) | return '' | endif
    let l:cands = has('win32')
        \ ? [a:venv . '/Scripts/python.exe', a:venv . '/Scripts/python']
        \ : [a:venv . '/bin/python', a:venv . '/bin/python3']
    for l:cand in l:cands
        if executable(l:cand) || filereadable(l:cand)
            return l:cand
        endif
    endfor
    return ''
endfunction

function! s:find_python_venv(root) abort
    let l:explicit = expand(get(g:, 'wplus_python_venv', ''))
    if !empty(l:explicit) && !empty(s:venv_python_bin(l:explicit))
        return l:explicit
    endif
    if !empty($VIRTUAL_ENV) && !empty(s:venv_python_bin($VIRTUAL_ENV))
        return $VIRTUAL_ENV
    endif
    if !empty($CONDA_PREFIX) && !empty(s:venv_python_bin($CONDA_PREFIX))
        return $CONDA_PREFIX
    endif
    if !empty(a:root)
        for l:name in ['.venv', 'venv', '.env', 'env']
            let l:cand = a:root . '/' . l:name
            if !empty(s:venv_python_bin(l:cand))
                return l:cand
            endif
        endfor
    endif
    return ''
endfunction

function! s:build_server_env(ft, root) abort
    if a:ft !=# 'python' | return {} | endif
    let l:venv = s:find_python_venv(a:root)
    if empty(l:venv) | return {} | endif
    let l:bin_dir = l:venv . (has('win32') ? '/Scripts' : '/bin')
    let l:sep = has('win32') ? ';' : ':'
    return {
        \ 'VIRTUAL_ENV': l:venv,
        \ 'PATH': empty($PATH) ? l:bin_dir : l:bin_dir . l:sep . $PATH,
        \ }
endfunction

function! s:on_server_exit(ft, key, job, status) abort
    if has_key(s:root_servers, a:key) && get(s:root_servers[a:key], 'job', v:null) is a:job
        let l:srv = remove(s:root_servers, a:key)
        for [l:id, l:req] in items(get(l:srv, 'requests', {}))
            if type(l:req) == v:t_dict && get(l:req, 'is_user', 0)
                call wplus#util#warn_msg('lsp', 'LSP server exited during ' . get(l:req, 'method', 'request'))
            endif
        endfor
    endif
    if get(s:active_root_keys, a:ft, '') ==# a:key
        if has_key(s:active_root_keys, a:ft) | call remove(s:active_root_keys, a:ft) | endif
        if has_key(s:servers, a:ft) | call remove(s:servers, a:ft) | endif
    endif
    if a:status != 0
        let l:now = localtime()
        let l:rec = get(s:server_crashes, a:key, {'count': 0, 'window_start': l:now, 'blocked_until': 0})
        if (l:now - l:rec.window_start) > 60
            let l:rec = {'count': 1, 'window_start': l:now, 'blocked_until': 0}
        else
            let l:rec.count += 1
        endif
        if l:rec.count >= 3
            let l:rec.blocked_until = l:now + 60
            call wplus#util#warn_msg('lsp', printf('LSP server (%s) crashed %d times; pausing restart for 60s', a:ft, l:rec.count))
        endif
        let s:server_crashes[a:key] = l:rec
    endif
    silent! redrawstatus
endfunction

function! s:start_server(ft) abort
    if get(b:, 'wplus_largefile', 0) | return | endif
    let l:root = s:project_root()
    let l:key = s:server_key(a:ft, l:root)
    let l:crash = get(s:server_crashes, l:key, {})
    if !empty(l:crash) && localtime() < get(l:crash, 'blocked_until', 0)
        return
    endif
    if has_key(s:root_servers, l:key) && s:job_running(s:root_servers[l:key].job)
        let s:servers[a:ft] = s:root_servers[l:key]
        let s:active_root_keys[a:ft] = l:key
        call setbufvar(bufnr('%'), 'wplus_lsp_server_key', l:key)
        if get(s:root_servers[l:key], 'initialized', 0)
            call s:did_open(a:ft)
        endif
        return
    endif
    if has_key(s:root_servers, l:key)
        call remove(s:root_servers, l:key)
    endif
    let l:cmd = s:resolve_server_config(a:ft, l:root)
    if type(l:cmd) != v:t_list || empty(l:cmd) || !executable(l:cmd[0])
        call s:activate_server(a:ft)
        return
    endif
    let l:job_opts = {
        \ 'in_mode': 'raw',
        \ 'out_mode': 'raw',
        \ 'out_cb': {c, m -> s:on_stdout(a:ft, l:key, c, m)},
        \ 'err_cb': {c, m -> s:log(a:ft, 'STDERR', m)},
        \ 'exit_cb': {j, st -> s:on_server_exit(a:ft, l:key, j, st)},
        \ }
    let l:env = s:build_server_env(a:ft, l:root)
    if !empty(l:env)
        let l:job_opts.env = l:env
    endif
    let l:venv = a:ft ==# 'python' ? s:find_python_venv(l:root) : ''
    let l:python_path = !empty(l:venv) ? s:venv_python_bin(l:venv) : ''
    let l:job = job_start(l:cmd, l:job_opts)
    if type(l:job) != v:t_job | return | endif
    let s:root_servers[l:key] = {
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
    let s:servers[a:ft] = s:root_servers[l:key]
    let s:active_root_keys[a:ft] = l:key
    call setbufvar(bufnr('%'), 'wplus_lsp_server_key', l:key)
    let l:root_uri = s:get_uri(l:root)
    call s:send(a:ft, 'initialize', {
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

function! s:send(ft, method, params, ...) abort
    if s:callback_server_ft !=# a:ft
        call s:activate_server(a:ft)
    endif
    if !has_key(s:servers, a:ft) | return 0 | endif
    let l:is_notify = a:0 > 0 ? a:1 : 0
    let l:is_user   = a:0 > 1 ? a:2 : 0
    let l:tag       = a:0 > 2 ? a:3 : ''

    if !l:is_notify && !s:supports(a:ft, a:method)
        return 0
    endif

    let l:s = s:servers[a:ft]
    if !s:job_running(l:s.job) | return 0 | endif

    let l:req = {'jsonrpc': '2.0', 'method': a:method, 'params': a:params}
    if !l:is_notify
        let l:s.last_id += 1
        let l:req.id = l:s.last_id
        let l:req_uri = get(get(a:params, 'textDocument', {}), 'uri', '')
        let l:req_buf = !empty(l:req_uri) ? bufnr(s:decode_uri_path(l:req_uri)) : bufnr('%')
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
    call s:log(a:ft, 'SEND', l:payload)
    try
        call ch_sendraw(l:s.channel, l:msg)
        return l:is_notify ? 1 : l:s.last_id
    catch
        call s:log(a:ft, 'SEND_ERR', v:exception)
        return 0
    endtry
endfunction

function! s:send_on_server(key, ft, method, params, ...) abort
    if !has_key(s:root_servers, a:key) | return 0 | endif
    let l:had_active = has_key(s:servers, a:ft)
    let l:old_server = get(s:servers, a:ft, {})
    let l:old_key = get(s:active_root_keys, a:ft, '')
    let l:old_callback_key = s:callback_server_key
    let l:old_callback_ft = s:callback_server_ft
    let s:servers[a:ft] = s:root_servers[a:key]
    let s:active_root_keys[a:ft] = a:key
    let s:callback_server_key = a:key
    let s:callback_server_ft = a:ft
    try
        return call(function('s:send'), [a:ft, a:method, a:params] + a:000)
    finally
        if has_key(s:root_servers, a:key) && has_key(s:servers, a:ft)
            let s:root_servers[a:key] = s:servers[a:ft]
        endif
        if l:had_active
            let s:servers[a:ft] = l:old_server
        elseif has_key(s:servers, a:ft)
            call remove(s:servers, a:ft)
        endif
        if empty(l:old_key)
            if has_key(s:active_root_keys, a:ft) | call remove(s:active_root_keys, a:ft) | endif
        else
            let s:active_root_keys[a:ft] = l:old_key
        endif
        let s:callback_server_key = l:old_callback_key
        let s:callback_server_ft = l:old_callback_ft
    endtry
endfunction

function! s:read_location_text(uri, lnum) abort
    let l:path = s:decode_uri_path(a:uri)
    if !filereadable(l:path)
        return ''
    endif
    let l:lines = readfile(l:path, '', a:lnum)
    return len(l:lines) >= a:lnum ? l:lines[a:lnum - 1] : ''
endfunction

function! s:on_stdout(ft, key, channel, msg) abort
    if !has_key(s:root_servers, a:key) | return | endif
    let l:had_active = has_key(s:servers, a:ft)
    let l:old_server = get(s:servers, a:ft, {})
    let l:old_key = get(s:active_root_keys, a:ft, '')
    let l:old_callback_key = s:callback_server_key
    let l:old_callback_ft = s:callback_server_ft
    let s:servers[a:ft] = s:root_servers[a:key]
    let s:active_root_keys[a:ft] = a:key
    let s:callback_server_key = a:key
    let s:callback_server_ft = a:ft
    try
        call s:process_stdout(a:ft, a:msg)
    finally
        if has_key(s:root_servers, a:key) && has_key(s:servers, a:ft)
            let s:root_servers[a:key] = s:servers[a:ft]
        endif
        if l:had_active
            let s:servers[a:ft] = l:old_server
        elseif has_key(s:servers, a:ft)
            call remove(s:servers, a:ft)
        endif
        if empty(l:old_key)
            if has_key(s:active_root_keys, a:ft) | call remove(s:active_root_keys, a:ft) | endif
        else
            let s:active_root_keys[a:ft] = l:old_key
        endif
        let s:callback_server_key = l:old_callback_key
        let s:callback_server_ft = l:old_callback_ft
    endtry
endfunction

function! s:process_stdout(ft, msg) abort
    if !has_key(s:servers, a:ft) | return | endif
    let l:s = s:servers[a:ft]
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
        let l:len_str = strpart(l:s.buffer, len(s:CONTENT_LENGTH_PREFIX), l:end - len(s:CONTENT_LENGTH_PREFIX))
        let l:len = str2nr(l:len_str)
        if l:len <= 0
            let l:s.buffer = strpart(l:s.buffer, l:end + 4)
            continue
        endif
        if strlen(l:s.buffer) < l:end + 4 + l:len | break | endif
        let l:body = strpart(l:s.buffer, l:end + 4, l:len)
        let l:s.buffer = strpart(l:s.buffer, l:end + 4 + l:len)
        call s:handle_message(a:ft, l:body)
    endwhile
endfunction

function! s:handle_message(ft, body) abort
    call s:log(a:ft, 'RECV', a:body)
    try
        let l:resp = json_decode(a:body)
    catch
        call s:log(a:ft, 'JSON_ERR', a:body)
        return
    endtry
    if type(l:resp) != v:t_dict | return | endif
    call s:handle_response(a:ft, l:resp)
endfunction

function! s:handle_notification(ft, resp) abort
    if get(a:resp, 'method', '') ==# 'textDocument/publishDiagnostics'
        call s:update_diagnostics(a:ft, a:resp.params)
    endif
endfunction

function! s:request_is_current(req, method) abort
    if a:method !~# '^textDocument/' | return 1 | endif
    if type(a:req) != v:t_dict | return 1 | endif
    let l:buf = get(a:req, 'bufnr', -1)
    let l:uri = get(a:req, 'uri', '')
    if l:buf <= 0 || !bufloaded(l:buf) || empty(l:uri)
        return 0
    endif
    if s:get_buf_uri(l:buf) !=# l:uri || getbufvar(l:buf, 'changedtick', -1) != get(a:req, 'changedtick', -2)
        return 0
    endif
    if get(a:req, 'is_user', 0) && a:method =~# '^textDocument/\%(hover\|completion\|signatureHelp\|definition\|references\)$'
        return bufnr('%') == l:buf && line('.') == get(a:req, 'lnum', -1) && col('.') == get(a:req, 'col', -1)
    endif
    return 1
endfunction

function! s:handle_request_result(ft, method, result, ...) abort
    let l:req = a:0 ? a:1 : {}
    let l:req_uri = type(l:req) == v:t_dict ? get(l:req, 'uri', '') : ''
    if a:method ==# 'initialize'
        let s:servers[a:ft].caps = type(a:result) == v:t_dict ? get(a:result, 'capabilities', {}) : {}
        let s:servers[a:ft].initialized = 1
        call s:send(a:ft, 'initialized', {}, 1)
        let l:py = get(s:servers[a:ft], 'python_path', '')
        if a:ft ==# 'python' && !empty(l:py)
            call s:send(a:ft, 'workspace/didChangeConfiguration', {'settings': {'python': {'pythonPath': l:py}}}, 1)
        endif
        let l:init_buf = get(l:req, 'bufnr', bufnr('%'))
        call s:did_open(a:ft, l:init_buf)
        let l:key = get(s:servers[a:ft], 'key', '')
        if !empty(l:key)
            for l:binfo in getbufinfo({'bufloaded': 1})
                if l:binfo.bufnr != l:init_buf && getbufvar(l:binfo.bufnr, 'wplus_lsp_server_key', '') ==# l:key
                    call s:did_open(a:ft, l:binfo.bufnr)
                endif
            endfor
        endif
        silent! redrawstatus
    elseif a:method ==# 'textDocument/definition'
        if get(l:req, 'tag', '') ==# 'peek'
            call s:peek_definition(a:result)
        else
            call s:goto_location(a:result)
        endif
    elseif a:method ==# 'textDocument/typeDefinition' || a:method ==# 'textDocument/implementation'
        call s:goto_location(a:result)
    elseif a:method ==# 'textDocument/hover'
        let l:server = get(get(s:servers, a:ft, {}), 'name', '')
        call s:show_hover(a:result, get(l:req, 'tag', '') ==# 'auto_hover', l:server)
    elseif a:method ==# 'textDocument/references'
        call s:show_references(a:result)
    elseif a:method ==# 'textDocument/completion'
        call s:show_completion(a:result, l:req)
    elseif a:method ==# 'textDocument/rename'
        call s:preview_rename(a:result)
    elseif a:method ==# 'textDocument/prepareRename'
        call s:on_prepare_rename(a:ft, a:result, l:req)
    elseif a:method ==# 'textDocument/codeAction'
        if get(l:req, 'tag', '') ==# 'organize_imports'
            call s:execute_organize_imports(a:ft, a:result)
        else
            call s:show_code_actions(a:ft, a:result)
        endif
    elseif a:method ==# 'textDocument/signatureHelp'
        call s:show_signature_help(a:result, l:req)
    elseif a:method ==# 'textDocument/inlayHint'
        call s:show_inlay_hints(a:result, l:req)
    elseif a:method ==# 'textDocument/formatting'
        if !empty(a:result) && !empty(l:req_uri)
            let l:buf = get(l:req, 'bufnr', -1)
            if l:buf > 0 && bufloaded(l:buf) && getbufvar(l:buf, 'changedtick', -1) == get(l:req, 'changedtick', -2)
                call s:apply_text_edits(s:decode_uri_path(l:req_uri), a:result)
            elseif get(l:req, 'is_user', 0)
                call wplus#util#warn_msg('lsp', 'format result discarded: buffer changed or unloaded')
            endif
        endif
    elseif a:method ==# 'textDocument/documentSymbol'
        let l:uri = !empty(l:req_uri) ? l:req_uri : s:get_buf_uri(bufnr('%'))
        if !empty(l:uri)
            let s:symbol_cache[l:uri] = type(a:result) == v:t_list ? a:result : []
            silent! doautocmd User WplusLspSymbolsUpdate
            redrawstatus
            if s:pending_doc_symbols_buf == bufnr('%')
                let s:pending_doc_symbols_buf = -1
                if empty(s:symbol_cache[l:uri])
                    call wplus#util#info_msg('lsp', 'No document symbols found')
                else
                    call wplus#lsp#doc_symbols()
                endif
            endif
        endif
    elseif a:method ==# 'textDocument/foldingRange'
        let l:fold_buf = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
        if type(a:result) == v:t_list && !empty(a:result) && l:fold_buf > 0 && bufloaded(l:fold_buf)
            call setbufvar(l:fold_buf, 'wplus_lsp_fold_ranges', a:result)
            if l:fold_buf == bufnr('%')
                silent! doautocmd User WplusLspFoldsUpdate
            elseif exists('*wplus#fold#on_lsp_ranges')
                call wplus#fold#on_lsp_ranges(l:fold_buf, a:result)
            endif
        endif
    elseif a:method ==# 'textDocument/documentHighlight'
        call s:show_document_highlights(a:result, l:req)
    elseif a:method ==# 'workspace/symbol'
        call s:show_workspace_symbols(a:result)
    elseif a:method ==# 'textDocument/semanticTokens/full'
        call s:show_semantic_tokens(a:result, l:req)
    elseif a:method ==# 'textDocument/documentLink'
        call s:store_document_links(a:result, l:req)
    elseif a:method ==# 'textDocument/prepareCallHierarchy'
        call s:on_prepare_call_hierarchy(a:ft, get(l:req, 'tag', 'incoming'), a:result)
    elseif a:method ==# 'callHierarchy/incomingCalls'
        call s:show_call_hierarchy(a:result, 'incoming')
    elseif a:method ==# 'callHierarchy/outgoingCalls'
        call s:show_call_hierarchy(a:result, 'outgoing')
    endif
endfunction

function! s:send_response(ft, id, result) abort
    if !has_key(s:servers, a:ft) | return | endif
    let l:s = s:servers[a:ft]
    if !s:job_running(l:s.job) | return | endif
    let l:resp = {'jsonrpc': '2.0', 'id': a:id, 'result': a:result}
    let l:payload = json_encode(l:resp)
    let l:msg = 'Content-Length: ' . strlen(l:payload) . "\r\n\r\n" . l:payload
    call s:log(a:ft, 'SEND_RESP', l:payload)
    try
        call ch_sendraw(l:s.channel, l:msg)
    catch
        call s:log(a:ft, 'SEND_RESP_ERR', v:exception)
    endtry
endfunction

function! s:workspace_configuration_items(ft, python_path, items) abort
    let l:out = []
    if type(a:items) != v:t_list | return l:out | endif
    for l:item in a:items
        let l:section = type(l:item) == v:t_dict ? get(l:item, 'section', '') : ''
        if a:ft ==# 'python' && !empty(a:python_path)
            if l:section ==# 'python'
                call add(l:out, {'pythonPath': a:python_path})
            elseif l:section ==# 'python.pythonPath'
                call add(l:out, a:python_path)
            else
                call add(l:out, {})
            endif
        else
            call add(l:out, {})
        endif
    endfor
    return l:out
endfunction

function! s:handle_server_request(ft, req) abort
    let l:id = a:req.id
    let l:method = get(a:req, 'method', '')
    let l:params = get(a:req, 'params', {})
    if l:method ==# 'workspace/configuration'
        let l:py = has_key(s:servers, a:ft) ? get(s:servers[a:ft], 'python_path', '') : ''
        let l:res = s:workspace_configuration_items(a:ft, l:py, type(l:params) == v:t_dict ? get(l:params, 'items', []) : [])
        call s:send_response(a:ft, l:id, l:res)
    else
        call s:send_response(a:ft, l:id, v:null)
    endif
endfunction

function! s:handle_response(ft, resp) abort
    if !has_key(a:resp, 'id')
        call s:handle_notification(a:ft, a:resp)
        return
    endif
    if has_key(a:resp, 'method') && !has_key(a:resp, 'result') && !has_key(a:resp, 'error')
        let l:pending = has_key(s:servers, a:ft) ? get(s:servers[a:ft].requests, a:resp.id, {}) : {}
        if empty(l:pending) || (type(l:pending) == v:t_dict ? get(l:pending, 'method', '') : l:pending) !=# a:resp.method
            call s:handle_server_request(a:ft, a:resp)
            return
        endif
    endif
    let l:id = a:resp.id
    if !has_key(s:servers, a:ft) | return | endif
    let l:req_info = get(s:servers[a:ft].requests, l:id, {})
    if empty(l:req_info) | return | endif
    unlet s:servers[a:ft].requests[l:id]

    let l:method = type(l:req_info) == v:t_dict ? get(l:req_info, 'method', '') : l:req_info
    let l:is_user = type(l:req_info) == v:t_dict ? get(l:req_info, 'is_user', 0) : 0

    if has_key(a:resp, 'error')
        let l:err_msg = type(a:resp.error) == v:t_dict ? get(a:resp.error, 'message', string(a:resp.error)) : string(a:resp.error)
        call s:log(a:ft, 'ERROR_RESP', l:err_msg)
        if l:is_user
            call wplus#util#warn_msg('lsp', 'LSP error (' . l:method . '): ' . l:err_msg)
        endif
        return
    endif

    if !s:request_is_current(l:req_info, l:method)
        if l:is_user
            call wplus#util#warn_msg('lsp', 'stale response discarded: ' . l:method)
        endif
        return
    endif

    let l:result = get(a:resp, 'result', {})

    if (l:method ==# 'textDocument/definition' || l:method ==# 'textDocument/references') && !empty(l:result)
        let l:uri = s:get_buf_uri(bufnr('%'))
        if !empty(l:uri)
            let l:cache = l:method ==# 'textDocument/definition' ? s:def_cache : s:ref_cache
            call s:store_cache(l:cache, l:uri, line('.') - 1, col('.') - 1, l:result)
        endif
    endif

    call s:handle_request_result(a:ft, l:method, l:result, l:req_info)
endfunction

function! s:diag_style(sev) abort
    if a:sev == 1
        return {'sign': 'WplusLspError', 'type': 'WplusLspDiagErr', 'vtype': 'WplusLspVirtErr', 'key': 'error', 'hl': 'ErrorMsg', 'label': 'Error'}
    elseif a:sev == 2
        return {'sign': 'WplusLspWarn',  'type': 'WplusLspDiagWarn', 'vtype': 'WplusLspVirtWarn', 'key': 'warning', 'hl': 'WarningMsg', 'label': 'Warn'}
    elseif a:sev == 3
        return {'sign': 'WplusLspInfo',  'type': 'WplusLspDiagInfo', 'vtype': 'WplusLspVirtInfo', 'key': 'info', 'hl': 'None', 'label': 'Info'}
    else
        return {'sign': 'WplusLspHint',  'type': 'WplusLspDiagHint', 'vtype': 'WplusLspVirtHint', 'key': 'hint', 'hl': 'None', 'label': 'Hint'}
    endif
endfunction

function! s:define_signs() abort
    call sign_define('WplusLspError', {'text': 'E', 'texthl': 'ErrorMsg'})
    call sign_define('WplusLspWarn',  {'text': 'W', 'texthl': 'WarningMsg'})
    call sign_define('WplusLspInfo',  {'text': 'I', 'texthl': 'None'})
    call sign_define('WplusLspHint',  {'text': 'H', 'texthl': 'None'})

    if has('textprop')
        if empty(prop_type_get('WplusLspDiagErr'))
            call prop_type_add('WplusLspDiagErr', {'highlight': 'WplusDiagError'})
        endif
        if empty(prop_type_get('WplusLspDiagWarn'))
            call prop_type_add('WplusLspDiagWarn', {'highlight': 'WplusDiagWarn'})
        endif
        if empty(prop_type_get('WplusLspDiagInfo'))
            call prop_type_add('WplusLspDiagInfo', {'highlight': 'WplusDiagInfo'})
        endif
        if empty(prop_type_get('WplusLspDiagHint'))
            call prop_type_add('WplusLspDiagHint', {'highlight': 'WplusDiagHint'})
        endif
        if empty(prop_type_get('WplusLspVirtErr'))
            silent! call prop_type_add('WplusLspVirtErr', {'highlight': 'WplusDiagError'})
        endif
        if empty(prop_type_get('WplusLspVirtWarn'))
            silent! call prop_type_add('WplusLspVirtWarn', {'highlight': 'WplusDiagWarn'})
        endif
        if empty(prop_type_get('WplusLspVirtInfo'))
            silent! call prop_type_add('WplusLspVirtInfo', {'highlight': 'WplusDiagInfo'})
        endif
        if empty(prop_type_get('WplusLspVirtHint'))
            silent! call prop_type_add('WplusLspVirtHint', {'highlight': 'WplusDiagHint'})
        endif
        if empty(prop_type_get('WplusLspInlay'))
            silent! call prop_type_add('WplusLspInlay', {'highlight': 'WplusDiagHint'})
        endif
        if empty(prop_type_get('WplusLspHighlight'))
            silent! call prop_type_add('WplusLspHighlight', {'highlight': 'WplusIlluminate'})
        endif
    endif
endfunction

function! s:clear_virtual_diags(bufnr) abort
    if !has('textprop') || a:bufnr <= 0 || !bufexists(a:bufnr) | return | endif
    for l:pt in ['WplusLspVirtErr', 'WplusLspVirtWarn', 'WplusLspVirtInfo', 'WplusLspVirtHint']
        silent! call prop_remove({'type': l:pt, 'bufnr': a:bufnr, 'all': v:true})
    endfor
endfunction

function! s:render_virtual_diags(bufnr, diag_map) abort
    if !has('textprop') || !get(g:, 'wplus_lsp_virtual_diag', 1)
        return
    endif
    if a:bufnr <= 0 || !bufloaded(a:bufnr) || getbufvar(a:bufnr, 'wplus_largefile', 0)
        return
    endif
    call s:clear_virtual_diags(a:bufnr)
    let l:max_lnum = len(getbufline(a:bufnr, 1, '$'))
    let l:lnums = sort(map(keys(a:diag_map), 'str2nr(v:val)'), 'n')
    for l:lnum in l:lnums
        if l:lnum < 1 || l:lnum > l:max_lnum | continue | endif
        let l:entries = get(a:diag_map, l:lnum, get(a:diag_map, string(l:lnum), []))
        if empty(l:entries) | continue | endif
        let l:best = l:entries[0]
        let l:best_sev = get(l:best, 'sev', 4)
        for l:e in l:entries[1 :]
            let l:sev = get(l:e, 'sev', 4)
            if l:sev < l:best_sev
                let l:best = l:e
                let l:best_sev = l:sev
            endif
        endfor
        let l:first_line = trim(get(split(get(l:best, 'msg', ''), "\n"), 0, ''))
        if empty(l:first_line) | continue | endif
        let l:st = s:diag_style(l:best_sev)
        let l:label = wplus#util#fit_display(l:first_line, 60)
        try
            call prop_add(l:lnum, 0, {
                \ 'bufnr': a:bufnr,
                \ 'type': l:st.vtype,
                \ 'text': '  ● ' . l:label,
                \ 'text_align': 'after',
                \ })
        catch
        endtry
    endfor
endfunction

function! wplus#lsp#toggle_virtual_diag() abort
    let g:wplus_lsp_virtual_diag = !get(g:, 'wplus_lsp_virtual_diag', 1)
    let l:buf = bufnr('%')
    if g:wplus_lsp_virtual_diag
        call s:render_virtual_diags(l:buf, get(b:, 'wplus_lsp_diags', {}))
        call wplus#util#info_msg('lsp', 'Inline virtual diagnostics enabled')
    else
        call s:clear_virtual_diags(l:buf)
        call wplus#util#info_msg('lsp', 'Inline virtual diagnostics disabled')
    endif
endfunction

function! wplus#lsp#request_inlay_hints() abort
    if !get(g:, 'wplus_lsp_inlay_hints', 1) | return | endif
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    " Inlay hints are optional; do not warn on automatic refresh when the
    " server omitted textDocument/inlayHint from its capabilities.
    if !s:supports(l:ft, 'textDocument/inlayHint', 1) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:params = {
        \ 'textDocument': {'uri': l:uri},
        \ 'range': {
        \   'start': {'line': 0, 'character': 0},
        \   'end': {'line': line('$'), 'character': 0},
        \ },
        \ }
    call s:send(l:ft, 'textDocument/inlayHint', l:params, 0)
endfunction

function! s:show_inlay_hints(result, ...) abort
    if !has('textprop') || empty(a:result) | return | endif
    let l:req = a:0 ? a:1 : {}
    let l:bufnr = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if l:bufnr <= 0 || !bufloaded(l:bufnr) | return | endif
    silent! call prop_remove({'type': 'WplusLspInlay', 'bufnr': l:bufnr, 'all': v:true})
    let l:items = type(a:result) == v:t_list ? a:result : (type(a:result) == v:t_dict ? get(a:result, 'items', []) : [])
    if type(l:items) != v:t_list | return | endif
    let l:buf_lines = getbufline(l:bufnr, 1, '$')
    let l:max_lnum = len(l:buf_lines)
    for l:hint in l:items
        if type(l:hint) != v:t_dict | continue | endif
        let l:pos = get(l:hint, 'position', {})
        if type(l:pos) != v:t_dict || empty(l:pos) | continue | endif
        let l:lnum = get(l:pos, 'line', 0) + 1
        if l:lnum < 1 || l:lnum > l:max_lnum | continue | endif
        let l:line_text = l:buf_lines[l:lnum - 1]
        let l:col = min([s:lsp_character_to_col(l:line_text, get(l:pos, 'character', 0)), strlen(l:line_text) + 1])
        let l:raw_label = get(l:hint, 'label', '')
        let l:text = ''
        if type(l:raw_label) == v:t_string
            let l:text = l:raw_label
        elseif type(l:raw_label) == v:t_list
            let l:parts = []
            for l:part in l:raw_label
                if type(l:part) == v:t_dict
                    call add(l:parts, get(l:part, 'value', ''))
                elseif type(l:part) == v:t_string
                    call add(l:parts, l:part)
                endif
            endfor
            let l:text = join(l:parts, '')
        endif
        if empty(l:text) | continue | endif
        if get(l:hint, 'paddingLeft', v:false) | let l:text = ' ' . l:text | endif
        if get(l:hint, 'paddingRight', v:false) | let l:text = l:text . ' ' | endif

        silent! call prop_add(l:lnum, l:col, {
            \ 'bufnr': l:bufnr,
            \ 'type': 'WplusLspInlay',
            \ 'text': l:text,
            \ 'text_align': 'inline',
            \ })
    endfor
endfunction

function! s:show_document_highlights(result, ...) abort
    if !has('textprop') || empty(a:result) || type(a:result) != v:t_list | return | endif
    let l:req = a:0 ? a:1 : {}
    let l:bufnr = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if l:bufnr <= 0 || !bufloaded(l:bufnr) | return | endif
    silent! call prop_remove({'type': 'WplusLspHighlight', 'bufnr': l:bufnr, 'all': v:true})
    let l:buf_lines = getbufline(l:bufnr, 1, '$')
    let l:max_lnum = len(l:buf_lines)
    for l:hl in a:result
        if type(l:hl) != v:t_dict | continue | endif
        let l:range = get(l:hl, 'range', {})
        if type(l:range) != v:t_dict || empty(l:range) | continue | endif
        let l:sl = get(get(l:range, 'start', {}), 'line', 0) + 1
        let l:el = get(get(l:range, 'end', {}), 'line', 0) + 1
        if l:sl < 1 || l:sl > l:max_lnum | continue | endif
        let l:el = min([max([l:sl, l:el]), l:max_lnum])
        let l:s_text = l:buf_lines[l:sl - 1]
        let l:e_text = l:buf_lines[l:el - 1]
        let l:sc = min([s:lsp_character_to_col(l:s_text, get(get(l:range, 'start', {}), 'character', 0)), strlen(l:s_text) + 1])
        let l:ec = min([s:lsp_character_to_col(l:e_text, get(get(l:range, 'end', {}), 'character', 0)), strlen(l:e_text) + 1])
        if l:el == l:sl && l:ec <= l:sc | continue | endif
        silent! call prop_add(l:sl, l:sc, {
            \ 'bufnr': l:bufnr,
            \ 'end_lnum': l:el,
            \ 'end_col': l:ec,
            \ 'type': 'WplusLspHighlight',
            \ })
    endfor
endfunction

function! s:update_diagnostics(ft, params) abort
    let l:uri = get(a:params, 'uri', '')
    silent! call timer_stop(get(s:diag_timers, l:uri, -1))
    let s:diag_timers[l:uri] = timer_start(g:wplus_lsp_diag_delay, {-> s:diag_timer_fire(l:uri, a:ft, a:params)})
endfunction

function! s:diag_timer_fire(uri, ft, params) abort
    unlet! s:diag_timers[a:uri]
    call s:do_update_diagnostics(a:ft, a:params)
endfunction

function! s:do_update_diagnostics(ft, params) abort
    let l:uri = get(a:params, 'uri', '')
    if empty(l:uri) | return | endif
    let l:path = s:decode_uri_path(l:uri)
    let l:bufnr = bufnr(l:path)
    if l:bufnr == -1 || !bufloaded(l:bufnr) | return | endif

    call sign_unplace('wplus_lsp', {'buffer': l:bufnr})
    if has('textprop')
        for l:pt in ['WplusLspDiagErr', 'WplusLspDiagWarn', 'WplusLspDiagInfo', 'WplusLspDiagHint']
            silent! call prop_remove({'type': l:pt, 'bufnr': l:bufnr, 'all': v:true})
        endfor
    endif
    call s:clear_virtual_diags(l:bufnr)

    let l:buf_lines  = getbufline(l:bufnr, 1, '$')
    let l:max_lnum   = max([1, len(l:buf_lines)])
    let l:diag_map   = {}
    let l:counts     = {'error': 0, 'warning': 0, 'info': 0, 'hint': 0}
    let l:seen_signs = {}
    let l:diags      = type(get(a:params, 'diagnostics', [])) == v:t_list ? a:params.diagnostics : []

    for l:d in l:diags
        if type(l:d) != v:t_dict | continue | endif
        let l:range = get(l:d, 'range', {})
        if type(l:range) != v:t_dict | continue | endif
        let l:start = get(l:range, 'start', {})
        let l:end   = get(l:range, 'end', {})
        if type(l:start) != v:t_dict | continue | endif

        let l:lnum = min([max([1, get(l:start, 'line', 0) + 1]), l:max_lnum])
        let l:line_text = get(l:buf_lines, l:lnum - 1, '')
        let l:col  = min([s:lsp_character_to_col(l:line_text, get(l:start, 'character', 0)), strlen(l:line_text) + 1])
        let l:sev  = get(l:d, 'severity', 1)
        let l:st   = s:diag_style(l:sev)

        let l:counts[l:st.key] += 1

        if !has_key(l:diag_map, l:lnum)
            let l:diag_map[l:lnum] = []
        endif
        call add(l:diag_map[l:lnum], {'msg': get(l:d, 'message', ''), 'sev': l:sev, 'col': l:col})

        if !has_key(l:seen_signs, l:lnum)
            let l:seen_signs[l:lnum] = 1
            call sign_place(0, 'wplus_lsp', l:st.sign, l:bufnr, {'lnum': l:lnum})
        endif

        if has('textprop') && type(l:end) == v:t_dict
            let l:end_lnum = min([max([l:lnum, get(l:end, 'line', l:lnum - 1) + 1]), l:max_lnum])
            let l:end_text = get(l:buf_lines, l:end_lnum - 1, '')
            let l:end_col  = min([s:lsp_character_to_col(l:end_text, get(l:end, 'character', 0)), strlen(l:end_text) + 1])
            if l:end_lnum == l:lnum && l:end_col <= l:col
                let l:end_col = min([l:col + 1, strlen(l:end_text) + 1])
            endif
            if l:end_lnum > l:lnum || l:end_col > l:col
                silent! call prop_add(l:lnum, l:col, {
                    \ 'bufnr':    l:bufnr,
                    \ 'end_lnum': l:end_lnum,
                    \ 'end_col':  l:end_col,
                    \ 'type':     l:st.type,
                    \ })
            endif
        endif
    endfor

    call setbufvar(l:bufnr, 'wplus_lsp_diags',       l:diag_map)
    call setbufvar(l:bufnr, 'wplus_lsp_diag_counts', l:counts)
    call s:render_virtual_diags(l:bufnr, l:diag_map)
    redrawstatus
endfunction

function! s:echo_diag() abort
    let l:diags = getbufvar(bufnr('%'), 'wplus_lsp_diags', {})
    let l:lnum = line('.')
    if has_key(l:diags, l:lnum) && !empty(l:diags[l:lnum])
        let l:info = l:diags[l:lnum][0]
        let l:style = s:diag_style(l:info.sev)
        execute 'echohl ' . l:style.hl
        echo l:info.msg
        echohl None
    endif
endfunction

function! wplus#lsp#next_diag() abort
    let l:diags = get(b:, 'wplus_lsp_diags', {})
    if empty(l:diags) | call wplus#util#info_msg('lsp', 'No diagnostics') | return | endif
    let l:lines = sort(map(keys(l:diags), 'str2nr(v:val)'), 'n')
    let l:cur = line('.')
    for l:ln in l:lines
        if l:ln > l:cur
            call cursor(l:ln, 1)
            call s:echo_diag()
            return
        endif
    endfor
    call cursor(l:lines[0], 1)
    call s:echo_diag()
endfunction

function! wplus#lsp#prev_diag() abort
    let l:diags = get(b:, 'wplus_lsp_diags', {})
    if empty(l:diags) | call wplus#util#info_msg('lsp', 'No diagnostics') | return | endif
    let l:lines = sort(map(keys(l:diags), 'str2nr(v:val)'), 'n')
    let l:cur = line('.')
    let l:prev = l:lines[-1]
    for l:ln in l:lines
        if l:ln >= l:cur | break | endif
        let l:prev = l:ln
    endfor
    call cursor(l:prev, 1)
    call s:echo_diag()
endfunction

function! wplus#lsp#diag_popup() abort
    let l:diags = get(b:, 'wplus_lsp_diags', {})
    let l:lnum = line('.')
    if !has_key(l:diags, l:lnum) || empty(l:diags[l:lnum])
        call wplus#util#info_msg('lsp', 'No diagnostic on this line')
        return
    endif
    let l:msgs = map(copy(l:diags[l:lnum]), 'v:val.msg')
    let l:style = s:diag_style(l:diags[l:lnum][0].sev)
    call popup_create(l:msgs, wplus#util#popup_options({
        \ 'line':     'cursor+1',
        \ 'col':      'cursor',
        \ 'moved':    'any',
        \ 'borderhighlight': [l:style.hl],
        \ }))
endfunction

function! s:make_cache_key(uri, lnum, col) abort
    return a:uri . ':' . a:lnum . ':' . a:col
endfunction

function! s:lookup_cache(cache, uri, lnum, col) abort
    let l:key = s:make_cache_key(a:uri, a:lnum, a:col)
    if !has_key(a:cache, l:key) | return v:null | endif

    let l:entry = a:cache[l:key]
    let l:now = reltime()[0]
    let l:age = l:now - l:entry.timestamp

    if l:age > g:wplus_lsp_cache_ttl
        call remove(a:cache, l:key)
        return v:null
    endif

    return l:entry.result
endfunction

function! s:store_cache(cache, uri, lnum, col, result) abort
    let l:key = s:make_cache_key(a:uri, a:lnum, a:col)
    let a:cache[l:key] = {'result': a:result, 'timestamp': reltime()[0]}
endfunction

function! s:cancel_auto_hover_timer() abort
    if s:auto_hover_timer > 0 && !empty(timer_info(s:auto_hover_timer))
        call timer_stop(s:auto_hover_timer)
    endif
    let s:auto_hover_timer = -1
endfunction

function! s:close_auto_hover_popup() abort
    if s:auto_hover_popup
        call wplus#lsp#close_hover()
    endif
endfunction

function! s:cancel_hover_translation() abort
    let l:request = get(s:hover_translation, 'request', '')
    let s:hover_translation = {}
    if type(l:request) == v:t_string && !empty(l:request)
        call wplus#ai#http#cancel_request(l:request)
    endif
endfunction

function! s:detach_hover_popup() abort
    let l:winid = s:hover_winid
    let s:hover_winid = -1
    call s:close_popup(l:winid)
endfunction

function! wplus#lsp#close_hover() abort
    call s:cancel_hover_translation()
    call s:detach_hover_popup()
    let s:auto_hover_popup = 0
    let s:hover_focused = 0
endfunction

function! s:on_hover_closed(winid, result) abort
    if a:winid == s:hover_winid
        let s:hover_winid = -1
        call wplus#lsp#close_hover()
    endif
endfunction

function! s:auto_hover_callback(timer) abort
    let s:auto_hover_timer = -1
    if !get(g:, 'wplus_lsp_auto_hover', 1) || mode(1) !=# 'n'
        return
    endif
    call wplus#lsp#hover(1)
endfunction

function! s:start_auto_hover_timer() abort
    let s:auto_hover_timer = timer_start(g:wplus_lsp_hover_delay, function('s:auto_hover_callback'))
endfunction

function! s:schedule_auto_hover() abort
    call s:cancel_auto_hover_timer()
    call s:close_auto_hover_popup()
    if !get(g:, 'wplus_lsp_auto_hover', 1) || mode(1) !=# 'n'
        return
    endif
    if s:hover_focused && s:hover_winid != -1 && !empty(popup_getpos(s:hover_winid))
        return
    endif
    if !has_key(s:servers, &filetype)
        return
    endif
    call s:start_auto_hover_timer()
endfunction

function! wplus#lsp#_hover_filter(winid, key) abort
    if a:winid != s:hover_winid | return 0 | endif
    if a:key ==# 'q' || a:key ==# "\<Esc>" || a:key ==# "\<C-c>"
        call wplus#lsp#close_hover()
        return 1
    elseif a:key ==# 'j' || a:key ==# "\<Down>" || a:key ==# "\<C-n>"
        silent! call win_execute(a:winid, "normal! \<C-e>")
    elseif a:key ==# 'k' || a:key ==# "\<Up>" || a:key ==# "\<C-p>"
        silent! call win_execute(a:winid, "normal! \<C-y>")
    elseif a:key ==# "\<C-d>"
        silent! call win_execute(a:winid, "normal! \<C-d>")
    elseif a:key ==# "\<C-u>"
        silent! call win_execute(a:winid, "normal! \<C-u>")
    elseif a:key ==# 'g'
        silent! call win_execute(a:winid, 'normal! gg')
    elseif a:key ==# 'G'
        silent! call win_execute(a:winid, 'normal! G')
    endif
    return 1
endfunction

function! s:focus_hover_popup() abort
    if empty(s:hover_lines) || !exists('*popup_create') | return | endif
    call s:detach_hover_popup()
    let l:maxw = min([80, max([30, &columns - 6])])
    let l:maxh = min([20, max([5, &lines - 6])])
    let s:hover_winid = popup_create(s:hover_lines, wplus#util#popup_options({
        \ 'title': ' Hover (j/k scroll, q/Esc close) ',
        \ 'line': 'cursor-1',
        \ 'col': 'cursor',
        \ 'maxwidth': l:maxw,
        \ 'maxheight': l:maxh,
        \ 'scrollbar': 1,
        \ 'filter': 'wplus#lsp#_hover_filter',
        \ 'callback': function('s:on_hover_closed'),
        \ 'mapping': 0,
        \ }))
    let s:auto_hover_popup = 0
    let s:hover_focused = 1
endfunction

function! wplus#lsp#hover(...) abort
    let l:tag = a:0 && a:1 ? 'auto_hover' : ''
    if empty(l:tag)
        call s:cancel_auto_hover_timer()
        if s:hover_winid != -1 && !empty(popup_getpos(s:hover_winid)) && !s:hover_focused && !empty(s:hover_lines)
            call s:focus_hover_popup()
            return
        endif
    endif
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call s:send(l:ft, 'textDocument/hover', {
        \ 'textDocument': {'uri': l:uri},
        \ 'position': s:cursor_lsp_position(),
        \ }, 0, 1, l:tag)
endfunction

function! wplus#lsp#definition() abort
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:pos = getcurpos()
    let l:cached = s:lookup_cache(s:def_cache, l:uri, l:pos[1] - 1, l:pos[2] - 1)
    if l:cached isnot v:null
        call s:goto_location(l:cached)
        return
    endif
    call s:send(l:ft, 'textDocument/definition', {'textDocument': {'uri': l:uri}, 'position': s:cursor_lsp_position(l:pos)}, 0, 1)
endfunction

" Peek definition: show the definition source in a popup without navigating.
function! wplus#lsp#peek_definition() abort
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call s:send(l:ft, 'textDocument/definition', {'textDocument': {'uri': l:uri}, 'position': s:cursor_lsp_position()}, 0, 1, 'peek')
endfunction

function! s:peek_definition(result) abort
    if empty(a:result) | return | endif
    let l:loc = type(a:result) == v:t_list ? a:result[0] : a:result
    let l:uri = get(l:loc, 'uri', get(l:loc, 'targetUri', ''))
    let l:range = get(l:loc, 'range', get(l:loc, 'targetSelectionRange', {}))
    if empty(l:uri) || empty(l:range) | return | endif
    let l:path = s:decode_uri_path(l:uri)
    let l:lines = filereadable(l:path) ? readfile(l:path) : []
    if empty(l:lines) | return | endif
    let l:sl = l:range.start.line + 1
    let l:el = min([l:range.end.line + 1, len(l:lines)])
    let l:start = max([1, l:sl - 3])
    let l:end = min([len(l:lines), l:el + 3])
    let l:content = []
    for l:i in range(l:start, l:end)
        let l:marker = l:i >= l:sl && l:i <= l:el ? '▸ ' : '  '
        call add(l:content, printf('%s%4d %s', l:marker, l:i, l:lines[l:i - 1]))
    endfor
    call popup_create(l:content, wplus#util#popup_options({
        \ 'line': 'cursor-1',
        \ 'col': 'cursor',
        \ 'moved': 'any',
        \ 'title': ' ' . fnamemodify(l:path, ':t') . ':' . l:sl . ' ',
        \ }))
endfunction

" List all LSP diagnostics across loaded buffers in the quickfix list.
function! wplus#lsp#problems() abort
    let l:qf = []
    for l:buf in getbufinfo({'buflisted': 1})
        let l:diags = getbufvar(l:buf.bufnr, 'wplus_lsp_diags', {})
        if empty(l:diags) | continue | endif
        let l:name = bufname(l:buf.bufnr)
        for [l:lnum, l:list] in items(l:diags)
            for l:d in l:list
                call add(l:qf, {
                    \ 'filename': l:name,
                    \ 'lnum': str2nr(l:lnum),
                    \ 'col': get(l:d, 'col', 1),
                    \ 'text': l:d.msg,
                    \ 'type': l:d.sev == 1 ? 'E' : 'W',
                    \ })
            endfor
        endfor
    endfor
    if empty(l:qf)
        call wplus#util#info_msg('lsp', 'No problems found')
        return
    endif
    call setqflist(l:qf)
    botright copen
endfunction

function! wplus#lsp#type_definition() abort
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call s:send(l:ft, 'textDocument/typeDefinition', {'textDocument': {'uri': l:uri}, 'position': s:cursor_lsp_position()}, 0, 1)
endfunction

function! wplus#lsp#implementation() abort
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call s:send(l:ft, 'textDocument/implementation', {'textDocument': {'uri': l:uri}, 'position': s:cursor_lsp_position()}, 0, 1)
endfunction

function! wplus#lsp#references() abort
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:pos = getcurpos()
    let l:cached = s:lookup_cache(s:ref_cache, l:uri, l:pos[1] - 1, l:pos[2] - 1)
    if l:cached isnot v:null
        call s:show_references(l:cached)
        return
    endif
    call s:send(l:ft, 'textDocument/references', {'textDocument': {'uri': l:uri}, 'position': s:cursor_lsp_position(l:pos), 'context': {'includeDeclaration': v:true}}, 0, 1)
endfunction

function! wplus#lsp#completion(...) abort
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:tag = a:0 > 0 ? a:1 : ''
    call s:send(l:ft, 'textDocument/completion', {'textDocument': {'uri': l:uri}, 'position': s:cursor_lsp_position()}, 0, 0, l:tag)
endfunction

" Whether auto-completion should fire for a filetype. Gated on the user config
" and the server's completionProvider capability. The popup check is applied
" at trigger time (s:do_auto_complete) because pumvisible() is only meaningful
" while actually in insert mode.
function! s:auto_complete_enabled(ft) abort
    if !get(g:, 'wplus_lsp_auto_complete', 1) | return 0 | endif
    if !has_key(s:servers, a:ft) | return 0 | endif
    return s:supports(a:ft, 'textDocument/completion', 1)
endfunction

" Debounced auto-completion trigger for TextChangedI. Restarts the timer on
" every keystroke so completion only fires once the user pauses typing.
function! s:cancel_auto_complete_timer() abort
    if s:auto_complete_timer != -1
        silent! call timer_stop(s:auto_complete_timer)
        let s:auto_complete_timer = -1
    endif
endfunction

function! s:on_insert_enter() abort
    call s:cancel_auto_complete_timer()
    let b:wplus_lsp_insert_enter_tick = b:changedtick
endfunction

function! s:on_insert_leave() abort
    call s:cancel_auto_complete_timer()
    call s:snippet_clear()
    call s:restore_completion_completeopt()
endfunction

function! s:insert_changed(buf) abort
    if bufnr('%') != a:buf || !bufloaded(a:buf) | return 0 | endif
    return getbufvar(a:buf, 'changedtick', -1) != getbufvar(a:buf, 'wplus_lsp_insert_enter_tick', -2)
endfunction

function! s:completion_input_available() abort
    let l:before = strpart(getline('.'), 0, col('.') - 1)
    return !empty(l:before) && l:before =~# '\S$'
endfunction

function! s:auto_completion_trigger_available(ft) abort
    if !s:completion_input_available() || !has_key(s:servers, a:ft) | return 0 | endif
    let l:before = strpart(getline('.'), 0, col('.') - 1)
    let l:provider = get(get(s:servers[a:ft], 'caps', {}), 'completionProvider', {})
    if type(l:provider) != v:t_dict | return 0 | endif
    let l:triggers = get(l:provider, 'triggerCharacters', [])
    if type(l:triggers) == v:t_list && !empty(l:triggers)
        let l:last = matchstr(l:before, '\m.$')
        if index(l:triggers, l:last) >= 0
            return 1
        endif
    endif

    " Most language servers provide useful global symbols even when they do
    " not declare a punctuation trigger. Requiring a short identifier avoids
    " a popup on the first character while keeping completion IDE-like.
    let l:token = matchstr(l:before, '\m\k\+$')
    return strchars(l:token) >= max([1, get(g:, 'wplus_lsp_complete_min_chars', 2)])
endfunction

function! s:trigger_auto_complete(ft, buf) abort
    " Always cancel the previous timer first. A deletion or whitespace input
    " must not leave a timer armed from an earlier completion prefix.
    call s:cancel_auto_complete_timer()
    if !s:auto_complete_enabled(a:ft) || !s:insert_changed(a:buf) || !s:auto_completion_trigger_available(a:ft) | return | endif
    let s:auto_complete_timer = timer_start(g:wplus_lsp_complete_delay, {-> s:do_auto_complete(a:ft, a:buf)})
endfunction

function! s:do_auto_complete(ft, buf) abort
    let s:auto_complete_timer = -1
    if !s:auto_complete_enabled(a:ft) || mode() !~# '^i' | return | endif
    if !s:insert_changed(a:buf) || !s:auto_completion_trigger_available(a:ft) | return | endif
    " Never interrupt an already-open completion menu.
    if pumvisible() | return | endif
    " Only complete while the triggering buffer is still the current one.
    if bufnr('%') != a:buf || !bufloaded(a:buf) | return | endif
    call wplus#lsp#completion('auto')
endfunction

function! wplus#lsp#rename() abort
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:pos = getcurpos()
    if s:supports(l:ft, 'textDocument/prepareRename')
        " Validate the symbol is renameable before prompting.
        call s:send(l:ft, 'textDocument/prepareRename', {'textDocument': {'uri': l:uri}, 'position': s:cursor_lsp_position(l:pos)}, 0, 1)
    else
        call s:do_rename(l:ft, l:uri, l:pos)
    endif
endfunction

function! s:do_rename(ft, uri, pos) abort
    let l:word = expand('<cword>')
    let l:new_name = input('New name: ', l:word)
    if empty(l:new_name) || l:new_name ==# l:word | return | endif
    call s:send(a:ft, 'textDocument/rename', {'textDocument': {'uri': a:uri}, 'position': s:cursor_lsp_position(a:pos), 'newName': l:new_name}, 0, 1)
endfunction

function! s:prepare_rename_valid(result) abort
    if type(a:result) != v:t_dict | return 0 | endif
    return has_key(a:result, 'range') || has_key(a:result, 'placeholder')
endfunction

function! s:on_prepare_rename(ft, result, ...) abort
    let l:req = a:0 ? a:1 : {}
    let l:req_buf = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if bufnr('%') != l:req_buf
        return
    endif
    if !s:prepare_rename_valid(a:result)
        call wplus#util#warn_msg('lsp', 'symbol is not renameable at cursor')
        return
    endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    let l:pos = getcurpos()
    call s:do_rename(a:ft, l:uri, l:pos)
endfunction

" Build human-readable preview lines for a workspace edit (rename result).
function! s:edit_preview_lines(path, edits) abort
    let l:lines = []
    for l:e in a:edits
        let l:lnum = l:e.range.start.line + 1
        let l:col = l:e.range.start.character + 1
        call add(l:lines, printf('%s:%d:%d  →  %s', a:path, l:lnum, l:col, l:e.newText))
    endfor
    return l:lines
endfunction

function! s:rename_preview_lines(edit) abort
    let l:lines = []
    if type(a:edit) != v:t_dict | return l:lines | endif
    let l:doc_changes = get(a:edit, 'documentChanges', v:null)
    if type(l:doc_changes) == v:t_list
        for l:change in l:doc_changes
            if type(l:change) == v:t_dict && type(get(l:change, 'textDocument', v:null)) == v:t_dict
                call extend(l:lines, s:edit_preview_lines(s:decode_uri_path(l:change.textDocument.uri), get(l:change, 'edits', [])))
            endif
        endfor
    elseif type(get(a:edit, 'changes', v:null)) == v:t_dict
        for [l:uri, l:edits] in items(a:edit.changes)
            call extend(l:lines, s:edit_preview_lines(s:decode_uri_path(l:uri), l:edits))
        endfor
    endif
    return l:lines
endfunction

" Show a preview of the rename edit and apply only on confirmation.
function! s:preview_rename(edit) abort
    let l:lines = s:rename_preview_lines(a:edit)
    if empty(l:lines)
        call s:apply_workspace_edit(a:edit)
        return
    endif
    let l:options = ['Apply'] + l:lines + ['Cancel']
    call popup_menu(l:options, {
        \ 'callback': {id, idx -> idx == 1 ? s:apply_workspace_edit(a:edit) : 0},
        \ 'title': ' Rename Preview ',
        \ })
endfunction

function! wplus#lsp#code_action() abort
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:pos = getcurpos()
    let l:diags = get(b:, 'wplus_lsp_diags', {})
    let l:line_diags = get(l:diags, l:pos[1], [])
    call s:send(l:ft, 'textDocument/codeAction', {'textDocument': {'uri': l:uri}, 'range': {'start': {'line': l:pos[1] - 1, 'character': 0}, 'end': {'line': l:pos[1], 'character': 0}}, 'context': {'diagnostics': l:line_diags}}, 0, 1)
endfunction

" Request organize-imports over the whole document and apply it directly.
function! wplus#lsp#organize_imports() abort
    call wplus#lsp#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:params = {
        \ 'textDocument': {'uri': l:uri},
        \ 'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': line('$'), 'character': 0}},
        \ 'context': {'diagnostics': [], 'only': ['source.organizeImports']},
        \ }
    call s:send(l:ft, 'textDocument/codeAction', l:params, 0, 1, 'organize_imports')
endfunction

" Pick the organizeImports action, falling back to the first action.
function! s:find_organize_imports_action(result) abort
    if type(a:result) != v:t_list || empty(a:result) | return {} | endif
    for l:a in a:result
        if type(l:a) == v:t_dict && get(l:a, 'kind', '') =~# '\msource\.organizeImports'
            return l:a
        endif
    endfor
    return type(a:result[0]) == v:t_dict ? a:result[0] : {}
endfunction

function! s:execute_organize_imports(ft, result) abort
    let l:action = s:find_organize_imports_action(a:result)
    if !empty(l:action)
        call s:execute_code_action(a:ft, l:action)
    endif
endfunction

function! wplus#lsp#signature_help() abort
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call s:send(l:ft, 'textDocument/signatureHelp', {'textDocument': {'uri': l:uri}, 'position': s:cursor_lsp_position()})
endfunction

function! wplus#lsp#format(bufnr) abort
    let l:buf = a:bufnr == 0 ? bufnr('%') : a:bufnr
    call wplus#lsp#flush_changes(l:buf)
    let l:ft = getbufvar(l:buf, '&filetype', '')
    if !s:supports(l:ft, 'textDocument/formatting') | return 0 | endif
    let l:uri = s:get_buf_uri(l:buf)
    if empty(l:uri) | return 0 | endif
    let l:tabsize = getbufvar(l:buf, '&shiftwidth', 4)
    if l:tabsize == 0 | let l:tabsize = getbufvar(l:buf, '&tabstop', 4) | endif
    let l:insert_spaces = getbufvar(l:buf, '&expandtab', 1) ? v:true : v:false
    return s:send(l:ft, 'textDocument/formatting', {
        \ 'textDocument': {'uri': l:uri},
        \ 'options': {'tabSize': l:tabsize, 'insertSpaces': l:insert_spaces}
        \ }, 0, 1) > 0
endfunction

function! wplus#lsp#request_document_symbols(bufnr) abort
    let l:buf = a:bufnr == 0 ? bufnr('%') : a:bufnr
    if !bufexists(l:buf) | return | endif
    let l:ft = getbufvar(l:buf, '&filetype', '')
    let l:uri = s:get_buf_uri(l:buf)
    if empty(l:uri) || empty(l:ft) | return | endif
    let l:key = getbufvar(l:buf, 'wplus_lsp_server_key', '')
    if !empty(l:key) && has_key(s:root_servers, l:key)
        if !s:supports(l:ft, 'textDocument/documentSymbol', 0, s:root_servers[l:key]) | return | endif
        call s:send_on_server(l:key, l:ft, 'textDocument/documentSymbol', {'textDocument': {'uri': l:uri}})
        return
    endif
    if !s:supports(l:ft, 'textDocument/documentSymbol') | return | endif
    call s:send(l:ft, 'textDocument/documentSymbol', {'textDocument': {'uri': l:uri}})
endfunction

let s:sym_kind_tags = {
    \ 1: '[File]', 2: '[Mod]', 3: '[NS]', 4: '[Pkg]', 5: '[Cls]',
    \ 6: '[Mth]', 7: '[Prop]', 8: '[Fld]', 9: '[Ctor]', 10: '[Enum]',
    \ 11: '[Int]', 12: '[Fn]', 13: '[Var]', 14: '[Cst]', 15: '[Str]',
    \ 16: '[Num]', 17: '[Bool]', 18: '[Arr]', 19: '[Obj]', 20: '[Key]',
    \ 22: '[EMem]', 23: '[Strc]', 24: '[Evt]', 25: '[Op]', 26: '[TPar]',
    \ }

function! s:flatten_doc_symbols(symbols, prefix, file) abort
    let l:out = []
    if type(a:symbols) != v:t_list | return l:out | endif
    for l:sym in a:symbols
        if type(l:sym) != v:t_dict | continue | endif
        let l:name = get(l:sym, 'name', '')
        if empty(l:name) | continue | endif
        let l:full = empty(a:prefix) ? l:name : a:prefix . '.' . l:name
        let l:loc = get(l:sym, 'location', {})
        let l:range = get(l:sym, 'selectionRange', get(l:sym, 'range', get(l:loc, 'range', {})))
        let l:start = type(l:range) == v:t_dict ? get(l:range, 'start', {}) : {}
        let l:lnum = max([1, get(l:start, 'line', 0) + 1])
        let l:col = max([1, get(l:start, 'character', 0) + 1])
        let l:tag = get(s:sym_kind_tags, get(l:sym, 'kind', 0), '[Sym]')
        call add(l:out, {
            \ 'text': printf('%-6s %s  :%d', l:tag, l:full, l:lnum),
            \ 'file': a:file,
            \ 'lnum': l:lnum,
            \ 'col': l:col,
            \ 'name': l:full,
            \ })
        if has_key(l:sym, 'children') && type(l:sym.children) == v:t_list
            call extend(l:out, s:flatten_doc_symbols(l:sym.children, l:full, a:file))
        endif
    endfor
    return l:out
endfunction

function! s:open_symbol_item(item) abort
    if type(a:item) != v:t_dict | return | endif
    let l:file = get(a:item, 'file', '')
    if !empty(l:file)
        call wplus#util#goto_edit_window()
        if fnamemodify(bufname('%'), ':p') !=# fnamemodify(l:file, ':p')
            execute 'edit ' . fnameescape(l:file)
        endif
    endif
    let l:lnum = max([1, get(a:item, 'lnum', 1)])
    let l:col = max([1, get(a:item, 'col', 1)])
    call cursor(l:lnum, l:col)
    normal! zz
endfunction

function! wplus#lsp#doc_symbols() abort
    let l:buf = bufnr('%')
    let l:file = expand('%:p')
    let l:syms = wplus#lsp#get_symbols(l:buf)
    if empty(l:syms)
        let l:ft = &filetype
        if !has_key(s:servers, l:ft) || !s:supports(l:ft, 'textDocument/documentSymbol')
            call wplus#util#warn_msg('lsp', 'Document symbols unavailable')
            return
        endif
        let s:pending_doc_symbols_buf = l:buf
        call wplus#lsp#request_document_symbols(l:buf)
        return
    endif
    let l:items = s:flatten_doc_symbols(l:syms, '', l:file)
    if empty(l:items)
        call wplus#util#info_msg('lsp', 'No document symbols found')
        return
    endif
    if has('popupwin') && get(g:, 'wplus_finder_enabled', 1) && exists('*wplus#finder#open')
        call wplus#finder#open(l:items, function('s:open_symbol_item'), 'Document Symbols', {'preview': 1})
    else
        call setqflist(map(copy(l:items), "{'filename': v:val.file, 'lnum': v:val.lnum, 'col': v:val.col, 'text': v:val.text}"))
        botright copen
    endif
endfunction

function! s:sym_range(sym) abort
    if type(a:sym) != v:t_dict | return {} | endif
    if has_key(a:sym, 'range') && type(a:sym.range) == v:t_dict
        return a:sym.range
    endif
    let l:loc = get(a:sym, 'location', {})
    return type(l:loc) == v:t_dict && type(get(l:loc, 'range', {})) == v:t_dict ? l:loc.range : {}
endfunction

function! s:line_in_sym(range, lnum) abort
    if empty(a:range) | return 0 | endif
    let l:s = get(get(a:range, 'start', {}), 'line', -1) + 1
    let l:e = get(get(a:range, 'end', {}), 'line', -1) + 1
    return l:s > 0 && a:lnum >= l:s && a:lnum <= l:e
endfunction

function! s:find_symbol_path(symbols, lnum) abort
    if type(a:symbols) != v:t_list | return [] | endif
    let l:best = []
    for l:sym in a:symbols
        let l:range = s:sym_range(l:sym)
        if !s:line_in_sym(l:range, a:lnum) | continue | endif
        let l:name = get(l:sym, 'name', '')
        if empty(l:name) | continue | endif
        let l:cand = [l:name]
        if has_key(l:sym, 'children') && type(l:sym.children) == v:t_list
            let l:sub = s:find_symbol_path(l:sym.children, a:lnum)
            if !empty(l:sub)
                call extend(l:cand, l:sub)
            endif
        endif
        if len(l:cand) >= len(l:best)
            let l:best = l:cand
        endif
    endfor
    return l:best
endfunction

function! wplus#lsp#breadcrumb(...) abort
    let l:buf = a:0 >= 1 && a:1 > 0 ? a:1 : bufnr('%')
    let l:lnum = a:0 >= 2 && a:2 > 0 ? a:2 : line('.')
    let l:syms = wplus#lsp#get_symbols(l:buf)
    if empty(l:syms) | return '' | endif
    return join(s:find_symbol_path(l:syms, l:lnum), ' › ')
endfunction

function! wplus#lsp#workspace_symbols(query) abort
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    if !s:supports(l:ft, 'workspace/symbol') | return | endif
    call s:send(l:ft, 'workspace/symbol', {'query': a:query}, 0, 1)
endfunction

function! s:workspace_symbols_to_qf(result) abort
    let l:qf = []
    for l:sym in a:result
        let l:loc = get(l:sym, 'location', {})
        let l:uri = get(l:loc, 'uri', '')
        let l:range = get(l:loc, 'range', {})
        if empty(l:uri) || empty(l:range) | continue | endif
        let l:lnum = l:range.start.line + 1
        call add(l:qf, {
            \ 'filename': s:decode_uri_path(l:uri),
            \ 'lnum': l:lnum,
            \ 'col': s:uri_col(l:uri, l:lnum, l:range.start.character),
            \ 'text': get(l:sym, 'name', ''),
            \ })
    endfor
    return l:qf
endfunction

function! s:show_workspace_symbols(result) abort
    if empty(a:result) | return | endif
    let l:qf = s:workspace_symbols_to_qf(a:result)
    if empty(l:qf) | return | endif
    call setqflist(l:qf)
    if has('popupwin') && get(g:, 'wplus_finder_enabled', 1) && exists('*wplus#finder#open')
        let l:items = map(copy(l:qf), "{
            \ 'text': printf('%s  %s:%d', v:val.text, fnamemodify(v:val.filename, ':.'), v:val.lnum),
            \ 'file': v:val.filename,
            \ 'lnum': v:val.lnum,
            \ 'col': v:val.col,
            \ }")
        call wplus#finder#open(l:items, function('s:open_symbol_item'), 'Workspace Symbols', {'preview': 1})
    else
        botright copen
    endif
endfunction

" ── Semantic tokens ─────────────────────────────────────────────────────────

" Decode the flat delta-encoded LSP semantic token array into a list of
" {lnum, col, length, type, modifiers} with 1-based lnum/col.
function! s:decode_semantic_tokens(data) abort
    let l:tokens = []
    let l:prev_line = 0
    let l:prev_start = 0
    let l:i = 0
    let l:len = len(a:data)
    while l:i + 4 < l:len
        let l:delta_line = a:data[l:i]
        let l:delta_start = a:data[l:i + 1]
        let l:prev_line += l:delta_line
        if l:delta_line == 0
            let l:prev_start += l:delta_start
        else
            let l:prev_start = l:delta_start
        endif
        call add(l:tokens, {
            \ 'lnum': l:prev_line + 1,
            \ 'col': l:prev_start + 1,
            \ 'length': a:data[l:i + 2],
            \ 'type': a:data[l:i + 3],
            \ 'modifiers': a:data[l:i + 4],
            \ })
        let l:i += 5
    endwhile
    return l:tokens
endfunction

" Get (creating if needed) a textprop type that highlights with a:group.
function! s:semantic_prop_type(group) abort
    let l:name = 'WplusSemantic' . substitute(a:group, '\W', '', 'g')
    if empty(prop_type_get(l:name))
        silent! call prop_type_add(l:name, {'highlight': a:group})
    endif
    return l:name
endfunction

function! s:show_semantic_tokens(result, ...) abort
    if !has('textprop') || empty(a:result) | return | endif
    let l:req = a:0 ? a:1 : {}
    let l:bufnr = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if l:bufnr <= 0 || !bufloaded(l:bufnr) | return | endif
    for l:pt in keys(s:semantic_prop_types)
        silent! call prop_remove({'type': l:pt, 'bufnr': l:bufnr, 'all': v:true})
    endfor
    let l:data = type(a:result) == v:t_dict ? get(a:result, 'data', []) : a:result
    if type(l:data) != v:t_list | return | endif
    let l:tokens = s:decode_semantic_tokens(l:data)
    let l:buf_lines = getbufline(l:bufnr, 1, '$')
    let l:max_lnum = len(l:buf_lines)
    for l:t in l:tokens
        if l:t.lnum < 1 || l:t.lnum > l:max_lnum | continue | endif
        let l:line_text = l:buf_lines[l:t.lnum - 1]
        let l:start_col = s:lsp_character_to_col(l:line_text, l:t.col - 1)
        let l:end_col = s:lsp_character_to_col(l:line_text, (l:t.col - 1) + l:t.length)
        let l:byte_len = max([1, l:end_col - l:start_col])
        let l:group = get(s:token_type_hl, l:t.type, 'Identifier')
        let l:pt = s:semantic_prop_type(l:group)
        let s:semantic_prop_types[l:pt] = 1
        silent! call prop_add(l:t.lnum, l:start_col, {
            \ 'bufnr': l:bufnr,
            \ 'length': l:byte_len,
            \ 'type': l:pt,
            \ })
    endfor
endfunction

function! wplus#lsp#request_semantic_tokens() abort
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    if !s:supports(l:ft, 'textDocument/semanticTokens', 1) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call s:send(l:ft, 'textDocument/semanticTokens/full', {'textDocument': {'uri': l:uri}})
endfunction

" ── Document links ─────────────────────────────────────────────────────────

function! wplus#lsp#request_document_links() abort
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    if !s:supports(l:ft, 'textDocument/documentLink', 1) | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call s:send(l:ft, 'textDocument/documentLink', {'textDocument': {'uri': l:uri}})
endfunction

function! s:store_document_links(result, ...) abort
    let l:req = a:0 ? a:1 : {}
    let l:bufnr = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if l:bufnr > 0 && bufexists(l:bufnr)
        call setbufvar(l:bufnr, 'wplus_lsp_document_links', type(a:result) == v:t_list ? a:result : [])
    endif
endfunction

" Find the document link whose range contains (lnum, col), 1-based byte column.
function! s:find_document_link_at(links, lnum, col, ...) abort
    let l:bufnr = a:0 ? a:1 : -1
    for l:link in a:links
        let l:range = get(l:link, 'range', {})
        if empty(l:range) | continue | endif
        let l:sl = l:range.start.line + 1
        let l:el = l:range.end.line + 1
        let l:sc = l:bufnr > 0 ? s:lsp_character_to_col(get(getbufline(l:bufnr, l:sl), 0, ''), l:range.start.character) : l:range.start.character + 1
        let l:ec = l:bufnr > 0 ? s:lsp_character_to_col(get(getbufline(l:bufnr, l:el), 0, ''), l:range.end.character) : l:range.end.character + 1
        if a:lnum < l:sl || a:lnum > l:el | continue | endif
        if a:lnum == l:sl && a:col < l:sc | continue | endif
        if a:lnum == l:el && a:col > l:ec | continue | endif
        return l:link
    endfor
    return {}
endfunction

function! s:open_link_target(target) abort
    if a:target =~# '^file://'
        execute 'edit ' . fnameescape(s:decode_uri_path(a:target))
    elseif a:target =~# '^https\?://'
        if exists('*netrw#BrowseX')
            call netrw#BrowseX(a:target, 0)
        else
            call wplus#util#warn_msg('lsp', 'no browser available to open ' . a:target)
        endif
    else
        call wplus#util#warn_msg('lsp', 'unsupported link target: ' . a:target)
    endif
endfunction

function! wplus#lsp#open_document_link() abort
    let l:links = get(b:, 'wplus_lsp_document_links', [])
    let l:link = s:find_document_link_at(l:links, line('.'), col('.'), bufnr('%'))
    if empty(l:link)
        call wplus#util#info_msg('lsp', 'no document link at cursor')
        return
    endif
    call s:open_link_target(get(l:link, 'target', ''))
endfunction

" ── Call hierarchy ────────────────────────────────────────────────────────

" Request call hierarchy for the symbol under the cursor. a:mode is
" 'incoming' (who calls this) or 'outgoing' (what this calls).
function! wplus#lsp#call_hierarchy(mode) abort
    let l:ft = &filetype
    if !has_key(s:servers, l:ft) | return | endif
    if !s:supports(l:ft, 'textDocument/prepareCallHierarchy') | return | endif
    let l:uri = s:get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call s:send(l:ft, 'textDocument/prepareCallHierarchy', {'textDocument': {'uri': l:uri}, 'position': s:cursor_lsp_position()}, 0, 1, a:mode)
endfunction

function! s:on_prepare_call_hierarchy(ft, mode, result) abort
    if empty(a:result) | return | endif
    let l:item = type(a:result) == v:t_list ? a:result[0] : a:result
    if type(l:item) != v:t_dict | return | endif
    let l:method = a:mode ==# 'outgoing' ? 'callHierarchy/outgoingCalls' : 'callHierarchy/incomingCalls'
    call s:send(a:ft, l:method, {'item': l:item}, 0, 1, a:mode)
endfunction

" Incoming calls: navigate to the call site (first fromRange).
function! s:incoming_calls_to_qf(result) abort
    let l:qf = []
    for l:call in a:result
        let l:from = get(l:call, 'from', {})
        let l:ranges = get(l:call, 'fromRanges', [])
        if empty(l:from) || empty(l:ranges) | continue | endif
        let l:r = l:ranges[0]
        call add(l:qf, {
            \ 'filename': s:decode_uri_path(get(l:from, 'uri', '')),
            \ 'lnum': l:r.start.line + 1,
            \ 'col': l:r.start.character + 1,
            \ 'text': get(l:from, 'name', ''),
            \ })
    endfor
    return l:qf
endfunction

" Outgoing calls: navigate to the callee definition (selectionRange).
function! s:outgoing_calls_to_qf(result) abort
    let l:qf = []
    for l:call in a:result
        let l:to = get(l:call, 'to', {})
        if empty(l:to) | continue | endif
        let l:sel = get(l:to, 'selectionRange', {})
        if empty(l:sel) | continue | endif
        call add(l:qf, {
            \ 'filename': s:decode_uri_path(get(l:to, 'uri', '')),
            \ 'lnum': l:sel.start.line + 1,
            \ 'col': l:sel.start.character + 1,
            \ 'text': get(l:to, 'name', ''),
            \ })
    endfor
    return l:qf
endfunction

function! s:show_call_hierarchy(result, mode) abort
    let l:qf = a:mode ==# 'outgoing' ? s:outgoing_calls_to_qf(a:result) : s:incoming_calls_to_qf(a:result)
    if empty(l:qf)
        call wplus#util#info_msg('lsp', 'No ' . a:mode . ' calls found')
        return
    endif
    call setqflist(l:qf)
    botright copen
endfunction

function! wplus#lsp#get_symbols(bufnr) abort
    let l:buf = a:bufnr == 0 ? bufnr('%') : a:bufnr
    let l:uri = s:get_buf_uri(l:buf)
    return get(s:symbol_cache, l:uri, [])
endfunction

function! wplus#lsp#request_fold_ranges(...) abort
    let l:buf = a:0 >= 1 && a:1 != 0 ? a:1 : bufnr('%')
    let l:ft = getbufvar(l:buf, '&filetype', '')
    if !s:supports(l:ft, 'textDocument/foldingRange') | return | endif
    let l:uri = s:get_buf_uri(l:buf)
    if empty(l:uri) | return | endif
    call s:send(l:ft, 'textDocument/foldingRange', {'textDocument': {'uri': l:uri}})
endfunction

function! s:apply_hover_translation(context, response) abort
    if s:hover_translation isnot a:context | return | endif
    let s:hover_translation = {}
    if g:wplus_lsp_hover_translate isnot# 1 || !get(g:, 'wplus_ai_enabled', 1)
        \ || [win_getid(), bufnr('%'), b:changedtick, getpos('.')] != a:context.location
        \ || empty(popup_getpos(s:hover_winid))
        call s:log(&filetype, 'HOVER_SKIP', 'translation dropped: popup closed or buffer/cursor changed')
        return
    endif
    let l:lines = wplus#lsp#hover#apply(s:hover_lines, a:context.spans, a:context.offset, a:response)
    if empty(l:lines)
        call s:log(&filetype, 'HOVER_SKIP', 'translation rejected: response is not a matching JSON string array')
        return
    endif
    let s:hover_lines = l:lines
    call popup_settext(s:hover_winid, s:hover_lines)
endfunction

function! s:translate_hover(content, offset) abort
    if empty(a:content.spans)
        call s:log(&filetype, 'HOVER_SKIP', 'translation skipped: no prose span in the hover body')
        return
    endif
    if wplus#ai#security#is_sensitive_hover(join(a:content.lines, "\n"))
        call s:log(&filetype, 'HOVER_SKIP', 'translation blocked: secret file name or credential-like hover text')
        return
    endif
    let l:context = {
        \ 'location': [win_getid(), bufnr('%'), b:changedtick, getpos('.')],
        \ 'spans': a:content.spans,
        \ 'offset': a:offset,
        \ }
    let s:hover_translation = l:context
    let l:fragments = map(copy(a:content.spans), 'v:val.text')
    let l:context.request = wplus#ai#translate_hover(l:fragments, function('s:apply_hover_translation', [l:context]))
    if empty(l:context.request)
        call s:log(&filetype, 'HOVER_SKIP', 'translation not started: AI disabled, provider model/key missing, or request rejected')
    endif
endfunction

function! s:show_hover(result, is_auto, server) abort
    if a:is_auto
        if mode(1) !=# 'n' | return | endif
        if exists('*popup_list')
            let l:others = filter(popup_list(), 'v:val != s:hover_winid')
            if !empty(l:others) | return | endif
        endif
    endif
    if type(a:result) != v:t_dict || !has_key(a:result, 'contents') | return | endif
    let l:translate = g:wplus_lsp_hover_translate is# 1 && get(g:, 'wplus_ai_enabled', 1)
    let l:content = wplus#lsp#hover#content(a:result.contents, l:translate, &l:filetype, a:server)
    let l:lines = l:content.lines
    if empty(l:lines) | return | endif
    let l:line_diags = get(get(b:, 'wplus_lsp_diags', {}), line('.'), [])
    if !empty(l:line_diags)
        let l:diag_header = []
        for l:d in l:line_diags
            let l:st = s:diag_style(get(l:d, 'sev', 4))
            let l:first = trim(get(split(get(l:d, 'msg', ''), "\n"), 0, ''))
            if !empty(l:first)
                call add(l:diag_header, '[' . l:st.label . '] ' . l:first)
            endif
        endfor
        if !empty(l:diag_header)
            call add(l:diag_header, repeat('─', 24))
            let l:lines = l:diag_header + l:lines
        endif
    endif
    call wplus#lsp#close_hover()
    let s:hover_lines = l:lines
    let s:hover_winid = popup_create(l:lines, wplus#util#popup_options({
        \ 'line': 'cursor-1',
        \ 'col': 'cursor',
        \ 'moved': 'any',
        \ 'callback': function('s:on_hover_closed'),
        \ 'maxwidth': min([80, max([30, &columns - 6])]),
        \ 'maxheight': min([20, max([5, &lines - 6])]),
        \ }))
    let s:auto_hover_popup = a:is_auto
    if s:hover_winid > 0 && l:translate
        call s:translate_hover(l:content, len(l:lines) - len(l:content.lines))
    endif
endfunction

function! s:show_signature_help(result, ...) abort
    let l:req = a:0 ? a:1 : {}
    let l:req_buf = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if bufnr('%') != l:req_buf | return | endif
    if type(a:result) != v:t_dict | return | endif
    let l:sigs = get(a:result, 'signatures', [])
    if type(l:sigs) != v:t_list || empty(l:sigs) | return | endif
    let l:raw_idx = get(a:result, 'activeSignature', 0)
    let l:idx = type(l:raw_idx) == v:t_number ? max([0, min([l:raw_idx, len(l:sigs) - 1])]) : 0
    let l:sig = l:sigs[l:idx]
    if type(l:sig) != v:t_dict || type(get(l:sig, 'label', v:null)) != v:t_string | return | endif
    let l:lines = [l:sig.label]
    if has_key(l:sig, 'documentation')
        let l:raw_doc = l:sig.documentation
        let l:doc = type(l:raw_doc) == v:t_string ? l:raw_doc : (type(l:raw_doc) == v:t_dict && type(get(l:raw_doc, 'value', v:null)) == v:t_string ? l:raw_doc.value : '')
        if !empty(l:doc)
            call extend(l:lines, split(l:doc, "\n"))
        endif
    endif
    call s:close_popup(s:sig_winid)
    let s:sig_winid = popup_create(l:lines, wplus#util#popup_options({'line': 'cursor+1', 'col': 'cursor', 'moved': 'any'}))
endfunction

function! s:close_popup(winid) abort
    if a:winid != -1 && popup_getoptions(a:winid) != {}
        call popup_close(a:winid)
    endif
endfunction

function! s:goto_location(result) abort
    if empty(a:result) | return | endif
    let l:loc = type(a:result) == v:t_list ? a:result[0] : a:result
    let l:uri = get(l:loc, 'uri', get(l:loc, 'targetUri', ''))
    let l:range = get(l:loc, 'range', get(l:loc, 'targetSelectionRange', {}))
    if empty(l:uri) || empty(l:range) | return | endif
    let l:path = s:decode_uri_path(l:uri)
    let l:split = get(g:, 'wplus_lsp_definition_split', 0)
    if l:split == 1
        execute 'split ' . fnameescape(l:path)
    elseif l:split == 2
        execute 'vsplit ' . fnameescape(l:path)
    elseif l:split == 3
        execute 'tabedit ' . fnameescape(l:path)
    else
        execute 'edit ' . fnameescape(l:path)
    endif
    let l:lnum = max([1, l:range.start.line + 1])
    let l:col = s:lsp_character_to_col(getline(l:lnum), l:range.start.character)
    call cursor(l:lnum, l:col)
endfunction

function! s:show_references(result) abort
    if empty(a:result) | return | endif
    let l:qflist = []
    for l:ref in a:result
        let l:filename = s:decode_uri_path(l:ref.uri)
        let l:lnum = l:ref.range.start.line + 1
        call add(l:qflist, {
            \ 'filename': l:filename,
            \ 'lnum': l:lnum,
            \ 'col': s:uri_col(l:ref.uri, l:lnum, l:ref.range.start.character),
            \ 'text': s:read_location_text(l:ref.uri, l:lnum),
            \ })
    endfor
    call setqflist(l:qflist)
    botright copen
endfunction

function! s:completion_context_valid(req) abort
    if type(a:req) != v:t_dict || mode() !~# '^i' | return 0 | endif
    let l:buf = get(a:req, 'bufnr', -1)
    let l:uri = get(a:req, 'uri', '')
    if l:buf <= 0 || bufnr('%') != l:buf || !bufloaded(l:buf) || empty(l:uri)
        return 0
    endif
    if s:get_buf_uri(l:buf) !=# l:uri
        return 0
    endif
    if getbufvar(l:buf, 'changedtick', -1) != get(a:req, 'changedtick', -2)
        return 0
    endif
    if line('.') != get(a:req, 'lnum', -1) || col('.') != get(a:req, 'col', -1)
        return 0
    endif
    if get(a:req, 'tag', '') ==# 'auto' && !s:completion_input_available()
        return 0
    endif
    return !pumvisible()
endfunction

function! s:completion_item_text(item) abort
    if type(a:item) != v:t_dict | return '' | endif
    let l:edit = get(a:item, 'textEdit', {})
    if type(l:edit) == v:t_dict && has_key(l:edit, 'newText')
        return l:edit.newText
    endif
    return get(a:item, 'insertText', get(a:item, 'label', ''))
endfunction

function! s:utf16_len(text) abort
    if strlen(a:text) == strchars(a:text)
        return strlen(a:text)
    endif
    let l:units = 0
    for l:char in split(a:text, '\zs')
        let l:units += char2nr(l:char) > 0xffff ? 2 : 1
    endfor
    return l:units
endfunction

function! s:col_to_lsp_character(text, byte_col) abort
    if a:byte_col <= 1
        return 0
    endif
    return s:utf16_len(strpart(a:text, 0, a:byte_col - 1))
endfunction

function! s:cursor_lsp_position(...) abort
    let l:pos = a:0 > 0 ? a:1 : getcurpos()
    return {'line': l:pos[1] - 1, 'character': s:col_to_lsp_character(getline(l:pos[1]), l:pos[2])}
endfunction

function! s:uri_col(uri, lnum, character) abort
    let l:path = s:decode_uri_path(a:uri)
    let l:buf = bufnr(l:path)
    let l:text = l:buf != -1 && bufloaded(l:buf)
        \ ? get(getbufline(l:buf, a:lnum), 0, '')
        \ : s:read_location_text(a:uri, a:lnum)
    return empty(l:text) ? a:character + 1 : s:lsp_character_to_col(l:text, a:character)
endfunction

" Return the byte-based Vim column for an LSP UTF-16 character offset.
" ASCII source is the common case, but this prevents completion from starting
" in the middle of a multibyte identifier.
function! s:lsp_character_to_col(text, character) abort
    if strlen(a:text) == strchars(a:text)
        return min([strlen(a:text), max([0, a:character])]) + 1
    endif
    let l:units = 0
    let l:bytes = 0
    for l:char in split(a:text, '\zs')
        if l:units >= a:character | break | endif
        let l:units += char2nr(l:char) > 0xffff ? 2 : 1
        let l:bytes += strlen(l:char)
    endfor
    return l:bytes + 1
endfunction

function! s:completion_start(items) abort
    let l:line_text = getline('.')
    let l:before = strpart(l:line_text, 0, col('.') - 1)
    let l:kw_start = match(l:before, '\m\k\+$')
    let l:fallback = l:kw_start >= 0 ? l:kw_start : strlen(l:before)
    let l:start = l:fallback
    let l:has_edit = 0
    for l:item in a:items
        let l:edit = type(l:item) == v:t_dict ? get(l:item, 'textEdit', {}) : {}
        if type(l:edit) != v:t_dict | continue | endif
        let l:range = get(l:edit, 'range', get(l:edit, 'insert', {}))
        if type(l:range) != v:t_dict | continue | endif
        let l:position = get(l:range, 'start', {})
        if type(l:position) != v:t_dict || !has_key(l:position, 'character') | continue | endif
        let l:candidate = s:lsp_character_to_col(l:line_text, l:position.character) - 1
        let l:start = l:has_edit ? min([l:start, l:candidate]) : l:candidate
        let l:has_edit = 1
    endfor
    return max([0, l:start])
endfunction

function! s:prepare_completion_completeopt() abort
    if !exists('b:wplus_lsp_saved_completeopt')
        let b:wplus_lsp_saved_completeopt = &l:completeopt
    endif
    let l:opts = split(&l:completeopt, ',')
    for l:req_opt in ['menuone', 'noinsert', 'noselect']
        if index(l:opts, l:req_opt) < 0
            call add(l:opts, l:req_opt)
        endif
    endfor
    let &l:completeopt = join(l:opts, ',')
endfunction

function! s:restore_completion_completeopt() abort
    if exists('b:wplus_lsp_saved_completeopt')
        let &l:completeopt = b:wplus_lsp_saved_completeopt
        unlet b:wplus_lsp_saved_completeopt
    endif
endfunction

function! s:format_completion_matches(items) abort
    let l:kind_map = {1: 'v', 2: 'f', 3: 'm', 4: 'f', 5: 'f', 6: 'c', 7: 'i', 8: 's', 9: 'm', 10: 'p', 11: 'u', 12: 'e', 13: 'k', 14: 's', 15: 's'}
    let l:indexed = []
    let l:idx = 0
    for l:item in a:items
        let l:word = s:completion_item_text(l:item)
        if empty(l:word)
            let l:idx += 1
            continue
        endif
        let l:sort_key = get(l:item, 'sortText', get(l:item, 'label', l:word))
        call add(l:indexed, {'sort_key': l:sort_key, 'word': l:word, 'abbr': get(l:item, 'label', l:word), 'kind': get(l:kind_map, get(l:item, 'kind', 0), 't'), 'menu': get(l:item, 'detail', ''), 'user_data': string(l:idx)})
        let l:idx += 1
    endfor
    " Sort items by sortText/label
    call sort(l:indexed, {a, b -> a.sort_key ==# b.sort_key ? 0 : (a.sort_key ># b.sort_key ? 1 : -1)})

    " Deduplicate by word and abbr while preserving sorted order
    let l:seen = {}
    let l:matches = []
    for l:entry in l:indexed
        let l:key = l:entry.word . "\t" . l:entry.abbr
        if !has_key(l:seen, l:key)
            let l:seen[l:key] = 1
            call add(l:matches, {'word': l:entry.word, 'abbr': l:entry.abbr, 'kind': l:entry.kind, 'menu': l:entry.menu, 'user_data': l:entry.user_data})
        endif
    endfor
    return l:matches
endfunction

function! s:show_completion(result, req) abort
    if empty(a:result) || !s:completion_context_valid(a:req) | return | endif
    if exists('*wplus#ai#suggest#has_suggestion') && wplus#ai#suggest#has_suggestion()
        return
    endif
    let l:items = type(a:result) == v:t_list ? a:result : get(a:result, 'items', [])
    if empty(l:items) | return | endif
    let l:matches = s:format_completion_matches(l:items)
    if empty(l:matches) | return | endif
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_auto', get(a:req, 'tag', '') ==# 'auto')
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_tick', b:changedtick)
    " Keep the raw items so CompleteDone can re-parse snippet insertText.
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_items', l:items)
    let l:completion_start = s:completion_start(l:items)
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_start', l:completion_start)
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_start_line', line('.'))
    call setbufvar(bufnr('%'), 'wplus_lsp_completion_start_col', l:completion_start)
    call s:prepare_completion_completeopt()
    call complete(get(b:, 'wplus_lsp_completion_start', col('.') - 1) + 1, l:matches)
endfunction

" ── Snippet support ─────────────────────────────────────────────────────────

" Parse an LSP snippet string into an ordered list of segments:
"   {'type': 'text', 'text': '...'}
"   {'type': 'stop', 'index': N, 'placeholder': '...'}
" Handles $N, ${N}, ${N:placeholder}, $0, and \${ escapes.
function! s:parse_snippet(snippet) abort
    let l:segs = []
    let l:text = ''
    let l:i = 0
    let l:len = len(a:snippet)
    while l:i < l:len
        let l:c = a:snippet[l:i]
        if l:c ==# '\' && l:i + 1 < l:len && a:snippet[l:i + 1] ==# '$'
            let l:text .= '$'
            let l:i += 2
            continue
        endif
        if l:c ==# '$'
            if !empty(l:text)
                call add(l:segs, {'type': 'text', 'text': l:text})
                let l:text = ''
            endif
            let l:j = l:i + 1
            if l:j < l:len && a:snippet[l:j] ==# '{'
                let l:close = stridx(a:snippet, '}', l:j)
                if l:close == -1
                    let l:text .= a:snippet[l:i :]
                    break
                endif
                let l:inner = a:snippet[l:j + 1 : l:close - 1]
                let l:colon = stridx(l:inner, ':')
                if l:colon == -1
                    call add(l:segs, {'type': 'stop', 'index': str2nr(l:inner), 'placeholder': ''})
                else
                    call add(l:segs, {'type': 'stop', 'index': str2nr(strpart(l:inner, 0, l:colon)), 'placeholder': strpart(l:inner, l:colon + 1)})
                endif
                let l:i = l:close + 1
            else
                while l:j < l:len && a:snippet[l:j] =~# '\d'
                    let l:j += 1
                endwhile
                if l:j > l:i + 1
                    call add(l:segs, {'type': 'stop', 'index': str2nr(a:snippet[l:i + 1 : l:j - 1]), 'placeholder': ''})
                    let l:i = l:j
                else
                    let l:text .= '$'
                    let l:i += 1
                endif
            endif
            continue
        endif
        let l:text .= l:c
        let l:i += 1
    endwhile
    if !empty(l:text)
        call add(l:segs, {'type': 'text', 'text': l:text})
    endif
    return l:segs
endfunction

" Insert text at (lnum, col), handling embedded newlines.
function! s:insert_text_at(lnum, col, text) abort
    let l:lines = split(a:text, "\n", 1)
    let l:cur = getline(a:lnum)
    let l:prefix = a:col > 1 ? l:cur[: a:col - 2] : ''
    let l:suffix = a:col <= len(l:cur) ? l:cur[a:col - 1 :] : ''
    if len(l:lines) == 1
        call setline(a:lnum, l:prefix . l:lines[0] . l:suffix)
    else
        call setline(a:lnum, l:prefix . l:lines[0])
        call append(a:lnum, l:lines[1 : -2] + [l:lines[-1] . l:suffix])
    endif
endfunction

" Advance a (lnum, col) position past a chunk of text.
function! s:advance_pos(lnum, col, text) abort
    let l:lines = split(a:text, "\n", 1)
    if len(l:lines) == 1
        return [a:lnum, a:col + len(l:lines[0])]
    endif
    return [a:lnum + len(l:lines) - 1, len(l:lines[-1]) + 1]
endfunction

" Insert parsed snippet segments at the current cursor, returning the list of
" tab stops (each {index, lnum, col, placeholder}).
function! s:insert_snippet(segs) abort
    let l:stops = []
    let l:lnum = line('.')
    let l:col = col('.')
    for l:seg in a:segs
        if l:seg.type ==# 'text'
            call s:insert_text_at(l:lnum, l:col, l:seg.text)
            let [l:lnum, l:col] = s:advance_pos(l:lnum, l:col, l:seg.text)
        else
            call add(l:stops, {'index': l:seg.index, 'lnum': l:lnum, 'col': l:col, 'placeholder': l:seg.placeholder})
            if !empty(l:seg.placeholder)
                call s:insert_text_at(l:lnum, l:col, l:seg.placeholder)
                let l:col += len(l:seg.placeholder)
            endif
        endif
    endfor
    return l:stops
endfunction

" Move the cursor to a stop, selecting its placeholder so typing replaces it.
function! s:snippet_goto(stop) abort
    call cursor(a:stop.lnum, a:stop.col)
    if !empty(a:stop.placeholder)
        " Visual mode already selects the character under the cursor. Move
        " only len-1 times; len l used to include one character after the
        " placeholder and made typing replace surrounding code.
        let l:count = strchars(a:stop.placeholder)
        if l:count > 1
            execute 'normal! v' . (l:count - 1) . 'l'
        else
            normal! v
        endif
    endif
endfunction

function! s:snippet_clear() abort
    let l:was_active = get(b:, 'wplus_lsp_snippet_active', 0)
    silent! unlet b:wplus_lsp_snippet_stops
    silent! unlet b:wplus_lsp_snippet_pos
    silent! unlet b:wplus_lsp_snippet_active
    if l:was_active
        silent! execute 'iunmap <buffer> <Tab>'
        silent! execute 'iunmap <buffer> <S-Tab>'
    endif
endfunction

function! wplus#lsp#snippet_tab() abort
    if !get(b:, 'wplus_lsp_snippet_active', 0) | return "\<Tab>" | endif
    let l:stops = get(b:, 'wplus_lsp_snippet_stops', [])
    let l:pos = get(b:, 'wplus_lsp_snippet_pos', 0)
    if l:pos >= len(l:stops) - 1
        call s:snippet_clear()
        return "\<Tab>"
    endif
    let l:pos += 1
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_pos', l:pos)
    call s:snippet_goto(l:stops[l:pos])
    return ''
endfunction

function! wplus#lsp#snippet_shift_tab() abort
    if !get(b:, 'wplus_lsp_snippet_active', 0) | return "\<S-Tab>" | endif
    let l:stops = get(b:, 'wplus_lsp_snippet_stops', [])
    let l:pos = get(b:, 'wplus_lsp_snippet_pos', 0)
    if l:pos <= 0 | return "\<S-Tab>" | endif
    let l:pos -= 1
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_pos', l:pos)
    call s:snippet_goto(l:stops[l:pos])
    return ''
endfunction

" Replace the just-inserted completion word with a parsed snippet and arm
" tab-stop navigation. Called from CompleteDone.
function! s:apply_snippet(snippet) abort
    let l:segs = s:parse_snippet(a:snippet)
    let l:word = get(v:completed_item, 'word', '')
    let l:lnum = get(b:, 'wplus_lsp_completion_start_line', line('.'))
    let l:col = get(b:, 'wplus_lsp_completion_start_col', 0) + 1
    if empty(l:word)
        let l:lnum = line('.')
        let l:col = max([1, col('.') - strlen(a:snippet)])
    else
        " CompleteDone may leave a multiline snippet on several lines. Remove
        " the exact inserted range, not just bytes on the final line.
        let l:word_lines = split(l:word, "\n", 1)
        let l:end_line = l:lnum + len(l:word_lines) - 1
        let l:end_col = len(l:word_lines) == 1 ? l:col + strlen(l:word_lines[0]) : strlen(l:word_lines[-1]) + 1
        let l:start_text = getline(l:lnum)
        let l:end_text = getline(l:end_line)
        let l:prefix = strpart(l:start_text, 0, l:col - 1)
        let l:suffix = strpart(l:end_text, l:end_col - 1)
        if l:end_line > l:lnum
            call deletebufline(bufnr('%'), l:lnum + 1, l:end_line)
        endif
        call setline(l:lnum, l:prefix . l:suffix)
        call cursor(l:lnum, l:col)
    endif
    let l:stops = s:insert_snippet(l:segs)
    if empty(l:stops)
        return
    endif
    " Order stops by index, with the final $0 stop last.
    call sort(l:stops, {a, b -> a.index == 0 ? 1 : (b.index == 0 ? -1 : a.index - b.index)})
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_stops', l:stops)
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_pos', 0)
    call setbufvar(bufnr('%'), 'wplus_lsp_snippet_active', 1)
    inoremap <buffer> <expr> <Tab>   wplus#lsp#snippet_tab()
    inoremap <buffer> <expr> <S-Tab> wplus#lsp#snippet_shift_tab()
    call s:snippet_goto(l:stops[0])
endfunction

function! s:on_complete_done() abort
    call s:restore_completion_completeopt()
    let l:item = get(v:, 'completed_item', {})
    let l:items = get(b:, 'wplus_lsp_completion_items', [])
    if empty(l:item) || empty(l:items)
        silent! unlet b:wplus_lsp_completion_items b:wplus_lsp_completion_start b:wplus_lsp_completion_start_line b:wplus_lsp_completion_start_col
        return
    endif
    let l:word = get(l:item, 'word', '')
    let l:raw = {}
    let l:index = get(l:item, 'user_data', '')
    if type(l:index) == v:t_string && l:index =~# '^\d\+$'
        let l:raw = get(l:items, str2nr(l:index), {})
    endif
    if empty(l:raw)
        for l:candidate in l:items
            if s:completion_item_text(l:candidate) ==# l:word
                let l:raw = l:candidate
                break
            endif
        endfor
    endif
    if !empty(l:raw)
        let l:raw_word = s:completion_item_text(l:raw)
        if get(l:raw, 'insertTextFormat', 1) == 2 && !empty(l:raw_word)
            call s:apply_snippet(l:raw_word)
        endif
        let l:additional = get(l:raw, 'additionalTextEdits', [])
        if type(l:additional) == v:t_list && !empty(l:additional)
            let l:path = s:decode_uri_path(s:get_buf_uri(bufnr('%')))
            call s:apply_text_edits(l:path, l:additional)
        endif
    endif
    silent! unlet b:wplus_lsp_completion_items b:wplus_lsp_completion_start b:wplus_lsp_completion_start_line b:wplus_lsp_completion_start_col
endfunction

function! s:apply_workspace_edit(edit) abort
    if type(a:edit) != v:t_dict || empty(a:edit) | return | endif
    let l:doc_changes = get(a:edit, 'documentChanges', v:null)
    if type(l:doc_changes) == v:t_list
        for l:change in l:doc_changes
            if type(l:change) == v:t_dict && type(get(l:change, 'textDocument', v:null)) == v:t_dict
                call s:apply_text_edits(s:decode_uri_path(l:change.textDocument.uri), get(l:change, 'edits', []))
            endif
        endfor
    elseif type(get(a:edit, 'changes', v:null)) == v:t_dict
        for [l:uri, l:edits] in items(a:edit.changes)
            call s:apply_text_edits(s:decode_uri_path(l:uri), l:edits)
        endfor
    endif
endfunction

function! s:apply_text_edits(path, edits) abort
    if type(a:edits) != v:t_list || empty(a:edits) | return | endif
    let l:bufnr = wplus#util#ensure_bufloaded(a:path)
    if l:bufnr <= 0 || !bufloaded(l:bufnr) | return | endif
    if !getbufvar(l:bufnr, '&modifiable', 0)
        call wplus#util#warn_msg('lsp', 'skipped edit on nomodifiable buffer: ' . a:path)
        return
    endif

    let l:sorted = sort(copy(a:edits), {a, b ->
        \ a.range.start.line != b.range.start.line
        \   ? b.range.start.line - a.range.start.line
        \   : b.range.start.character - a.range.start.character})

    let l:applied = 0
    for l:e in l:sorted
        if type(l:e) != v:t_dict | continue | endif
        let l:buf_len = len(getbufline(l:bufnr, 1, '$'))
        let l:sl = max([1, l:e.range.start.line + 1])
        let l:sc = l:e.range.start.character
        let l:el = l:e.range.end.line + 1
        let l:ec = l:e.range.end.character

        let l:start_line = l:sl <= l:buf_len ? get(getbufline(l:bufnr, l:sl), 0, '') : ''
        let l:end_line   = l:el == l:sl ? l:start_line : (l:el <= l:buf_len ? get(getbufline(l:bufnr, l:el), 0, '') : '')
        let l:start_byte = max([0, s:lsp_character_to_col(l:start_line, l:sc) - 1])
        let l:end_byte   = max([0, s:lsp_character_to_col(l:end_line, l:ec) - 1])
        let l:prefix = strpart(l:start_line, 0, l:start_byte)
        let l:suffix = strpart(l:end_line, l:end_byte)

        let l:replacement = split(l:prefix . l:e.newText . l:suffix, "\n", 1)
        if l:el > l:buf_len && l:ec == 0 && len(l:replacement) > 1 && empty(l:replacement[-1])
            call remove(l:replacement, -1)
        endif

        if l:applied > 0 && l:bufnr == bufnr('%')
            silent! undojoin
        endif
        let l:applied += 1

        if l:sl > l:buf_len
            call appendbufline(l:bufnr, l:buf_len, l:replacement)
            continue
        endif

        let l:el_clamped = min([l:el, l:buf_len])
        let l:old_count = l:el_clamped - l:sl + 1
        let l:new_count = len(l:replacement)
        let l:common = min([l:old_count, l:new_count])
        if l:common > 0
            call setbufline(l:bufnr, l:sl, l:replacement[: l:common - 1])
        endif
        if l:new_count > l:old_count
            call appendbufline(l:bufnr, l:sl + l:old_count - 1, l:replacement[l:old_count :])
        elseif l:old_count > l:new_count
            call deletebufline(l:bufnr, l:sl + l:new_count, l:el_clamped)
        endif
    endfor
endfunction

function! s:show_code_actions(ft, result) abort
    if type(a:result) != v:t_list || empty(a:result) | return | endif
    let l:actions = a:result
    let l:options = []
    for l:a in l:actions
        call add(l:options, type(l:a) == v:t_string ? l:a : get(l:a, 'title', ''))
    endfor
    call popup_menu(l:options, {
        \ 'callback': {id, idx -> idx > 0 ? s:execute_code_action(a:ft, l:actions[idx - 1]) : 0},
        \ 'title': ' Code Actions ',
        \ })
endfunction

function! s:execute_code_action(ft, action) abort
    if type(a:action) == v:t_dict
        let l:edit = get(a:action, 'edit', v:null)
        if type(l:edit) == v:t_dict
            call s:apply_workspace_edit(l:edit)
        endif
        let l:cmd_val = get(a:action, 'command', v:null)
        if type(l:cmd_val) == v:t_string && !empty(l:cmd_val)
            call s:send(a:ft, 'workspace/executeCommand', {'command': l:cmd_val, 'arguments': []})
        elseif type(l:cmd_val) == v:t_dict && !empty(get(l:cmd_val, 'command', ''))
            call s:send(a:ft, 'workspace/executeCommand', {'command': l:cmd_val.command, 'arguments': get(l:cmd_val, 'arguments', [])})
        endif
    endif
endfunction

function! wplus#lsp#stop(ft) abort
    let l:key = get(s:active_root_keys, a:ft, s:server_key(a:ft, s:project_root()))
    if !has_key(s:root_servers, l:key) | return | endif
    let l:server = s:root_servers[l:key]
    if s:job_running(l:server.job)
        call s:send_on_server(l:key, a:ft, 'shutdown', {})
        call s:send_on_server(l:key, a:ft, 'exit', {}, 1)
        silent! call job_stop(l:server.job)
    endif
    call remove(s:root_servers, l:key)
    if get(s:active_root_keys, a:ft, '') ==# l:key
        if has_key(s:active_root_keys, a:ft) | call remove(s:active_root_keys, a:ft) | endif
        if has_key(s:servers, a:ft) | call remove(s:servers, a:ft) | endif
    endif
endfunction

function! wplus#lsp#stop_all() abort
    for [l:key, l:server] in items(copy(s:root_servers))
        let l:ft = get(l:server, 'ft', '')
        if s:job_running(l:server.job)
            call s:send_on_server(l:key, l:ft, 'shutdown', {})
            call s:send_on_server(l:key, l:ft, 'exit', {}, 1)
            let l:i = 0
            while l:i < 10 && s:job_running(l:server.job)
                sleep 20m
                let l:i += 1
            endwhile
            if s:job_running(l:server.job)
                silent! call job_stop(l:server.job)
            endif
        endif
    endfor
    let s:servers = {}
    let s:root_servers = {}
    let s:active_root_keys = {}
    if s:timeout_timer > 0
        call timer_stop(s:timeout_timer)
        let s:timeout_timer = -1
    endif
    for l:t in values(s:diag_timers)
        silent! call timer_stop(l:t)
    endfor
    let s:diag_timers = {}
    call s:cancel_auto_hover_timer()
    call s:cancel_auto_complete_timer()
    let s:hover_focused = 0
    let s:hover_lines = []
    let s:pending_doc_symbols_buf = -1
endfunction

function! wplus#lsp#restart() abort
    let l:ft = &filetype
    if empty(l:ft)
        call wplus#util#warn_msg('lsp', 'No filetype in current buffer')
        return
    endif
    let l:root = s:project_root()
    let l:key = s:server_key(l:ft, l:root)
    if has_key(s:server_crashes, l:key)
        call remove(s:server_crashes, l:key)
    endif
    call wplus#lsp#stop(l:ft)
    call s:start_server(l:ft)
    call wplus#util#info_msg('lsp', 'Restarted LSP server for ' . l:ft)
endfunction

function! wplus#lsp#info() abort
    let l:ft = &filetype
    let l:root = s:project_root()
    let l:cmd = !empty(l:ft) ? s:resolve_server_config(l:ft, l:root) : []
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
    let l:summary = wplus#lsp#server_summary()
    if empty(l:summary)
        call add(l:lines, '  (none)')
    else
        for l:s in l:summary
            let l:st = l:s.running ? (l:s.initialized ? 'active' : 'starting') : 'stopped'
            let l:srv = get(s:root_servers, l:s.key, {})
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
        silent! execute 'file __WplusLspInfo__'
    endif
    setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted
    setlocal modifiable
    silent %delete _
    call setline(1, l:lines)
    setlocal nomodifiable
    nnoremap <buffer> <silent> q :execute winnr('$') == 1 ? 'enew' : 'close'<CR>
endfunction

function! s:check_request_timeouts(timer) abort
    let l:now = localtime()
    for [l:key, l:server] in items(s:root_servers)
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

function! wplus#lsp#toggle_inlay_hints() abort
    let g:wplus_lsp_inlay_hints = !get(g:, 'wplus_lsp_inlay_hints', 1)
    if g:wplus_lsp_inlay_hints
        call wplus#lsp#request_inlay_hints()
        call wplus#util#info_msg('lsp', 'Inlay hints enabled')
    else
        if has('textprop')
            silent! call prop_remove({'type': 'WplusLspInlay', 'bufnr': bufnr('%'), 'all': v:true})
        endif
        call wplus#util#info_msg('lsp', 'Inlay hints disabled')
    endif
endfunction

function! wplus#lsp#_test_apply_workspace_edit(edit) abort
    call s:apply_workspace_edit(a:edit)
endfunction

function! wplus#lsp#_test_apply_text_edits(path, edits) abort
    call s:apply_text_edits(a:path, a:edits)
endfunction

function! wplus#lsp#_test_supports(ft, method) abort
    return s:supports(a:ft, a:method)
endfunction

function! wplus#lsp#_test_schedule_auto_hover() abort
    call s:start_auto_hover_timer()
endfunction

function! wplus#lsp#_test_cancel_auto_hover() abort
    call s:cancel_auto_hover_timer()
endfunction

function! wplus#lsp#_test_auto_hover_timer() abort
    return s:auto_hover_timer
endfunction

function! wplus#lsp#_test_compute_change_range(old_lines, new_lines) abort
    return s:compute_change_range(a:old_lines, a:new_lines)
endfunction

function! wplus#lsp#_test_auto_complete_enabled(ft) abort
    return s:auto_complete_enabled(a:ft)
endfunction

function! wplus#lsp#_test_completion_context_valid(req) abort
    return s:completion_context_valid(a:req)
endfunction

function! wplus#lsp#_test_insert_changed(buf) abort
    return s:insert_changed(a:buf)
endfunction

function! wplus#lsp#_test_completion_input_available() abort
    return s:completion_input_available()
endfunction

function! wplus#lsp#_test_auto_completion_trigger_available(ft) abort
    return s:auto_completion_trigger_available(a:ft)
endfunction

function! wplus#lsp#_test_completion_item_text(item) abort
    return s:completion_item_text(a:item)
endfunction

function! wplus#lsp#_test_lsp_character_to_col(text, character) abort
    return s:lsp_character_to_col(a:text, a:character)
endfunction

function! wplus#lsp#_test_col_to_lsp_character(text, byte_col) abort
    return s:col_to_lsp_character(a:text, a:byte_col)
endfunction

function! wplus#lsp#_test_show_hover(result, is_auto, ...) abort
    call s:show_hover(a:result, a:is_auto, get(a:000, 0, ''))
endfunction

function! wplus#lsp#_test_hover_winid() abort
    return s:hover_winid
endfunction

function! wplus#lsp#_test_snippet_clear() abort
    call s:snippet_clear()
endfunction

function! wplus#lsp#_test_did_close(bufnr) abort
    call s:did_close(a:bufnr)
endfunction

function! wplus#lsp#_test_parse_snippet(snippet) abort
    return s:parse_snippet(a:snippet)
endfunction

function! wplus#lsp#_test_workspace_symbols_to_qf(result) abort
    return s:workspace_symbols_to_qf(a:result)
endfunction

function! wplus#lsp#_test_decode_semantic_tokens(data) abort
    return s:decode_semantic_tokens(a:data)
endfunction

function! wplus#lsp#_test_flatten_doc_symbols(symbols, file) abort
    return s:flatten_doc_symbols(a:symbols, '', a:file)
endfunction

function! wplus#lsp#_test_set_symbols(bufnr, symbols) abort
    let l:uri = s:get_buf_uri(a:bufnr)
    if !empty(l:uri)
        let s:symbol_cache[l:uri] = a:symbols
    endif
endfunction

function! wplus#lsp#_test_render_virtual_diags(bufnr, diag_map) abort
    call s:define_signs()
    call s:render_virtual_diags(a:bufnr, a:diag_map)
endfunction

function! wplus#lsp#_test_resolve_server_config(ft, root) abort
    return s:resolve_server_config(a:ft, a:root)
endfunction

function! wplus#lsp#_test_language_id(ft) abort
    return s:language_id(a:ft)
endfunction

function! wplus#lsp#_test_find_python_venv(root) abort
    return s:find_python_venv(a:root)
endfunction

function! wplus#lsp#_test_build_server_env(ft, root) abort
    return s:build_server_env(a:ft, a:root)
endfunction

function! wplus#lsp#_test_workspace_configuration_items(ft, python_path, items) abort
    return s:workspace_configuration_items(a:ft, a:python_path, a:items)
endfunction

function! wplus#lsp#_test_get_uri(path) abort
    return s:get_uri(a:path)
endfunction

function! wplus#lsp#_test_decode_uri_path(uri) abort
    return s:decode_uri_path(a:uri)
endfunction

function! wplus#lsp#_test_timeout_timer_id() abort
    return s:timeout_timer
endfunction

function! wplus#lsp#_test_current_server_key() abort
    return getbufvar(bufnr('%'), 'wplus_lsp_server_key', '')
endfunction

function! wplus#lsp#_test_server_count() abort
    return len(s:root_servers)
endfunction

function! wplus#lsp#_test_prepare_rename_valid(result) abort
    return s:prepare_rename_valid(a:result)
endfunction

function! wplus#lsp#_test_rename_preview_lines(edit) abort
    return s:rename_preview_lines(a:edit)
endfunction

function! wplus#lsp#_test_goto_location(result) abort
    call s:goto_location(a:result)
endfunction

function! wplus#lsp#_test_find_organize_imports_action(result) abort
    return s:find_organize_imports_action(a:result)
endfunction

function! wplus#lsp#_test_find_document_link_at(links, lnum, col) abort
    return s:find_document_link_at(a:links, a:lnum, a:col)
endfunction

function! wplus#lsp#_test_incoming_calls_to_qf(result) abort
    return s:incoming_calls_to_qf(a:result)
endfunction

function! wplus#lsp#_test_outgoing_calls_to_qf(result) abort
    return s:outgoing_calls_to_qf(a:result)
endfunction

function! wplus#lsp#_test_prepare_completeopt() abort
    call s:prepare_completion_completeopt()
endfunction

function! wplus#lsp#_test_restore_completeopt() abort
    call s:restore_completion_completeopt()
endfunction

function! wplus#lsp#_test_format_completion_matches(items) abort
    return s:format_completion_matches(a:items)
endfunction

function! wplus#lsp#_test_set_caps(ft, caps) abort
    if !has_key(s:servers, a:ft)
        let s:servers[a:ft] = {'job': v:null, 'channel': v:null, 'last_id': 0, 'requests': {}, 'buffer': '', 'caps': a:caps, 'initialized': 1}
    else
        let s:servers[a:ft].caps = a:caps
        let s:servers[a:ft].initialized = 1
    endif
endfunction

function! wplus#lsp#_test_process_stdout(ft, msg, ...) abort
    if a:0 && type(a:1) == v:t_dict && has_key(s:servers, a:ft)
        call extend(s:servers[a:ft].requests, a:1)
    endif
    call s:process_stdout(a:ft, a:msg)
    return has_key(s:servers, a:ft) ? {'requests': copy(s:servers[a:ft].requests), 'buffer': s:servers[a:ft].buffer} : {}
endfunction

function! wplus#lsp#setup() abort
    call s:define_signs()

    if s:timeout_timer <= 0 || empty(timer_info(s:timeout_timer))
        let s:timeout_timer = timer_start(5000, function('s:check_request_timeouts'), {'repeat': -1})
    endif

    command! WlspHover          call wplus#lsp#hover()
    command! WlspCompletion     call wplus#lsp#completion()
    command! WlspPeekDefinition call wplus#lsp#peek_definition()
    command! WlspProblems       call wplus#lsp#problems()
    command! WlspDefinition     call wplus#lsp#definition()
    command! WlspTypeDefinition call wplus#lsp#type_definition()
    command! WlspImplementation call wplus#lsp#implementation()
    command! WlspReferences     call wplus#lsp#references()
    command! WlspRename         call wplus#lsp#rename()
    command! WlspCodeAction     call wplus#lsp#code_action()
    command! WlspOrganizeImports call wplus#lsp#organize_imports()
    command! WlspOpenLink       call wplus#lsp#open_document_link()
    command! WlspCallHierarchy        call wplus#lsp#call_hierarchy('incoming')
    command! WlspCallHierarchyOutgoing call wplus#lsp#call_hierarchy('outgoing')
    command! WlspNextDiag       call wplus#lsp#next_diag()
    command! WlspPrevDiag       call wplus#lsp#prev_diag()
    command! WlspDiagPopup      call wplus#lsp#diag_popup()
    command! WlspSignatureHelp  call wplus#lsp#signature_help()
    command! WlspFormat         call wplus#lsp#format(0)
    command! WlspInlayHints     call wplus#lsp#toggle_inlay_hints()
    command! WplusLspInlayHints call wplus#lsp#toggle_inlay_hints()
    command! WlspVirtualDiag    call wplus#lsp#toggle_virtual_diag()
    command! WlspDocSymbols     call wplus#lsp#doc_symbols()
    command! WlspInfo           call wplus#lsp#info()
    command! WlspRestart        call wplus#lsp#restart()
    command! -nargs=? WlspSymbols call wplus#lsp#workspace_symbols(<q-args> != '' ? <q-args> : input('Symbol: '))

    nnoremap <silent> <leader>lh :WlspHover<CR>
    nnoremap <silent> <leader>ld :WlspDefinition<CR>
    nnoremap <silent> <leader>lt :WlspTypeDefinition<CR>
    nnoremap <silent> <leader>gi :WlspImplementation<CR>
    nnoremap <silent> <leader>lf :WlspReferences<CR>
    nnoremap <silent> <leader>ls :WlspDocSymbols<CR>
    nnoremap <silent> <leader>rn :WlspRename<CR>
    nnoremap <silent> <leader>ca :WlspCodeAction<CR>
    nnoremap <silent> <leader>ci :WlspOrganizeImports<CR>
    nnoremap <silent> <leader>gl :WlspOpenLink<CR>
    nnoremap <silent> <leader>ln :WlspNextDiag<CR>
    nnoremap <silent> <leader>lp :WlspPrevDiag<CR>
    nnoremap <silent> <leader>le :WlspDiagPopup<CR>
    inoremap <silent> <Plug>WplusLspSignatureHelp <C-o>:WlspSignatureHelp<CR>

    " Compatibility layer for users who explicitly prefer the old native-key
    " overrides. Defaults preserve Vim's built-in Normal/Insert behavior.
    if g:wplus_lsp_native_keymaps
        nnoremap <silent> K  :WlspHover<CR>
        nnoremap <silent> gd :WlspDefinition<CR>
        nnoremap <silent> gy :WlspTypeDefinition<CR>
        nnoremap <silent> gr :WlspReferences<CR>
        nnoremap <silent> ]d :WlspNextDiag<CR>
        nnoremap <silent> [d :WlspPrevDiag<CR>
        inoremap <silent> <C-s> <C-o>:WlspSignatureHelp<CR>
    endif

    augroup wplus_lsp
        autocmd!
        autocmd BufEnter * call s:start_server(&filetype)
        autocmd BufEnter * call s:schedule_auto_hover()
        autocmd FileType * call s:start_server(&filetype)
        autocmd FileType * call s:schedule_auto_hover()
        autocmd CursorMoved * call s:schedule_auto_hover()
        autocmd InsertEnter * call s:cancel_auto_hover_timer()
        autocmd InsertEnter * call s:close_auto_hover_popup()
        autocmd InsertLeave * call s:schedule_auto_hover()
        autocmd BufLeave * call s:cancel_auto_hover_timer()
        autocmd BufWritePost * if get(g:, 'wplus_statusline_breadcrumbs', 1) && !get(b:, 'wplus_largefile', 0) | call wplus#lsp#request_document_symbols(bufnr('%')) | endif
        autocmd BufLeave * call s:close_auto_hover_popup()
        autocmd BufReadPost * call s:did_open(&filetype)
        autocmd InsertEnter * call s:on_insert_enter()
        autocmd InsertLeave * call s:on_insert_leave()
        autocmd BufLeave * call s:snippet_clear()
        autocmd TextChanged,TextChangedI * call s:did_change(&filetype, bufnr('%'))
        autocmd TextChangedI * call s:trigger_auto_complete(&filetype, bufnr('%'))
        autocmd CompleteDone * call s:on_complete_done()
        autocmd BufWritePost * call s:did_save(&filetype)
        autocmd BufUnload * call s:did_close(str2nr(expand('<abuf>')))
        autocmd VimLeavePre * call wplus#lsp#stop_all()
    augroup END
endfunction
