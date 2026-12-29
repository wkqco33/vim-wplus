" wplus/lsp/navigation.vim — LSP navigation helpers

if exists('g:autoloaded_wplus_lsp_navigation') | finish | endif
let g:autoloaded_wplus_lsp_navigation = 1

function! wplus#lsp#navigation#open_symbol_item(item) abort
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

function! wplus#lsp#navigation#sym_range(sym) abort
    if type(a:sym) != v:t_dict | return {} | endif
    if has_key(a:sym, 'range') && type(a:sym.range) == v:t_dict
        return a:sym.range
    endif
    let l:loc = get(a:sym, 'location', {})
    return type(l:loc) == v:t_dict && type(get(l:loc, 'range', {})) == v:t_dict ? l:loc.range : {}
endfunction

function! wplus#lsp#navigation#line_in_sym(range, lnum) abort
    if empty(a:range) | return 0 | endif
    let l:s = get(get(a:range, 'start', {}), 'line', -1) + 1
    let l:e = get(get(a:range, 'end', {}), 'line', -1) + 1
    return l:s > 0 && a:lnum >= l:s && a:lnum <= l:e
endfunction

function! wplus#lsp#navigation#find_symbol_path(symbols, lnum) abort
    if type(a:symbols) != v:t_list | return [] | endif
    let l:best = []
    for l:sym in a:symbols
        let l:range = wplus#lsp#navigation#sym_range(l:sym)
        if !wplus#lsp#navigation#line_in_sym(l:range, a:lnum) | continue | endif
        let l:name = get(l:sym, 'name', '')
        if empty(l:name) | continue | endif
        let l:cand = [l:name]
        if has_key(l:sym, 'children') && type(l:sym.children) == v:t_list
            let l:sub = wplus#lsp#navigation#find_symbol_path(l:sym.children, a:lnum)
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

function! wplus#lsp#navigation#workspace_symbols_to_qf(result) abort
    let l:qf = []
    for l:sym in a:result
        let l:loc = get(l:sym, 'location', {})
        let l:uri = get(l:loc, 'uri', '')
        let l:range = get(l:loc, 'range', {})
        if empty(l:uri) || empty(l:range) | continue | endif
        let l:lnum = l:range.start.line + 1
        call add(l:qf, {
            \ 'filename': wplus#lsp#protocol#decode_uri_path(l:uri),
            \ 'lnum': l:lnum,
            \ 'col': wplus#lsp#navigation#uri_col(l:uri, l:lnum, l:range.start.character),
            \ 'text': get(l:sym, 'name', ''),
            \ })
    endfor
    return l:qf
endfunction

function! wplus#lsp#navigation#show_workspace_symbols(result) abort
    if empty(a:result) | return | endif
    let l:qf = wplus#lsp#navigation#workspace_symbols_to_qf(a:result)
    if empty(l:qf) | return | endif
    call setqflist(l:qf)
    if has('popupwin') && get(g:, 'wplus_finder_enabled', 1) && exists('*wplus#finder#open')
        let l:items = map(copy(l:qf), "{
            \ 'text': printf('%s  %s:%d', v:val.text, fnamemodify(v:val.filename, ':.'), v:val.lnum),
            \ 'file': v:val.filename,
            \ 'lnum': v:val.lnum,
            \ 'col': v:val.col,
            \ }")
        call wplus#finder#open(l:items, function('wplus#lsp#navigation#open_symbol_item'), 'Workspace Symbols', {'preview': 1})
    else
        botright copen
    endif
endfunction

function! wplus#lsp#navigation#uri_col(uri, lnum, character) abort
    let l:path = wplus#lsp#protocol#decode_uri_path(a:uri)
    let l:buf = bufnr(l:path)
    let l:text = l:buf != -1 && bufloaded(l:buf)
        \ ? get(getbufline(l:buf, a:lnum), 0, '')
        \ : wplus#lsp#navigation#read_location_text(a:uri, a:lnum)
    return empty(l:text) ? a:character + 1 : wplus#lsp#protocol#lsp_character_to_col(l:text, a:character)
