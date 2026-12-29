" wplus/lsp.vim — built-in Language Server Protocol client
" Requires: Vim 9.1+ with +job +channel +json +popupwin +signs

if exists('g:autoloaded_wplus_lsp') | finish | endif
let g:autoloaded_wplus_lsp = 1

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

call wplus#lsp#state#touch()
call wplus#lsp#state#init_servers()

function! wplus#lsp#flush_changes(...) abort
    return call('wplus#lsp#server#flush_changes', a:000)
endfunction

function! wplus#lsp#status(...) abort
    return call('wplus#lsp#server#status', a:000)
endfunction

function! wplus#lsp#server_summary(...) abort
    return call('wplus#lsp#server#server_summary', a:000)
endfunction

function! wplus#lsp#action_unavailable(...) abort
    return call('wplus#lsp#server#action_unavailable', a:000)
endfunction

function! wplus#lsp#toggle_virtual_diag(...) abort
    return call('wplus#lsp#diagnostics#toggle_virtual_diag', a:000)
endfunction

function! wplus#lsp#request_inlay_hints(...) abort
    return call('wplus#lsp#diagnostics#request_inlay_hints', a:000)
endfunction

function! wplus#lsp#next_diag(...) abort
    return call('wplus#lsp#diagnostics#next_diag', a:000)
endfunction

function! wplus#lsp#prev_diag(...) abort
    return call('wplus#lsp#diagnostics#prev_diag', a:000)
endfunction

function! wplus#lsp#diag_popup(...) abort
    return call('wplus#lsp#diagnostics#diag_popup', a:000)
endfunction

function! wplus#lsp#close_hover(...) abort
    return call('wplus#lsp#hover#close_hover', a:000)
endfunction

function! wplus#lsp#_hover_filter(...) abort
    return call('wplus#lsp#hover#_hover_filter', a:000)
endfunction

function! wplus#lsp#hover(...) abort
    return call('wplus#lsp#hover#hover', a:000)
endfunction

function! wplus#lsp#definition(...) abort
    return call('wplus#lsp#navigation#definition', a:000)
endfunction

function! wplus#lsp#peek_definition(...) abort
    return call('wplus#lsp#navigation#request_peek_definition', a:000)
endfunction

function! wplus#lsp#problems(...) abort
    return call('wplus#lsp#diagnostics#problems', a:000)
endfunction

function! wplus#lsp#type_definition(...) abort
    return call('wplus#lsp#navigation#type_definition', a:000)
endfunction

function! wplus#lsp#implementation(...) abort
    return call('wplus#lsp#navigation#implementation', a:000)
endfunction

function! wplus#lsp#references(...) abort
    return call('wplus#lsp#navigation#references', a:000)
endfunction

function! wplus#lsp#completion(...) abort
    return call('wplus#lsp#completion#completion', a:000)
endfunction

function! wplus#lsp#rename(...) abort
    return call('wplus#lsp#edits#rename', a:000)
endfunction

function! wplus#lsp#code_action(...) abort
    return call('wplus#lsp#edits#code_action', a:000)
endfunction

function! wplus#lsp#organize_imports(...) abort
    return call('wplus#lsp#edits#organize_imports', a:000)
endfunction

function! wplus#lsp#signature_help(...) abort
    return call('wplus#lsp#completion#signature_help', a:000)
endfunction

function! wplus#lsp#format(...) abort
    return call('wplus#lsp#edits#format', a:000)
endfunction

function! wplus#lsp#request_document_symbols(...) abort
    return call('wplus#lsp#navigation#request_document_symbols', a:000)
endfunction

function! wplus#lsp#doc_symbols(...) abort
    return call('wplus#lsp#navigation#doc_symbols', a:000)
endfunction

function! wplus#lsp#breadcrumb(...) abort
    return call('wplus#lsp#navigation#breadcrumb', a:000)
endfunction

