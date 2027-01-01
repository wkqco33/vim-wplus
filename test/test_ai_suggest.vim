" test_ai_suggest.vim — Ghost Text context and output quality.

function! Test_ai_suggest_prompt_has_language_and_cursor_contract() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_model = 'test-model'
    let g:wplus_ai_api_key = 'dummy-key'
    let g:wplus_ai_completion_model = ''
    let g:wplus_ai_ollama_fim = 0

    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, ['def greet(name):', '    return '])
    call cursor(2, 12)

    let l:data = json_decode(wplus#ai#_test_build_suggest_payload('def greet(name):\n    return ', ''))
    let l:system = l:data.messages[0].content
    let l:user = l:data.messages[1].content
    call assert_match('for python', l:system, 'Completion prompt should identify the buffer language')
    call assert_match('<CURSOR>', l:user, 'Chat fallback should provide an unambiguous cursor marker')
    call assert_match('Do not repeat', l:user, 'Chat fallback should explicitly forbid prefix/suffix repetition')

    bwipeout!
endfunction

function! Test_ai_suggest_context_keeps_definition_line() abort
    call wplus#ai#setup()
    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, ['def greet(name):', '    return name'])
    call cursor(2, 17)
    let l:prefix = wplus#ai#context#get_prefix(2, 17, 50)
    call assert_match('def greet', l:prefix, 'Prefix should include the enclosing definition')
    bwipeout!
endfunction

function! Test_ai_suggest_trims_echoed_context() abort
    call wplus#ai#setup()
    let l:clean = wplus#ai#security#trim_suggest_content("return value\n}", '}', '    return ')
    call assert_equal('value', l:clean, 'Suggestion should remove echoed prefix and suffix text')
    let l:indented = wplus#ai#security#clean_suggest_content("\n    if ready:\n        return value\n")
    call assert_equal("\n    if ready:\n        return value\n", l:indented, 'Suggestion cleanup must preserve code whitespace')
endfunction

