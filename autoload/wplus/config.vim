" wplus/config.vim — User option validation (g:wplus_*)

if exists('g:autoloaded_wplus_config') | finish | endif
let g:autoloaded_wplus_config = 1

" Option specs: [min, max ('' for unbounded), default, description]
let s:integer_specs = {
    \ 'wplus_explorer_max_entries': [1, '', 1000, 'a positive number'],
    \ 'wplus_explorer_max_depth': [1, '', 8, 'a positive number'],
    \ 'wplus_explorer_width': [1, '', 35, 'a positive number'],
    \ 'wplus_blame_delay': [0, '', 500, 'a non-negative number'],
    \ 'wplus_lsp_hover_delay': [0, '', 1000, 'a non-negative number'],
    \ 'wplus_lsp_sig_delay': [0, '', 100, 'a non-negative number'],
    \ 'wplus_lsp_change_delay': [0, '', 800, 'a non-negative number'],
    \ 'wplus_lsp_diag_delay': [0, '', 300, 'a non-negative number'],
    \ 'wplus_lsp_request_timeout': [0, '', 10, 'a non-negative number'],
    \ 'wplus_lsp_cache_ttl': [0, '', 300, 'a non-negative number'],
    \ 'wplus_lsp_complete_delay': [0, '', 300, 'a non-negative number'],
    \ 'wplus_lsp_complete_min_chars': [0, '', 2, 'a non-negative number'],
    \ 'wplus_lsp_definition_split': [0, 3, 0, '0..3'],
    \ 'wplus_illuminate_delay': [0, '', 200, 'a non-negative number'],
    \ 'wplus_yank_duration': [0, '', 250, 'a non-negative number'],
    \ 'wplus_harpoon_max_slots': [1, '', 4, 'a positive number'],
    \ 'wplus_scratch_height': [1, '', 15, 'a positive number'],
    \ 'wplus_history_max': [1, '', 50, 'a positive number'],
    \ 'wplus_fold_level': [0, '', 99, 'a non-negative number'],
    \ 'wplus_fold_column': [0, '', 0, 'a non-negative number'],
    \ 'wplus_update_check_interval': [0, '', 86400, 'a non-negative number'],
    \ 'wplus_largefile_size': [0, '', 1048576, 'a non-negative number'],
    \ 'wplus_ai_suggest_context_chars': [0, '', 3000, 'a non-negative number'],
    \ 'wplus_ai_suggest_index_max_files': [1, '', 2000, 'a positive number'],
    \ 'wplus_ai_suggest_index_ttl': [0, '', 60, 'a non-negative number'],
    \ 'wplus_ai_suggest_context_lines': [0, '', 100, 'a non-negative number'],
    \ 'wplus_ai_suggest_suffix_lines': [0, '', 30, 'a non-negative number'],
    \ 'wplus_ai_suggest_delay': [0, '', 500, 'a non-negative number'],
    \ 'wplus_ai_suggest_timeout': [0, '', 10, 'a non-negative number'],
    \ 'wplus_ai_suggest_max_lines': [1, '', 5, 'a positive number'],
    \ 'wplus_ai_suggest_max_tokens': [1, '', 256, 'a positive number'],
    \ 'wplus_ai_max_tokens': [1, '', 2048, 'a positive number'],
    \ 'wplus_ai_timeout': [0, '', 30, 'a non-negative number'],
    \ 'wplus_ai_commit_max_tokens': [1, '', 2048, 'a positive number'],
    \ 'wplus_ai_commit_diff_max_bytes': [1, '', 32768, 'a positive number'],
    \ 'wplus_ai_response_max_bytes': [0, '', 1048576, 'a non-negative number'],
    \ 'wplus_ai_request_max_bytes': [0, '', 262144, 'a non-negative number'],
    \ 'wplus_stickyscroll_max_lines': [1, 10, 3, '1..10'],
    \ 'wplus_finder_fuzzy_limit': [1, '', 10000, 'a positive number'],
    \ 'wplus_grep_max_results': [1, '', 5000, 'a positive number'],
    \ 'wplus_session_max_files': [1, '', 50, 'a positive number'],
    \ 'wplus_terminal_height': [1, '', 15, 'a positive number'],
    \ 'wplus_gitgutter_file_size_limit': [0, '', 500000, 'a non-negative number'],
    \ 'wplus_fold_min_lines': [0, '', 1, 'a non-negative number'],
    \ 'wplus_log_level': [0, 4, 0, '0..4 (0=off, 1=error, 2=warn, 3=info, 4=debug)'],
    \ 'wplus_log_max_bytes': [1024, '', 1048576, 'a positive number'],
    \ }