function! wplus#lsp#workspace_symbols(...) abort
    return call('wplus#lsp#navigation#workspace_symbols', a:000)
endfunction

function! wplus#lsp#request_semantic_tokens(...) abort
    return call('wplus#lsp#diagnostics#request_semantic_tokens', a:000)
endfunction

function! wplus#lsp#request_document_links(...) abort
    return call('wplus#lsp#navigation#request_document_links', a:000)
endfunction

function! wplus#lsp#open_document_link(...) abort
    return call('wplus#lsp#navigation#open_document_link', a:000)
endfunction

function! wplus#lsp#call_hierarchy(...) abort
    return call('wplus#lsp#navigation#call_hierarchy', a:000)
endfunction

function! wplus#lsp#get_symbols(...) abort
    return call('wplus#lsp#navigation#get_symbols', a:000)
endfunction

function! wplus#lsp#request_fold_ranges(...) abort
    return call('wplus#lsp#navigation#request_fold_ranges', a:000)
endfunction

function! wplus#lsp#snippet_tab(...) abort
    return call('wplus#lsp#completion#snippet_tab', a:000)
endfunction

function! wplus#lsp#snippet_shift_tab(...) abort
    return call('wplus#lsp#completion#snippet_shift_tab', a:000)
endfunction

function! wplus#lsp#stop(...) abort
    return call('wplus#lsp#server#stop', a:000)
endfunction

function! wplus#lsp#stop_all(...) abort
    return call('wplus#lsp#server#stop_all', a:000)
endfunction

function! wplus#lsp#restart(...) abort
    return call('wplus#lsp#server#restart', a:000)
endfunction

function! wplus#lsp#info(...) abort
    return call('wplus#lsp#server#info', a:000)
endfunction

function! wplus#lsp#toggle_inlay_hints(...) abort
    return call('wplus#lsp#diagnostics#toggle_inlay_hints', a:000)
endfunction

