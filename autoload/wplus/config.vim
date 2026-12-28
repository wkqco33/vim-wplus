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
    \ 'wplus_ai_suggest_context_lines': [0, '', 100, 'a non-negative number'],
    \ 'wplus_ai_suggest_suffix_lines': [0, '', 30, 'a non-negative number'],
    \ 'wplus_ai_suggest_delay': [0, '', 500, 'a non-negative number'],
    \ 'wplus_ai_suggest_timeout': [0, '', 10, 'a non-negative number'],
    \ 'wplus_ai_suggest_max_lines': [1, '', 5, 'a positive number'],
    \ 'wplus_ai_suggest_max_tokens': [1, '', 256, 'a positive number'],
    \ 'wplus_ai_max_tokens': [1, '', 2048, 'a positive number'],
    \ 'wplus_ai_timeout': [0, '', 30, 'a non-negative number'],
    \ 'wplus_ai_commit_max_tokens': [1, '', 2048, 'a positive number'],
    \ 'wplus_ai_commit_diff_max_bytes': [0, '', 32768, 'a non-negative number'],
    \ 'wplus_ai_response_max_bytes': [0, '', 1048576, 'a non-negative number'],
    \ 'wplus_ai_request_max_bytes': [0, '', 262144, 'a non-negative number'],
    \ 'wplus_stickyscroll_max_lines': [1, 10, 3, '1..10'],
    \ 'wplus_finder_fuzzy_limit': [1, '', 10000, 'a positive number'],
    \ 'wplus_grep_max_results': [1, '', 5000, 'a positive number'],
    \ 'wplus_session_max_files': [1, '', 50, 'a positive number'],
    \ 'wplus_terminal_height': [1, '', 15, 'a positive number'],
    \ 'wplus_gitgutter_file_size_limit': [0, '', 500000, 'a non-negative number'],
    \ }

let s:boolean_specs = {
    \ 'wplus_lsp_auto_hover': [1, '0 or 1'],
    \ 'wplus_lsp_hover_translate': [0, '0 or 1'],
    \ 'wplus_lsp_debug': [0, '0 or 1'],
    \ 'wplus_lsp_log_enabled': [0, '0 or 1'],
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
    \ 'wplus_markdown_backend': [['auto', 'vim', 'pandoc', 'cmark'], 'auto', 'auto|vim|pandoc|cmark'],
    \ 'wplus_markdown_theme': [['auto', 'light', 'dark'], 'auto', 'auto|light|dark'],
    \ 'wplus_markdown_browser': ['', '', 'a string'],
    \ }

function! s:apply_integer(name, spec) abort
    if !exists('g:' . a:name) | return '' | endif
    let l:val = g:[a:name]
    let l:min = a:spec[0]
    let l:max = a:spec[1]
    if type(l:val) != v:t_number || l:val < l:min || (l:max !=# '' && l:val > l:max)
        let g:[a:name] = a:spec[2]
        return printf('[wplus] Warning: %s must be %s, reset to %s', a:name, a:spec[3], a:spec[2])
    endif
    return ''
endfunction

function! s:apply_boolean(name, spec) abort
    if !exists('g:' . a:name) | return '' | endif
    let l:val = g:[a:name]
    if type(l:val) != v:t_number || index([0, 1], l:val) < 0
        let g:[a:name] = a:spec[0]
        return printf('[wplus] Warning: %s must be %s, reset to %s', a:name, a:spec[1], a:spec[0])
    endif
    return ''
endfunction

function! s:apply_float(name, spec) abort
    if !exists('g:' . a:name) | return '' | endif
    let l:val = g:[a:name]
    if (type(l:val) != v:t_float && type(l:val) != v:t_number)
        \ || l:val < a:spec[0] || l:val > a:spec[1]
        let g:[a:name] = a:spec[2]
        return printf('[wplus] Warning: %s must be %s, reset to %s',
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
        return printf('[wplus] Warning: %s must be %s, reset to %s',
            \ a:name, a:spec[2], empty(a:spec[1]) ? 'empty' : a:spec[1])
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
    " Validate all module toggles (wplus_<module>_enabled) not covered above.
    for l:name in sort(keys(filter(copy(g:), 'v:key =~# "\\m^wplus_\\w\\+_enabled$"')))
        if has_key(s:boolean_specs, l:name) | continue | endif
        let l:val = g:[l:name]
        if type(l:val) != v:t_number || index([0, 1], l:val) < 0
            let g:[l:name] = 1
            call add(l:warnings, printf('[wplus] Warning: %s must be 0 or 1, reset to 1', l:name))
        endif
    endfor
    return l:warnings
endfunction
