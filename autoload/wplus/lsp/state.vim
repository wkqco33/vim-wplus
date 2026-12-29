" wplus/lsp/state.vim — Shared LSP runtime state and accessors

if exists('g:autoloaded_wplus_lsp_state') | finish | endif
let g:autoloaded_wplus_lsp_state = 1

let s:state = {
    \ 'servers': {},
    \ 'root_servers': {},
    \ 'active_root_keys': {},
    \ 'callback_server_key': '',
    \ 'callback_server_ft': '',
    \ 'diag_timers': {},
    \ 'auto_hover_timer': -1,
    \ 'auto_hover_popup': 0,
    \ 'hover_winid': -1,
    \ 'hover_focused': 0,
    \ 'hover_lines': [],
    \ 'hover_translation': {},
    \ 'sig_winid': -1,
    \ 'diag_popup_winid': -1,
    \ 'peek_winid': -1,
    \ 'menu_winid': -1,
    \ 'def_cache': {},
    \ 'ref_cache': {},
    \ 'symbol_cache': {},
    \ 'pending_doc_symbols_buf': -1,
    \ 'warned_caps': {},
    \ 'server_crashes': {},
    \ 'status_override': {},
    \ 'timeout_timer': -1,
    \ 'auto_complete_timer': -1,
    \ 'semantic_prop_types': {},
    \ 'CONTENT_LENGTH_PREFIX': 'Content-Length: ',
    \ 'token_type_hl': {
    \   0: 'Identifier', 1: 'Type', 2: 'Type', 3: 'Type', 4: 'Type', 5: 'Type',
    \   6: 'Identifier', 7: 'Identifier', 8: 'Identifier', 9: 'Identifier',
    \   10: 'Constant', 11: 'Function', 12: 'Function', 13: 'Function',
    \   14: 'PreProc', 15: 'Statement', 16: 'Special', 17: 'Comment',
    \   18: 'String', 19: 'Number', 20: 'String', 21: 'Operator', 22: 'PreProc',
    \   },
    \ }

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
function! wplus#lsp#state#init_servers() abort
    let l:user = get(g:, 'wplus_lsp_servers', {})
    let g:wplus_lsp_servers = extend(
        \ deepcopy(s:default_lsp_servers),
        \ type(l:user) == v:t_dict ? l:user : {})
endfunction

call wplus#lsp#state#init_servers()

function! wplus#lsp#state#touch() abort
    return 1
endfunction

function! wplus#lsp#state#get(key) abort
    return s:state[a:key]
endfunction

function! wplus#lsp#state#set(key, value) abort
    let s:state[a:key] = a:value
endfunction