function! wplus#lsp#setup() abort
    call wplus#lsp#diagnostics#define_signs()

    if wplus#lsp#state#get('timeout_timer') <= 0 || empty(timer_info(wplus#lsp#state#get('timeout_timer')))
        call wplus#lsp#state#set('timeout_timer', timer_start(5000, function('wplus#lsp#server#check_request_timeouts'), {'repeat': -1}))
    endif

    command! WlspHover          call wplus#lsp#hover#hover()
    command! WlspCompletion     call wplus#lsp#completion#completion()
    command! WlspPeekDefinition call wplus#lsp#navigation#request_peek_definition()
    command! WlspProblems       call wplus#lsp#diagnostics#problems()
    command! WlspDefinition     call wplus#lsp#navigation#definition()
    command! WlspTypeDefinition call wplus#lsp#navigation#type_definition()
    command! WlspImplementation call wplus#lsp#navigation#implementation()
    command! WlspReferences     call wplus#lsp#navigation#references()
    command! WlspRename         call wplus#lsp#edits#rename()
    command! WlspCodeAction     call wplus#lsp#edits#code_action()
    command! WlspOrganizeImports call wplus#lsp#edits#organize_imports()
    command! WlspOpenLink       call wplus#lsp#navigation#open_document_link()
    command! WlspCallHierarchy        call wplus#lsp#navigation#call_hierarchy('incoming')
    command! WlspCallHierarchyOutgoing call wplus#lsp#navigation#call_hierarchy('outgoing')
    command! WlspNextDiag       call wplus#lsp#diagnostics#next_diag()
    command! WlspPrevDiag       call wplus#lsp#diagnostics#prev_diag()
    command! WlspDiagPopup      call wplus#lsp#diagnostics#diag_popup()
    command! WlspSignatureHelp  call wplus#lsp#completion#signature_help()
    command! WlspFormat         call wplus#lsp#edits#format(0)
    command! WlspInlayHints     call wplus#lsp#diagnostics#toggle_inlay_hints()
    command! WplusLspInlayHints call wplus#lsp#diagnostics#toggle_inlay_hints()
    command! WlspVirtualDiag    call wplus#lsp#diagnostics#toggle_virtual_diag()
    command! WlspDocSymbols     call wplus#lsp#navigation#doc_symbols()
    command! WlspInfo           call wplus#lsp#server#info()
    command! WlspRestart        call wplus#lsp#server#restart()
    command! -nargs=? WlspSymbols call wplus#lsp#navigation#workspace_symbols(<q-args> != '' ? <q-args> : input('Symbol: '))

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
        autocmd BufEnter * call wplus#lsp#server#start_server(&filetype)
        autocmd BufEnter * call wplus#lsp#hover#schedule_auto_hover()
        autocmd FileType * call wplus#lsp#server#start_server(&filetype)
        autocmd FileType * call wplus#lsp#hover#schedule_auto_hover()
        autocmd CursorMoved * call wplus#lsp#hover#schedule_auto_hover()
        autocmd InsertEnter * call wplus#lsp#hover#cancel_auto_hover_timer()
        autocmd InsertEnter * call wplus#lsp#hover#close_auto_hover_popup()
        autocmd InsertLeave * call wplus#lsp#hover#schedule_auto_hover()
        autocmd BufLeave * call wplus#lsp#hover#cancel_auto_hover_timer()
        autocmd BufWritePost * if get(g:, 'wplus_statusline_breadcrumbs', 1) && !get(b:, 'wplus_largefile', 0) | call wplus#lsp#navigation#request_document_symbols(bufnr('%')) | endif
        autocmd BufLeave * call wplus#lsp#hover#close_auto_hover_popup()
        autocmd BufReadPost * call wplus#lsp#server#did_open(&filetype)
        autocmd InsertEnter * call wplus#lsp#completion#on_insert_enter()
        autocmd InsertLeave * call wplus#lsp#completion#on_insert_leave()
        autocmd BufLeave * call wplus#lsp#completion#snippet_clear()
        autocmd TextChanged,TextChangedI * call wplus#lsp#server#did_change(&filetype, bufnr('%'))
        autocmd TextChangedI * call wplus#lsp#completion#trigger_auto_complete(&filetype, bufnr('%'))
        autocmd CompleteDone * call wplus#lsp#completion#on_complete_done()
        autocmd BufWritePost * call wplus#lsp#server#did_save(&filetype)
        autocmd BufUnload * call wplus#lsp#server#did_close(str2nr(expand('<abuf>')))
        autocmd VimLeavePre * call wplus#lsp#server#stop_all()
    augroup END
endfunction

function! wplus#lsp#_test_apply_text_edits(path, edits) abort
    call wplus#lsp#edits#apply_text_edits(a:path, a:edits)
endfunction

function! wplus#lsp#_test_apply_workspace_edit(edit) abort
    call wplus#lsp#edits#apply_workspace_edit(a:edit)
endfunction

function! wplus#lsp#_test_auto_complete_enabled(ft) abort
    return wplus#lsp#completion#auto_complete_enabled(a:ft)
endfunction

function! wplus#lsp#_test_auto_completion_trigger_available(ft) abort
    return wplus#lsp#completion#auto_completion_trigger_available(a:ft)
endfunction

function! wplus#lsp#_test_auto_hover_timer() abort
    return wplus#lsp#state#get('auto_hover_timer')
endfunction

function! wplus#lsp#_test_build_server_env(ft, root) abort
    return wplus#lsp#config#build_server_env(a:ft, a:root)
endfunction

function! wplus#lsp#_test_cancel_auto_hover() abort
    call wplus#lsp#hover#cancel_auto_hover_timer()
endfunction

function! wplus#lsp#_test_col_to_lsp_character(text, byte_col) abort
    return wplus#lsp#protocol#col_to_lsp_character(a:text, a:byte_col)
endfunction