endfunction

function! wplus#lsp#navigation#read_location_text(uri, lnum) abort
    let l:path = wplus#lsp#protocol#decode_uri_path(a:uri)
    if !filereadable(l:path)
        return ''
    endif
    let l:lines = readfile(l:path, '', a:lnum)
    return len(l:lines) >= a:lnum ? l:lines[a:lnum - 1] : ''
endfunction

function! wplus#lsp#navigation#goto_location(result) abort
    if empty(a:result) | return | endif
    let l:loc = type(a:result) == v:t_list ? a:result[0] : a:result
    let l:uri = get(l:loc, 'uri', get(l:loc, 'targetUri', ''))
    let l:range = get(l:loc, 'range', get(l:loc, 'targetSelectionRange', {}))
    if empty(l:uri) || empty(l:range) | return | endif
    let l:path = wplus#lsp#protocol#decode_uri_path(l:uri)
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
    let l:col = wplus#lsp#protocol#lsp_character_to_col(getline(l:lnum), l:range.start.character)
    call cursor(l:lnum, l:col)
endfunction

function! wplus#lsp#navigation#show_references(result) abort
    if empty(a:result) | return | endif
    let l:qflist = []
    for l:ref in a:result
        let l:filename = wplus#lsp#protocol#decode_uri_path(l:ref.uri)
        let l:lnum = l:ref.range.start.line + 1
        call add(l:qflist, {
            \ 'filename': l:filename,
            \ 'lnum': l:lnum,
            \ 'col': wplus#lsp#navigation#uri_col(l:ref.uri, l:lnum, l:ref.range.start.character),
            \ 'text': wplus#lsp#navigation#read_location_text(l:ref.uri, l:lnum),
            \ })
    endfor
    call setqflist(l:qflist)
    botright copen
endfunction

function! wplus#lsp#navigation#peek_definition(result) abort
    if empty(a:result) | return | endif
    let l:loc = type(a:result) == v:t_list ? a:result[0] : a:result
    let l:uri = get(l:loc, 'uri', get(l:loc, 'targetUri', ''))
    let l:range = get(l:loc, 'range', get(l:loc, 'targetSelectionRange', {}))
    if empty(l:uri) || empty(l:range) | return | endif
    let l:path = wplus#lsp#protocol#decode_uri_path(l:uri)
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
    call wplus#lsp#popup#close(wplus#lsp#state#get('peek_winid'))
    call wplus#lsp#state#set('peek_winid', popup_create(l:content, wplus#util#popup_options({
        \ 'line': 'cursor-1',
        \ 'col': 'cursor',
        \ 'moved': 'any',
        \ 'title': ' ' . fnamemodify(l:path, ':t') . ':' . l:sl . ' ',
        \ })))
endfunction

function! wplus#lsp#navigation#definition() abort
    let l:__st_def_cache = wplus#lsp#state#get('def_cache')
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#server#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:pos = getcurpos()
    let l:cached = wplus#lsp#protocol#lookup_cache(l:__st_def_cache, l:uri, l:pos[1] - 1, l:pos[2] - 1)
    if l:cached isnot v:null
        call wplus#lsp#navigation#goto_location(l:cached)
        return
    endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/definition', {'textDocument': {'uri': l:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position(l:pos)}, 0, 1)
endfunction

function! wplus#lsp#navigation#request_peek_definition() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#server#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/definition', {'textDocument': {'uri': l:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position()}, 0, 1, 'peek')
endfunction

function! wplus#lsp#navigation#type_definition() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#server#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/typeDefinition', {'textDocument': {'uri': l:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position()}, 0, 1)
endfunction

function! wplus#lsp#navigation#implementation() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#server#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/implementation', {'textDocument': {'uri': l:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position()}, 0, 1)
endfunction