let s:boolean_specs = {
    \ 'wplus_lsp_auto_hover': [1, '0 or 1'],
    \ 'wplus_lsp_hover_translate': [0, '0 or 1'],
    \ 'wplus_lsp_debug': [0, '0 or 1'],
    \ 'wplus_lsp_log_enabled': [0, '0 or 1'],
    \ 'wplus_log_payload': [0, '0 or 1'],
    \ 'wplus_lsp_inlay_hints': [1, '0 or 1'],
    \ 'wplus_lsp_auto_complete': [1, '0 or 1'],
    \ 'wplus_lsp_native_keymaps': [0, '0 or 1'],
    \ 'wplus_finder_preview': [1, '0 or 1'],
    \ 'wplus_finder_enabled': [1, '0 or 1'],
    \ 'wplus_lsp_virtual_diag': [1, '0 or 1'],
    \ 'wplus_statusline_breadcrumbs': [1, '0 or 1'],
    \ 'wplus_markdown_scroll_sync': [1, '0 or 1'],
    \ 'wplus_markdown_live': [1, '0 or 1'],
    \ 'wplus_markdown_auto_refresh': [1, '0 or 1'],
    \ 'wplus_ai_suggest_project_context': [1, '0 or 1'],
    \ 'wplus_ai_suggest_repo_index': [1, '0 or 1'],
    \ 'wplus_ai_suggest_index_cache': [1, '0 or 1'],
    \ 'wplus_ai_tab_complete': [1, '0 or 1'],
    \ 'wplus_ai_suggest_enabled': [1, '0 or 1'],
    \ 'wplus_ai_suggest_debug': [0, '0 or 1'],
    \ 'wplus_ai_enabled': [1, '0 or 1'],
    \ 'wplus_ai_ollama_fim': [0, '0 or 1'],
    \ 'wplus_ai_ollama_think': [0, '0 or 1'],
    \ 'wplus_ai_block_sensitive_context': [1, '0 or 1'],
    \ 'wplus_ai_allow_sensitive_context': [0, '0 or 1'],
    \ 'wplus_stickyscroll_enabled': [1, '0 or 1'],
    \ 'wplus_replace_enabled': [1, '0 or 1'],
    \ 'wplus_conflict_auto_highlight': [1, '0 or 1'],
    \ 'wplus_format_on_save': [0, '0 or 1'],
    \ 'wplus_gitgutter_disable_on_large_files': [1, '0 or 1'],
    \ 'wplus_grep_ignore_vcs': [1, '0 or 1'],
    \ 'wplus_history_project_only': [0, '0 or 1'],
    \ 'wplus_project_trust_all': [0, '0 or 1'],
    \ 'wplus_run_use_terminal': [1, '0 or 1'],
    \ 'wplus_update_auto_check': [0, '0 or 1'],
    \ 'wplus_vscode_keymaps': [0, '0 or 1'],
    \ 'wplus_blame_enabled_flag': [1, '0 or 1'],
    \ 'wplus_project_verbose': [0, '0 or 1'],
    \ 'wplus_theme_auto': [1, '0 or 1'],
    \ 'wplus_colorscheme_auto': [1, '0 or 1'],
    \ 'wplus_colorscheme_auto_detect': [1, '0 or 1'],
    \ 'wplus_session_autoload': [0, '0 or 1'],
    \ 'wplus_session_autosave': [1, '0 or 1'],
    \ 'wplus_session_auto_restore': [0, '0 or 1'],
    \ 'wplus_session_auto_save': [1, '0 or 1'],
    \ }