function! wplus#lsp#_test_completion_context_valid(req) abort
    return wplus#lsp#completion#completion_context_valid(a:req)
endfunction

function! wplus#lsp#_test_completion_input_available() abort
    return wplus#lsp#completion#completion_input_available()
endfunction

function! wplus#lsp#_test_completion_item_text(item) abort
    return wplus#lsp#protocol#completion_item_text(a:item)
endfunction

function! wplus#lsp#_test_compute_change_range(old_lines, new_lines) abort
    return wplus#lsp#protocol#compute_change_range(a:old_lines, a:new_lines)
endfunction

function! wplus#lsp#_test_current_server_key() abort
    return getbufvar(bufnr('%'), 'wplus_lsp_server_key', '')
endfunction

function! wplus#lsp#_test_decode_semantic_tokens(data) abort
    return wplus#lsp#protocol#decode_semantic_tokens(a:data)
endfunction

function! wplus#lsp#_test_decode_uri_path(uri) abort
    return wplus#lsp#protocol#decode_uri_path(a:uri)
endfunction

function! wplus#lsp#_test_did_close(bufnr) abort
    call wplus#lsp#server#did_close(a:bufnr)
endfunction

function! wplus#lsp#_test_find_document_link_at(links, lnum, col) abort
    return wplus#lsp#protocol#find_document_link_at(a:links, a:lnum, a:col)
endfunction

function! wplus#lsp#_test_find_organize_imports_action(result) abort
    return wplus#lsp#protocol#find_organize_imports_action(a:result)
endfunction

function! wplus#lsp#_test_find_python_venv(root) abort
    return wplus#lsp#config#find_python_venv(a:root)
endfunction

function! wplus#lsp#_test_flatten_doc_symbols(symbols, file) abort
    return wplus#lsp#protocol#flatten_doc_symbols(a:symbols, '', a:file)
endfunction

function! wplus#lsp#_test_format_completion_matches(items) abort
    return wplus#lsp#completion#format_completion_matches(a:items)
endfunction

function! wplus#lsp#_test_get_uri(path) abort
    return wplus#lsp#protocol#get_uri(a:path)
endfunction

function! wplus#lsp#_test_goto_location(result) abort
    call wplus#lsp#navigation#goto_location(a:result)
endfunction

function! wplus#lsp#_test_hover_winid() abort
    return wplus#lsp#state#get('hover_winid')
endfunction

function! wplus#lsp#_test_incoming_calls_to_qf(result) abort
    return wplus#lsp#protocol#incoming_calls_to_qf(a:result)
endfunction

function! wplus#lsp#_test_insert_changed(buf) abort
    return wplus#lsp#completion#insert_changed(a:buf)
endfunction

function! wplus#lsp#_test_language_id(ft) abort
    return wplus#lsp#protocol#language_id(a:ft)
endfunction

function! wplus#lsp#_test_lsp_character_to_col(text, character) abort
    return wplus#lsp#protocol#lsp_character_to_col(a:text, a:character)
endfunction

function! wplus#lsp#_test_outgoing_calls_to_qf(result) abort
    return wplus#lsp#protocol#outgoing_calls_to_qf(a:result)
endfunction

function! wplus#lsp#_test_parse_snippet(snippet) abort
    return wplus#lsp#protocol#parse_snippet(a:snippet)
endfunction

function! wplus#lsp#_test_prepare_completeopt() abort
    call wplus#lsp#completion#prepare_completion_completeopt()
endfunction

function! wplus#lsp#_test_prepare_rename_valid(result) abort
    return wplus#lsp#protocol#prepare_rename_valid(a:result)
endfunction

function! wplus#lsp#_test_process_stdout(ft, msg, ...) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if a:0 && type(a:1) == v:t_dict && has_key(l:__st_servers, a:ft)
        call extend(l:__st_servers[a:ft].requests, a:1)
    endif
    call wplus#lsp#rpc#process_stdout(a:ft, a:msg)
    return has_key(l:__st_servers, a:ft) ? {'requests': copy(l:__st_servers[a:ft].requests), 'buffer': l:__st_servers[a:ft].buffer} : {}