function! wplus#lsp#navigation#references() abort
    let l:__st_ref_cache = wplus#lsp#state#get('ref_cache')
    let l:__st_servers = wplus#lsp#state#get('servers')
    call wplus#lsp#server#flush_changes(bufnr('%'))
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    let l:pos = getcurpos()
    let l:cached = wplus#lsp#protocol#lookup_cache(l:__st_ref_cache, l:uri, l:pos[1] - 1, l:pos[2] - 1)
    if l:cached isnot v:null
        call wplus#lsp#navigation#show_references(l:cached)
        return
    endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/references', {'textDocument': {'uri': l:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position(l:pos), 'context': {'includeDeclaration': v:true}}, 0, 1)
endfunction

function! wplus#lsp#navigation#request_document_symbols(bufnr) abort
    let l:__st_root_servers = wplus#lsp#state#get('root_servers')
    let l:buf = a:bufnr == 0 ? bufnr('%') : a:bufnr
    if !bufexists(l:buf) | return | endif
    let l:ft = getbufvar(l:buf, '&filetype', '')
    let l:uri = wplus#lsp#protocol#get_buf_uri(l:buf)
    if empty(l:uri) || empty(l:ft) | return | endif
    let l:key = getbufvar(l:buf, 'wplus_lsp_server_key', '')
    if !empty(l:key) && has_key(l:__st_root_servers, l:key)
        if !wplus#lsp#rpc#supports(l:ft, 'textDocument/documentSymbol', 0, l:__st_root_servers[l:key]) | return | endif
        call wplus#lsp#rpc#send_on_server(l:key, l:ft, 'textDocument/documentSymbol', {'textDocument': {'uri': l:uri}})
        return
    endif
    if !wplus#lsp#rpc#supports(l:ft, 'textDocument/documentSymbol') | return | endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/documentSymbol', {'textDocument': {'uri': l:uri}})
endfunction

function! wplus#lsp#navigation#doc_symbols() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:buf = bufnr('%')
    let l:file = expand('%:p')
    let l:syms = wplus#lsp#navigation#get_symbols(l:buf)
    if empty(l:syms)
        let l:ft = &filetype
        if !has_key(l:__st_servers, l:ft) || !wplus#lsp#rpc#supports(l:ft, 'textDocument/documentSymbol')
            call wplus#util#warn_msg('lsp', 'Document symbols unavailable')
            return
        endif
        call wplus#lsp#state#set('pending_doc_symbols_buf', l:buf)
        call wplus#lsp#navigation#request_document_symbols(l:buf)
        return
    endif
    let l:items = wplus#lsp#protocol#flatten_doc_symbols(l:syms, '', l:file)
    if empty(l:items)
        call wplus#util#info_msg('lsp', 'No document symbols found')
        return
    endif
    if has('popupwin') && get(g:, 'wplus_finder_enabled', 1) && exists('*wplus#finder#open')
        call wplus#finder#open(l:items, function('wplus#lsp#navigation#open_symbol_item'), 'Document Symbols', {'preview': 1})
    else
        call setqflist(map(copy(l:items), "{'filename': v:val.file, 'lnum': v:val.lnum, 'col': v:val.col, 'text': v:val.text}"))
        botright copen
    endif
endfunction