" Option specs: [min, max, default, description]
let s:float_specs = {
    \ 'wplus_ai_temperature': [0.0, 2.0, 0.7, 'a number between 0.0 and 2.0'],
    \ 'wplus_ai_suggest_temperature': [0.0, 2.0, 0.2, 'a number between 0.0 and 2.0'],
    \ 'wplus_finder_width_ratio': [0.1, 1.0, 0.7, 'a number between 0.1 and 1.0'],
    \ 'wplus_finder_height_ratio': [0.1, 1.0, 0.4, 'a number between 0.1 and 1.0'],
    \ }

" Option specs: [allowed values, default, description]
let s:string_specs = {
    \ 'wplus_indent_char': ['', '▏', 'a single character'],
    \ 'wplus_blame_prefix': ['', '   ', 'a string'],
    \ 'wplus_blame_template': ['', '<author>, <date> • <summary>', 'a string'],
    \ 'wplus_blame_date_format': ['', '%y/%m/%d', 'a string'],
    \ 'wplus_markdown_backend': [['auto', 'vim', 'pandoc', 'cmark'], 'auto', 'auto|vim|pandoc|cmark'],
    \ 'wplus_markdown_theme': [['auto', 'light', 'dark'], 'auto', 'auto|light|dark'],
    \ 'wplus_markdown_browser': ['', '', 'a string'],
    \ 'wplus_gitgutter_sign_add': ['', '┃', 'a string'],
    \ 'wplus_gitgutter_sign_change': ['', '┃', 'a string'],
    \ 'wplus_gitgutter_sign_delete': ['', '▁', 'a string'],
    \ 'wplus_marks_sign_prefix': ['', '', 'a string'],
    \ 'wplus_project_config': ['', '.wplus.vim', 'a string'],
    \ 'wplus_log_file': ['', '', 'a path string'],
    \ 'wplus_project_trust_file': ['', expand('~/.vim/wplus-trust.json'), 'a string'],
    \ 'wplus_python_venv': ['', '', 'a string'],
    \ 'wplus_scratch_file': ['', expand('~/.vim/scratch.txt'), 'a string'],
    \ 'wplus_scratch_ft': ['', 'markdown', 'a string'],
    \ 'wplus_scratch_position': [['botright', 'belowright', 'topleft', 'aboveleft'], 'botright', 'botright|belowright|topleft|aboveleft'],
    \ 'wplus_session_dir': ['', '~/.vim/sessions', 'a string'],
    \ 'wplus_terminal_position': [['bottom', 'top', 'left', 'right'], 'bottom', 'bottom|top|left|right'],
    \ 'wplus_fold_method': [['indent', 'lsp', 'syntax'], 'indent', 'indent|lsp|syntax'],
    \ 'wplus_theme': ['', 'default', 'a string'],
    \ 'wplus_grep_backend': [['', 'rg', 'git', 'grep', 'findstr'], '', 'auto|rg|git|grep|findstr'],
    \ 'wplus_todo_grep_backend': [['', 'rg', 'git', 'grep', 'findstr'], '', 'auto|rg|git|grep|findstr'],
    \ 'wplus_lsp_signcolumn': [['yes', 'no', 'auto'], 'yes', 'yes|no|auto'],
    \ 'wplus_ai_provider': ['', 'openai', 'a string'],
    \ 'wplus_ai_api_key': ['', '', 'a string'],
    \ 'wplus_ai_model': ['', '', 'a string'],
    \ 'wplus_ai_completion_model': ['', '', 'a string'],
    \ 'wplus_ai_commit_prompt': ['', '', 'a string'],
    \ 'wplus_ai_endpoint': ['', '', 'a string'],
    \ 'wplus_ai_openai_endpoint': ['', '', 'a string'],
    \ 'wplus_ai_gemini_endpoint': ['', '', 'a string'],
    \ 'wplus_ai_ollama_host': ['', 'http://localhost:11434', 'a string'],
    \ 'wplus_ai_azure_resource': ['', '', 'a string'],
    \ 'wplus_ai_azure_deployment': ['', '', 'a string'],
    \ 'wplus_ai_azure_api_version': ['', '2024-02-15-preview', 'a string'],
    \ 'wplus_ai_openai_reasoning_effort': ['', '', 'a string'],
    \ 'wplus_ai_suggest_reasoning_effort': ['', '', 'a string'],
    \ 'wplus_ai_hover_reasoning_effort': ['', 'none', 'a string'],
    \ }