endfunction

function! wplus#lsp#_test_rename_preview_lines(edit) abort
    return wplus#lsp#protocol#rename_preview_lines(a:edit)
endfunction

function! wplus#lsp#_test_render_virtual_diags(bufnr, diag_map) abort
    call wplus#lsp#diagnostics#define_signs()
    call wplus#lsp#diagnostics#render_virtual_diags(a:bufnr, a:diag_map)
endfunction

function! wplus#lsp#_test_resolve_server_config(ft, root) abort
    return wplus#lsp#config#resolve_server_config(a:ft, a:root)
endfunction

function! wplus#lsp#_test_restore_completeopt() abort
    call wplus#lsp#completion#restore_completion_completeopt()
endfunction

function! wplus#lsp#_test_schedule_auto_hover() abort
    call wplus#lsp#hover#start_auto_hover_timer()
endfunction

function! wplus#lsp#_test_server_count() abort
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    return len(l:__st_root_servers)
endfunction

function! wplus#lsp#_test_server_initialized(ft) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    return get(get(l:__st_servers, a:ft, {}), 'initialized', 0)
endfunction

function! wplus#lsp#_test_opened_uris(ft) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    return copy(get(get(l:__st_servers, a:ft, {}), 'opened_uris', {}))
endfunction

function! wplus#lsp#_test_pending_request_count(ft, ...) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:reqs = get(get(l:__st_servers, a:ft, {}), 'requests', {})
    if a:0 < 1 | return len(l:reqs) | endif
    let l:method = a:1
    let l:tag = a:0 > 1 ? a:2 : ''
    return len(filter(values(l:reqs),
        \ 'type(v:val) == v:t_dict && get(v:val, "method", "") ==# l:method && get(v:val, "tag", "") ==# l:tag'))
endfunction

function! wplus#lsp#_test_set_caps(ft, caps) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    if !has_key(l:__st_servers, a:ft)
        let l:__st_servers[a:ft] = {'job': v:null, 'channel': v:null, 'last_id': 0, 'requests': {}, 'buffer': '', 'caps': a:caps, 'initialized': 1}
    else
        let l:__st_servers[a:ft].caps = a:caps
        let l:__st_servers[a:ft].initialized = 1
    endif
endfunction

function! wplus#lsp#_test_set_status_override(dict) abort
    call wplus#lsp#state#set('status_override', copy(a:dict))
endfunction

function! wplus#lsp#_test_set_symbols(bufnr, symbols) abort
    let l:__st_symbol_cache = wplus#lsp#state#get('symbol_cache')
    let l:uri = wplus#lsp#protocol#get_buf_uri(a:bufnr)
    if !empty(l:uri)
        let l:__st_symbol_cache[l:uri] = a:symbols
    endif
endfunction

function! wplus#lsp#_test_show_hover(result, is_auto, ...) abort
    call wplus#lsp#hover#show_hover(a:result, a:is_auto, get(a:000, 0, ''))
endfunction

function! wplus#lsp#_test_snippet_clear() abort
    call wplus#lsp#completion#snippet_clear()
endfunction

function! wplus#lsp#_test_supports(ft, method) abort
    return wplus#lsp#rpc#supports(a:ft, a:method)
endfunction

function! wplus#lsp#_test_timeout_timer_id() abort
    return wplus#lsp#state#get('timeout_timer')
endfunction

function! wplus#lsp#_test_workspace_configuration_items(ft, python_path, items) abort
    return wplus#lsp#config#workspace_configuration_items(a:ft, a:python_path, a:items)
endfunction

function! wplus#lsp#_test_workspace_symbols_to_qf(result) abort
    return wplus#lsp#navigation#workspace_symbols_to_qf(a:result)
endfunction
