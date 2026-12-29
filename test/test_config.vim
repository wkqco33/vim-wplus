" test/test_config.vim — Pure configuration validation coverage

function! s:set_and_validate(name, value) abort
    let g:[a:name] = a:value
    let l:warnings = wplus#config#validate()
    return {'value': g:[a:name], 'warnings': l:warnings}
endfunction

function! Test_config_defaults_are_valid() abort
    call wplus#config#validate()
    call assert_equal([], wplus#config#validate(),
        \ 'Default option values must pass validation without warnings')
endfunction

function! Test_config_boolean_accepts_vim_bool_values() abort
    let l:saved = {}
    for l:name in ['wplus_vscode_keymaps', 'wplus_fold_enabled', 'wplus_ai_block_sensitive_context']
        let l:saved[l:name] = exists('g:' . l:name) ? g:[l:name] : v:null
    endfor
    try
        let l:r = s:set_and_validate('wplus_vscode_keymaps', v:false)
        call assert_equal([], l:r.warnings, 'v:false must be accepted for boolean specs')
        call assert_equal(0, l:r.value, 'v:false must normalize to 0')

        let l:r = s:set_and_validate('wplus_vscode_keymaps', v:true)
        call assert_equal([], l:r.warnings, 'v:true must be accepted for boolean specs')
        call assert_equal(1, l:r.value, 'v:true must normalize to 1')

        let l:r = s:set_and_validate('wplus_fold_enabled', v:false)
        call assert_equal([], l:r.warnings, 'v:false module toggle must not warn')
        call assert_equal(0, l:r.value, 'v:false module toggle must stay disabled')

        let l:r = s:set_and_validate('wplus_ai_block_sensitive_context', v:false)
        call assert_equal([], l:r.warnings, 'v:false security toggle must not warn')
        call assert_equal(0, l:r.value, 'v:false security toggle must stay disabled')
    finally
        for [l:name, l:val] in items(l:saved)
            if type(l:val) == v:t_number || type(l:val) == v:t_string || type(l:val) == v:t_float
                let g:[l:name] = l:val
            else
                silent! unlet g:[l:name]
            endif
        endfor
    endtry
endfunction

function! Test_config_commit_diff_max_bytes_requires_positive() abort
    let l:saved = exists('g:wplus_ai_commit_diff_max_bytes') ? g:wplus_ai_commit_diff_max_bytes : v:null
    try
        let l:r = s:set_and_validate('wplus_ai_commit_diff_max_bytes', 0)
        call assert_equal(32768, l:r.value, 'Commit diff max bytes must be positive')
        call assert_true(!empty(l:r.warnings), 'Zero commit diff budget must warn')
    finally
        if type(l:saved) == v:t_number
            let g:wplus_ai_commit_diff_max_bytes = l:saved
        else
            silent! unlet g:wplus_ai_commit_diff_max_bytes
        endif
    endtry
endfunction

function! Test_config_extended_option_types_and_enums() abort
    let l:saved = {}
    for l:name in [
        \ 'wplus_ai_provider', 'wplus_grep_backend', 'wplus_todo_grep_backend',
        \ 'wplus_terminal_position', 'wplus_fold_method', 'wplus_scratch_position',
        \ 'wplus_lsp_signcolumn', 'wplus_fold_min_lines', 'wplus_blame_enabled_flag',
        \ 'wplus_explorer_ignore', 'wplus_ai_ollama_options', 'wplus_pairs_map',
        \ 'wplus_ai_hover_reasoning_effort',
        \ ]
        let l:saved[l:name] = exists('g:' . l:name) ? deepcopy(g:[l:name]) : v:null
    endfor
    try
        let l:r = s:set_and_validate('wplus_ai_provider', ['invalid-type'])
        call assert_equal('openai', l:r.value, 'Non-string AI provider must reset to openai')
        call assert_true(!empty(l:r.warnings), 'Non-string AI provider must warn')

        let l:r = s:set_and_validate('wplus_ai_provider', 'my-custom-provider')
        call assert_equal([], l:r.warnings, 'Custom provider names must be accepted')
        call assert_equal('my-custom-provider', l:r.value, 'Custom provider name must be preserved')

        let l:r = s:set_and_validate('wplus_ai_hover_reasoning_effort', 123)
        call assert_equal('none', l:r.value, 'Invalid hover reasoning effort must reset to none')

        let l:r = s:set_and_validate('wplus_grep_backend', 'bogus')
        call assert_equal('', l:r.value, 'Unknown grep backend must reset to auto')

        let l:r = s:set_and_validate('wplus_todo_grep_backend', 'bogus')
        call assert_equal('', l:r.value, 'Unknown todo grep backend must reset to auto')

        let l:r = s:set_and_validate('wplus_terminal_position', 'middle')
        call assert_equal('bottom', l:r.value, 'Unknown terminal position must reset to bottom')

        let l:r = s:set_and_validate('wplus_fold_method', 'bogus')
        call assert_equal('indent', l:r.value, 'Unknown fold method must reset to indent')

        let l:r = s:set_and_validate('wplus_scratch_position', 'bogus')
        call assert_equal('botright', l:r.value, 'Unknown scratch position must reset to botright')

        let l:r = s:set_and_validate('wplus_lsp_signcolumn', 'maybe')
        call assert_equal('yes', l:r.value, 'Unknown signcolumn mode must reset to yes')

        let l:r = s:set_and_validate('wplus_fold_min_lines', -1)
        call assert_equal(1, l:r.value, 'Negative fold min lines must reset to 1')

        let l:r = s:set_and_validate('wplus_blame_enabled_flag', v:false)
        call assert_equal([], l:r.warnings, 'v:false blame toggle must be accepted')
        call assert_equal(0, l:r.value, 'v:false blame toggle must normalize to 0')

        let l:r = s:set_and_validate('wplus_explorer_ignore', 'not-a-list')
        call assert_equal([], l:r.value, 'Invalid list option must reset to its default')
        call assert_true(!empty(l:r.warnings), 'Invalid list option must warn')

        let l:r = s:set_and_validate('wplus_ai_ollama_options', 'not-a-dict')
        call assert_equal({}, l:r.value, 'Invalid dict option must reset to its default')
        call assert_true(!empty(l:r.warnings), 'Invalid dict option must warn')

        let l:r = s:set_and_validate('wplus_pairs_map', 'not-a-dict')
        call assert_equal(')', get(l:r.value, '(', ''), 'Invalid pair map must reset to the default pairs')
        call assert_true(!empty(l:r.warnings), 'Invalid dict option must warn')
    finally
        for [l:name, l:val] in items(l:saved)
            if type(l:val) == v:t_number || type(l:val) == v:t_string || type(l:val) == v:t_float
                let g:[l:name] = l:val
            elseif type(l:val) == v:t_list || type(l:val) == v:t_dict
                let g:[l:name] = deepcopy(l:val)
            else
                silent! unlet g:[l:name]
            endif
        endfor
    endtry
