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

function! Test_config_numeric_bool_float_string_validation() abort
    let l:saved = {}
    for l:name in [
        \ 'wplus_ai_suggest_delay', 'wplus_explorer_width', 'wplus_finder_width_ratio',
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