function! wplus#lsp#navigation#breadcrumb(...) abort
    let l:buf = a:0 >= 1 && a:1 > 0 ? a:1 : bufnr('%')
    let l:lnum = a:0 >= 2 && a:2 > 0 ? a:2 : line('.')
    let l:syms = wplus#lsp#navigation#get_symbols(l:buf)
    if empty(l:syms) | return '' | endif
    return join(wplus#lsp#navigation#find_symbol_path(l:syms, l:lnum), ' › ')
endfunction

function! wplus#lsp#navigation#workspace_symbols(query) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    if !wplus#lsp#rpc#supports(l:ft, 'workspace/symbol') | return | endif
    call wplus#lsp#rpc#send(l:ft, 'workspace/symbol', {'query': a:query}, 0, 1)
endfunction

function! wplus#lsp#navigation#request_document_links() abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    if !wplus#lsp#rpc#supports(l:ft, 'textDocument/documentLink', 1) | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/documentLink', {'textDocument': {'uri': l:uri}})
endfunction

function! wplus#lsp#navigation#store_document_links(result, ...) abort
    let l:req = a:0 ? a:1 : {}
    let l:bufnr = type(l:req) == v:t_dict ? get(l:req, 'bufnr', bufnr('%')) : bufnr('%')
    if l:bufnr > 0 && bufexists(l:bufnr)
        call setbufvar(l:bufnr, 'wplus_lsp_document_links', type(a:result) == v:t_list ? a:result : [])
    endif
endfunction

function! wplus#lsp#navigation#open_link_target(target) abort
    if a:target =~# '\m^file://'
        execute 'edit ' . fnameescape(wplus#lsp#protocol#decode_uri_path(a:target))
    elseif a:target =~# '\m^https\?://'
        if exists('*netrw#BrowseX')
            call netrw#BrowseX(a:target, 0)
        else
            call wplus#util#warn_msg('lsp', 'no browser available to open ' . a:target)
        endif
    else
        call wplus#util#warn_msg('lsp', 'unsupported link target: ' . a:target)
    endif
endfunction

function! wplus#lsp#navigation#open_document_link() abort
    let l:links = get(b:, 'wplus_lsp_document_links', [])
    let l:link = wplus#lsp#protocol#find_document_link_at(l:links, line('.'), col('.'), bufnr('%'))
    if empty(l:link)
        call wplus#util#info_msg('lsp', 'no document link at cursor')
        return
    endif
    call wplus#lsp#navigation#open_link_target(get(l:link, 'target', ''))
endfunction

function! wplus#lsp#navigation#call_hierarchy(mode) abort
    let l:__st_servers = wplus#lsp#state#get('servers')
    let l:ft = &filetype
    if !has_key(l:__st_servers, l:ft) | return | endif
    if !wplus#lsp#rpc#supports(l:ft, 'textDocument/prepareCallHierarchy') | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(bufnr('%'))
    if empty(l:uri) | return | endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/prepareCallHierarchy', {'textDocument': {'uri': l:uri}, 'position': wplus#lsp#protocol#cursor_lsp_position()}, 0, 1, a:mode)
endfunction

function! wplus#lsp#navigation#on_prepare_call_hierarchy(ft, mode, result) abort
    if empty(a:result) | return | endif
    let l:item = type(a:result) == v:t_list ? a:result[0] : a:result
    if type(l:item) != v:t_dict | return | endif
    let l:method = a:mode ==# 'outgoing' ? 'callHierarchy/outgoingCalls' : 'callHierarchy/incomingCalls'
    call wplus#lsp#rpc#send(a:ft, l:method, {'item': l:item}, 0, 1, a:mode)
endfunction

function! wplus#lsp#navigation#show_call_hierarchy(result, mode) abort
    let l:qf = a:mode ==# 'outgoing' ? wplus#lsp#protocol#outgoing_calls_to_qf(a:result) : wplus#lsp#protocol#incoming_calls_to_qf(a:result)
    if empty(l:qf)
        call wplus#util#info_msg('lsp', 'No ' . a:mode . ' calls found')
        return
    endif
    call setqflist(l:qf)
    botright copen
endfunction

function! wplus#lsp#navigation#get_symbols(bufnr) abort
    let l:__st_symbol_cache = wplus#lsp#state#get('symbol_cache')
    let l:buf = a:bufnr == 0 ? bufnr('%') : a:bufnr
    let l:uri = wplus#lsp#protocol#get_buf_uri(l:buf)
    return get(l:__st_symbol_cache, l:uri, [])
endfunction

function! wplus#lsp#navigation#request_fold_ranges(...) abort
    let l:buf = a:0 >= 1 && a:1 != 0 ? a:1 : bufnr('%')
    let l:ft = getbufvar(l:buf, '&filetype', '')
    if !wplus#lsp#rpc#supports(l:ft, 'textDocument/foldingRange') | return | endif
    let l:uri = wplus#lsp#protocol#get_buf_uri(l:buf)
    if empty(l:uri) | return | endif
    call wplus#lsp#rpc#send(l:ft, 'textDocument/foldingRange', {'textDocument': {'uri': l:uri}})
endfunction