endfunction

function! Test_config_numeric_bool_float_string_validation() abort
    let l:saved = {}
    for l:name in [
        \ 'wplus_ai_suggest_delay', 'wplus_explorer_width', 'wplus_finder_width_ratio',
        \ 'wplus_ai_suggest_index_max_files', 'wplus_ai_suggest_index_ttl',
        \ 'wplus_ai_suggest_repo_index', 'wplus_ai_suggest_index_cache',
        \ 'wplus_lsp_definition_split', 'wplus_vscode_keymaps', 'wplus_explorer_max_entries',
        \ 'wplus_stickyscroll_max_lines', 'wplus_indent_char', 'wplus_markdown_backend',
        \ 'wplus_ai_temperature', 'wplus_lsp_enabled',
        \ ]
        let l:saved[l:name] = exists('g:' . l:name) ? g:[l:name] : v:null
    endfor
    try
        let l:r = s:set_and_validate('wplus_ai_suggest_delay', 'bad')
        call assert_equal(500, l:r.value, 'Invalid numeric delay must reset to its default')
        call assert_true(!empty(l:r.warnings), 'Invalid numeric option must report a warning')

        let l:r = s:set_and_validate('wplus_explorer_width', 0)
        call assert_equal(35, l:r.value, 'Explorer width must be positive')

        let l:r = s:set_and_validate('wplus_finder_width_ratio', 2.0)
        call assert_equal(0.7, l:r.value, 'Finder ratio must be in 0.1..1.0')

        let l:r = s:set_and_validate('wplus_ai_temperature', 9)
        call assert_equal(0.7, l:r.value, 'AI temperature must be in 0.0..2.0')

        let l:r = s:set_and_validate('wplus_lsp_definition_split', 9)
        call assert_equal(0, l:r.value, 'Definition split must be 0..3')

        let l:r = s:set_and_validate('wplus_vscode_keymaps', 'yes')
        call assert_equal(0, l:r.value, 'Boolean option must reject non-numeric values')

        let l:r = s:set_and_validate('wplus_explorer_max_entries', 0)
        call assert_equal(1000, l:r.value, 'Explorer max entries must be positive')

        let l:r = s:set_and_validate('wplus_stickyscroll_max_lines', 11)
        call assert_equal(3, l:r.value, 'Sticky scroll max lines must be capped at 10')

        let l:r = s:set_and_validate('wplus_indent_char', 'ab')
        call assert_equal('▏', l:r.value, 'Indent char must be a single character')

        let l:r = s:set_and_validate('wplus_markdown_backend', 'unknown')
        call assert_equal('auto', l:r.value, 'Markdown backend must be a known backend')

        let l:r = s:set_and_validate('wplus_lsp_enabled', 'on')
        call assert_equal(1, l:r.value, 'Module toggles must be 0 or 1')

        " Valid values must stay unchanged
        let l:r = s:set_and_validate('wplus_ai_suggest_index_max_files', 0)
        call assert_equal(2000, l:r.value, 'Index max files must be positive')

        let l:r = s:set_and_validate('wplus_ai_suggest_index_ttl', -1)
        call assert_equal(60, l:r.value, 'Index TTL must be non-negative')

        let l:r = s:set_and_validate('wplus_ai_suggest_repo_index', 'yes')
        call assert_equal(1, l:r.value, 'Repo index toggle must be 0 or 1')

        let g:wplus_ai_suggest_delay = 250
        call assert_equal([], wplus#config#validate())
        call assert_equal(250, g:wplus_ai_suggest_delay)
    finally
        for [l:name, l:val] in items(l:saved)
            if type(l:val) == v:t_number || type(l:val) == v:t_string || type(l:val) == v:t_float
                let g:[l:name] = l:val
            else
                silent! unlet g:[l:name]
            endif
        endfor
    endtry
endfunction