" Option specs: [default, description] for list-typed and dict-typed options.
let s:list_specs = {
    \ 'wplus_ai_sensitive_files': [
    \   ['.env', '.env.*', '*.pem', '*.key', '*.p12', '*.pfx',
    \    '*credential*', '*credentials*', '*secret*', '*secrets*', '*password*', '*token*'],
    \   'a list'],
    \ 'wplus_explorer_ignore': [[], 'a list'],
    \ 'wplus_fold_ft_exclude':
    \   [['help', 'quickfix', 'qf', 'undotree', 'explorer', 'tagbar'], 'a list'],
    \ 'wplus_illuminate_ft_block':
    \   [['NERDTree', 'tagbar', 'undotree', 'fzf', 'help', 'qf'], 'a list'],
    \ 'wplus_indent_ft_exclude':
    \   [['json', 'markdown', 'help', 'startify', 'NERDTree', 'tagbar', 'undotree',
    \     'wplusexplorer', 'wpluskeys', 'qf'], 'a list'],
    \ 'wplus_todo_keywords':
    \   [['TODO', 'FIXME', 'XXX', 'NOTE', 'BUG', 'HACK', 'WARN'], 'a list'],
    \ }

let s:dict_specs = {
    \ 'wplus_ai_ollama_options': [{}, 'a dictionary'],
    \ 'wplus_pairs_map': [{
    \   '(': ')', '[': ']', '{': '}', '"': '"', "'": "'", '`': '`',
    \   }, 'a dictionary'],
    \ 'wplus_run_commands': [{}, 'a dictionary'],
    \ 'wplus_build_commands': [{}, 'a dictionary'],
    \ 'wplus_test_commands': [{}, 'a dictionary'],
    \ 'wplus_lsp_servers': [{
    \   'go': ['gopls'],
    \   'c': ['clangd'],
    \   'cpp': ['clangd'],
    \   'python': ['pyright-langserver', '--stdio'],
    \   'dart': ['dart', 'language-server', '--protocol=lsp'],
    \   'rust': ['rust-analyzer'],
    \   'typescript': ['typescript-language-server', '--stdio'],
    \   'javascript': ['typescript-language-server', '--stdio'],
    \   'typescriptreact': ['typescript-language-server', '--stdio'],
    \   'javascriptreact': ['typescript-language-server', '--stdio'],
    \   'html': ['vscode-html-language-server', '--stdio'],
    \   'css': ['vscode-css-language-server', '--stdio'],
    \   'json': ['vscode-json-language-server', '--stdio'],
    \   'yaml': ['yaml-language-server', '--stdio'],
    \   'sh': ['bash-language-server', 'start'],
    \   'bash': ['bash-language-server', 'start'],
    \   'lua': ['lua-language-server'],
    \   'markdown': ['marksman', 'server'],
    \   'cs': [
    \     {'cmd': ['csharp-ls']},
    \     {'cmd': ['omnisharp', '--languageserver']},
    \     {'cmd': ['OmniSharp', '--languageserver']},
    \   ],
    \   }, 'a dictionary'],
    \ }