function! Test_ai_fim_unsupported_errors_are_detected() abort
    call wplus#ai#setup()
    call assert_true(wplus#ai#provider#is_fim_unsupported_error('model does not support suffix'), 'Ollama suffix capability errors should trigger chat fallback')
    call assert_true(wplus#ai#provider#is_fim_unsupported_error('insert is not supported for this model'), 'Ollama insert capability errors should trigger chat fallback')
    call assert_false(wplus#ai#provider#is_fim_unsupported_error('connection timeout'), 'Transport errors are not FIM capability errors')
endfunction

function! Test_ai_code_command_uses_completion_model() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_model = 'command-model'
    let g:wplus_ai_completion_model = 'completion-model'
    let g:wplus_ai_api_key = 'dummy-key'
    let l:data = json_decode(wplus#ai#_test_build_completion_payload('complete this'))
    call assert_equal('completion-model', l:data.model, 'Code completion commands should use the completion model')
    let g:wplus_ai_completion_model = ''
endfunction

function! Test_ai_suggest_accepts_float_delay() abort
    call wplus#ai#setup()
    let g:wplus_ai_suggest_enabled = 1
    " A Float delay (e.g. 500.0) must be normalized to a Number so that
    " timer_start() never raises E805 "Using a Float as a Number".
    let g:wplus_ai_suggest_delay = 500.0
    call assert_equal(500, wplus#ai#suggest#_test_compute_delay(), 'Float delay must be normalized to integer ms')
    call assert_equal(v:t_number, type(wplus#ai#suggest#_test_compute_delay()), 'Normalized delay must be a Number')
    " A numeric String config must also coerce safely.
    let g:wplus_ai_suggest_delay = '300'
    call assert_equal(300, wplus#ai#suggest#_test_compute_delay(), 'Numeric string delay must coerce to integer ms')
    " Rapid typing must not double the delay: that only postpones the
    " suggestion at the moment the user pauses.
    let g:wplus_ai_suggest_delay = 200.0
    call assert_equal(200, wplus#ai#suggest#_test_compute_delay(), 'Delay must not grow after rapid typing')
endfunction

function! Test_ai_completion_model_controls_token_parameter() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_model = 'gpt-4o'
    let g:wplus_ai_completion_model = 'gpt-5-mini'
    let g:wplus_ai_api_key = 'dummy-key'
    let l:data = json_decode(wplus#ai#_test_build_suggest_payload('x', ''))
    call assert_true(has_key(l:data, 'max_completion_tokens'), 'Completion model token parameter should be selected independently')
    call assert_false(has_key(l:data, 'max_tokens'), 'Completion payload must not use legacy token parameter for gpt-5')
    let g:wplus_ai_completion_model = ''
endfunction

" ── Quality regressions (ghost text overhaul) ────────────────────────────────

function! s:openai_suggest_env() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_model = 'test-model'
    let g:wplus_ai_api_key = 'dummy-key'
    let g:wplus_ai_completion_model = ''
    let g:wplus_ai_ollama_fim = 0
endfunction

function! Test_ai_suggest_prompt_places_cursor_marker_inline() abort
    call s:openai_suggest_env()
    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    let l:data = json_decode(wplus#ai#_test_build_suggest_payload("def f(user):\n    if user.", "\n    return 1"))
    let l:user = l:data.messages[1].content
    " The marker must sit exactly between prefix and suffix. A newline before
    " the marker tells the model the cursor is at the start of a new line.
    call assert_match('if user\.<CURSOR>\n    return 1', l:user)
    call assert_notmatch('</PREFIX>', l:user, 'Closing tag must match the opening tag')
    bwipeout!
endfunction

function! Test_ai_suggest_context_uses_byte_columns_for_multibyte() abort
    call wplus#ai#setup()
    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, 'msg = "한글" + name')
    " col('.') is a byte index: cursor right after '+ '.
    let l:col = stridx(getline(1), '+ ') + 3
    call assert_equal('msg = "한글" + ', wplus#ai#context#get_prefix(1, l:col, 50))
    call assert_equal('name', wplus#ai#context#get_suffix(1, l:col, 0))
    bwipeout!
endfunction

function! Test_ai_suggest_prefix_is_not_cut_at_function_boundary() abort
    call wplus#ai#setup()
    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    let l:lines = ['import os', '']
    for l:i in range(1, 30)
        call add(l:lines, 'def helper' . l:i . '():')
        call add(l:lines, '    return ' . l:i)
    endfor
    call add(l:lines, 'x = ')
    call setline(1, l:lines)
    let l:prefix = wplus#ai#context#get_prefix(len(l:lines), 5, 100)
    call assert_match('import os', l:prefix, 'Imports within the line budget must stay in the prompt')
    bwipeout!
endfunction

function! Test_ai_suggest_trims_overlap_with_current_line_suffix() abort
    call wplus#ai#setup()
    call assert_equal('a, b', wplus#ai#security#trim_suggest_content('a, b)', ')', 'foo('))
    call assert_equal('x', wplus#ai#security#trim_suggest_content('x]);', "]);\nnext()", 'call([')) 
    " A balanced insertion owns its closer; the suffix closer is a different one.
    call assert_equal('len(users)', wplus#ai#security#trim_suggest_content('len(users)', ')', 'str('))
    call assert_equal('hello', wplus#ai#security#trim_suggest_content('hello";', '";', 'print("'))
    " Multi-line insertions are left alone: their last line does not touch the suffix.
    call assert_equal("a,\n  b", wplus#ai#security#trim_suggest_content("a,\n  b", ')', 'foo('))
endfunction

function! Test_ai_suggest_advance_matches_typed_text() abort
    call assert_equal('e >= 18:', wplus#ai#suggest#_test_advance('age >= 18:', 'ag'))
    call assert_equal('', wplus#ai#suggest#_test_advance('age', 'age'))
    call assert_equal(v:null, wplus#ai#suggest#_test_advance('age', 'ax'))
endfunction

function! Test_ai_suggest_type_through_keeps_suggestion() abort
    call wplus#ai#setup()
    let g:wplus_ai_suggest_enabled = 1
    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile
    " Normal mode clamps the cursor to the last character; onemore mirrors
    " the insert-mode cursor sitting after the end of the line.
    let l:save_ve = &virtualedit
    set virtualedit=onemore
    call setline(1, '    if user.')
    call cursor(1, 13)
    call wplus#ai#suggest#set_test_content('age >= 18:')
    call setline(1, '    if user.ag')
    call cursor(1, 15)
    call wplus#ai#suggest#_test_on_text_changed()
    call assert_true(wplus#ai#suggest#has_suggestion(), 'Typing the suggested text must not discard the suggestion')
    call assert_equal('e >= 18:', wplus#ai#suggest#_test_content())

    call setline(1, '    if user.agx')
    call cursor(1, 16)
    call wplus#ai#suggest#_test_on_text_changed()
    call assert_false(wplus#ai#suggest#has_suggestion(), 'Diverging input must discard the suggestion')
    call wplus#ai#suggest#dismiss()
    let &virtualedit = l:save_ve
    bwipeout!
endfunction

function! Test_ai_suggest_accept_inserts_without_reindent() abort
    call wplus#ai#setup()
    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile autoindent shiftwidth=4 expandtab
    call setline(1, ['def f(users):', '    for u in users:', '        if u.)'])
    call cursor(3, 14)
    call wplus#ai#suggest#set_test_content("ok:\n            return u")
    let l:keys = wplus#ai#suggest#accept()
    " Compare bytes: regexpengine=1 cannot match "\<Cmd>" under UTF-8.
    call assert_equal("\<Cmd>", strpart(l:keys, 0, len("\<Cmd>")), 'Accept must apply text directly instead of replaying <CR> keys')
    call wplus#ai#suggest#apply_pending()
    call assert_equal(['def f(users):', '    for u in users:', '        if u.ok:', '            return u)'], getline(1, '$'))
    call assert_equal([4, 21], [line('.'), col('.')], 'Cursor must stop at the end of the inserted text, before the suffix')
    call assert_false(wplus#ai#suggest#has_suggestion())
    bwipeout!
endfunction

function! Test_ai_suggest_skips_mid_word_cursor() abort
    call wplus#ai#setup()
    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile
    call setline(1, 'foo = barbaz')
    call assert_true(wplus#ai#suggest#_test_mid_word(1, 10), 'Cursor inside an identifier should not request')
    call assert_false(wplus#ai#suggest#_test_mid_word(1, 13), 'End of line is a valid request point')
    call setline(1, 'foo(bar)')
    call assert_false(wplus#ai#suggest#_test_mid_word(1, 8), 'Before a closing bracket is a valid request point')
    bwipeout!
endfunction

function! Test_ai_suggest_listens_while_popup_visible() abort
    let g:wplus_ai_suggest_enabled = 1
    call wplus#ai#suggest#setup()
    call assert_true(exists('#WplusAISuggest#TextChangedP'), 'Typing with the LSP popup open fires TextChangedP, not TextChangedI')
endfunction

function! Test_ai_suggest_dismisses_on_cursor_moved_in_insert() abort
    let g:wplus_ai_suggest_enabled = 1
    call wplus#ai#suggest#setup()
    call assert_true(exists('#WplusAISuggest#CursorMovedI'),
        \ 'WplusAISuggest must listen to CursorMovedI to clear stale ghost text when cursor moves')

    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile
    call setline(1, ['hello world'])
    call cursor(1, 6)
    call wplus#ai#suggest#set_test_content('!')
    call assert_true(wplus#ai#suggest#has_suggestion())

    call cursor(1, 1)
    call wplus#ai#suggest#_test_on_cursor_moved()
    call assert_false(wplus#ai#suggest#has_suggestion(),
        \ 'Moving cursor away from anchor in insert mode must dismiss ghost text')
    bwipeout!
endfunction

function! Test_ai_context_cpp_and_c_no_regex_error() abort
    call wplus#ai#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=cpp
    call setline(1, [
        \ 'class Widget {',
        \ 'public:',
        \ '    int compute(int x) const {',
        \ '        return x + 1;',
        \ '    }',
        \ '};',
        \ ])
    call cursor(4, 9)

    let l:symbols = wplus#ai#context#extract_symbols()
    let l:scope = wplus#ai#context#get_scope()
    call assert_true(index(l:symbols, 'Widget') >= 0, 'C++ class symbol should be extracted without E54')
    call assert_true(index(l:symbols, 'compute') >= 0, 'C++ method symbol should be extracted without E54')
    call assert_equal('compute', l:scope, 'C++ enclosing function scope should be detected without E54')

    setlocal filetype=c
    call setline(1, [
        \ 'static int helper(void) {',
        \ '    return 0;',
        \ '}',
        \ ])
    call cursor(2, 5)
    let l:c_symbols = wplus#ai#context#extract_symbols()
    let l:c_scope = wplus#ai#context#get_scope()
    call assert_true(index(l:c_symbols, 'helper') >= 0, 'C function symbol should be extracted without E54')
    call assert_equal('helper', l:c_scope, 'C enclosing function scope should be detected without E54')

    bwipeout!
endfunction

function! Test_ai_suggest_non_fim_blocks_sensitive_prefix() abort
    call wplus#ai#setup()
    let l:saved_provider = g:wplus_ai_provider
    let l:saved_key = g:wplus_ai_api_key
    let l:saved_model = g:wplus_ai_model
    let l:saved_block = g:wplus_ai_block_sensitive_context
    let l:saved_allow = g:wplus_ai_allow_sensitive_context
    try
        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_api_key = 'dummy-key'
        let g:wplus_ai_model = 'test-model'
        let g:wplus_ai_block_sensitive_context = 1
        let g:wplus_ai_allow_sensitive_context = 0

        let s:suggest_cb_called = 0
        let l:res = wplus#ai#http#send_suggest_request('{"api_key": "abcdefghijklmnop"}', '', '', {-> [execute('let s:suggest_cb_called = 1')]})
        call assert_equal(0, l:res, 'Non-FIM suggest request must block sensitive prefix content before curl')
        call assert_equal(1, wplus#ai#http#_test_suggest_blocked(), 'Non-FIM suggest request must trigger sensitive-content block')
        call assert_equal(0, s:suggest_cb_called, 'Callback must not run for blocked suggest request')
    finally
        let g:wplus_ai_provider = l:saved_provider
        let g:wplus_ai_api_key = l:saved_key
        let g:wplus_ai_model = l:saved_model
        let g:wplus_ai_block_sensitive_context = l:saved_block
        let g:wplus_ai_allow_sensitive_context = l:saved_allow
    endtry
endfunction

function! Test_ai_suggest_empty_trimmed_response_clears_without_canceling_timer() abort
    call wplus#ai#setup()
    let l:saved_enabled = g:wplus_ai_suggest_enabled
    let l:saved_delay = g:wplus_ai_suggest_delay
    let l:saved_ve = &virtualedit
    try
        let g:wplus_ai_suggest_enabled = 1
        let g:wplus_ai_suggest_delay = 5000
        set virtualedit=onemore
        enew!
        setlocal buftype=nofile bufhidden=wipe noswapfile
        call setline(1, 'foo = ')
        call cursor(1, 7)

        call wplus#ai#suggest#_test_on_text_changed()
        call assert_true(wplus#ai#suggest#_test_has_pending_timer(), 'Debounce timer should be pending')

        call wplus#ai#suggest#set_test_content('old')
        let l:req = {
            \ 'bufnr': bufnr('%'),
            \ 'line': 1,
            \ 'col': 7,
            \ 'prefix': 'foo = ',
            \ 'suffix': '',
            \ 'fim': 1,
            \ }
        call wplus#ai#suggest#_test_handle_suggest_response(l:req, {'response': '@'})

        call assert_false(wplus#ai#suggest#has_suggestion(), 'Empty trimmed response should clear active suggestion')
        call assert_true(wplus#ai#suggest#_test_has_pending_timer(), 'Clearing stale suggestion must keep pending debounce timer alive')
    finally
        call wplus#ai#suggest#dismiss()
        let &virtualedit = l:saved_ve
        let g:wplus_ai_suggest_enabled = l:saved_enabled
        let g:wplus_ai_suggest_delay = l:saved_delay
        silent! bwipeout!
    endtry
endfunction

function! Test_ai_tab_complete_enabled_by_default_and_opt_out() abort
    let l:saved = g:wplus_ai_tab_complete
    try
        call assert_equal(1, g:wplus_ai_tab_complete, 'g:wplus_ai_tab_complete must default to 1')
        call wplus#ai#setup()
        call assert_match('WaiSmartTab', maparg('<Tab>', 'i'),
            \ 'Insert <Tab> should map to <Plug>WaiSmartTab by default')
        call assert_equal(-1, index(wplus#health#hijacked_native_keys(), 'i:<Tab>'),
            \ 'Default <Tab> SmartTab mapping must not trigger hijacked native key warning')

        let g:wplus_ai_tab_complete = 0
        silent! iunmap <Tab>
        call wplus#ai#setup()
        call assert_equal('', maparg('<Tab>', 'i'),
            \ 'Disabling wplus_ai_tab_complete must leave Insert <Tab> unmapped')

        inoremap <Tab> x
        call assert_true(index(wplus#health#hijacked_native_keys(), 'i:<Tab>') >= 0,
            \ 'Arbitrary Insert <Tab> mapping must still be flagged by health check')
    finally
        silent! iunmap <Tab>
        let g:wplus_ai_tab_complete = l:saved
        call wplus#ai#setup()
    endtry
endfunction