function! s:apply_integer(name, spec) abort
    if !exists('g:' . a:name) | return '' | endif
    let l:val = g:[a:name]
    let l:min = a:spec[0]
    let l:max = a:spec[1]
    if type(l:val) != v:t_number || l:val < l:min || (l:max !=# '' && l:val > l:max)
        let g:[a:name] = a:spec[2]
        return printf('%s must be %s, reset to %s', a:name, a:spec[3], a:spec[2])
    endif
    return ''
endfunction

function! s:apply_boolean(name, spec) abort
    if !exists('g:' . a:name) | return '' | endif
    let l:val = g:[a:name]
    if type(l:val) == v:t_bool
        let g:[a:name] = l:val ? 1 : 0
        return ''
    endif
    if type(l:val) != v:t_number || index([0, 1], l:val) < 0
        let g:[a:name] = a:spec[0]
        return printf('%s must be %s, reset to %s', a:name, a:spec[1], a:spec[0])
    endif
    return ''
endfunction

function! s:apply_float(name, spec) abort
    if !exists('g:' . a:name) | return '' | endif
    let l:val = g:[a:name]
    if (type(l:val) != v:t_float && type(l:val) != v:t_number)
        \ || l:val < a:spec[0] || l:val > a:spec[1]
        let g:[a:name] = a:spec[2]
        return printf('%s must be %s, reset to %s',
            \ a:name, a:spec[3], string(a:spec[2]))
    endif
    return ''
endfunction

function! s:apply_string(name, spec) abort
    if !exists('g:' . a:name) | return '' | endif
    let l:val = g:[a:name]
    let l:allowed = a:spec[0]
    let l:valid = type(l:val) == v:t_string
    if l:valid && type(l:allowed) == v:t_list
        let l:valid = index(l:allowed, l:val) >= 0
    elseif l:valid && a:name ==# 'wplus_indent_char'
        let l:valid = strchars(l:val) == 1
    endif
    if !l:valid
        let g:[a:name] = a:spec[1]
        return printf('%s must be %s, reset to %s',
            \ a:name, a:spec[2], empty(a:spec[1]) ? 'empty' : a:spec[1])
    endif
    return ''
endfunction

function! s:apply_list(name, spec) abort
    if !exists('g:' . a:name) | return '' | endif
    if type(g:[a:name]) != v:t_list
        let g:[a:name] = deepcopy(a:spec[0])
        return printf('%s must be %s, reset to default', a:name, a:spec[1])
    endif
    return ''
endfunction

function! s:apply_dict(name, spec) abort
    if !exists('g:' . a:name) | return '' | endif
    if type(g:[a:name]) != v:t_dict
        let g:[a:name] = deepcopy(a:spec[0])
        return printf('%s must be %s, reset to default', a:name, a:spec[1])
    endif
    return ''
endfunction

function! wplus#config#validate() abort
    let l:warnings = []

    for [l:name, l:spec] in items(s:integer_specs)
        let l:warning = s:apply_integer(l:name, l:spec)
        if !empty(l:warning) | call add(l:warnings, l:warning) | endif
    endfor
    for [l:name, l:spec] in items(s:boolean_specs)
        let l:warning = s:apply_boolean(l:name, l:spec)
        if !empty(l:warning) | call add(l:warnings, l:warning) | endif
    endfor
    for [l:name, l:spec] in items(s:float_specs)
        let l:warning = s:apply_float(l:name, l:spec)
        if !empty(l:warning) | call add(l:warnings, l:warning) | endif
    endfor
    for [l:name, l:spec] in items(s:string_specs)
        let l:warning = s:apply_string(l:name, l:spec)
        if !empty(l:warning) | call add(l:warnings, l:warning) | endif
    endfor
    for [l:name, l:spec] in items(s:list_specs)
        let l:warning = s:apply_list(l:name, l:spec)
        if !empty(l:warning) | call add(l:warnings, l:warning) | endif
    endfor
    for [l:name, l:spec] in items(s:dict_specs)
        let l:warning = s:apply_dict(l:name, l:spec)
        if !empty(l:warning) | call add(l:warnings, l:warning) | endif
    endfor
    " Validate all module toggles (wplus_<module>_enabled) not covered above.
    for l:name in sort(keys(filter(copy(g:), 'v:key =~# "\\m^wplus_\\w\\+_enabled$"')))
        if has_key(s:boolean_specs, l:name) | continue | endif
        let l:val = g:[l:name]
        if type(l:val) == v:t_bool
            let g:[l:name] = l:val ? 1 : 0
            continue
        endif
        if type(l:val) != v:t_number || index([0, 1], l:val) < 0
            let g:[l:name] = 1
            call add(l:warnings, printf('%s must be 0 or 1, reset to 1', l:name))
        endif
    endfor
    return l:warnings
endfunction
