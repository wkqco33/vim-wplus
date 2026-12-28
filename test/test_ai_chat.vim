" test/test_ai_chat.vim — Multi-turn AI Chat panel, context mentions, and code extraction

let s:captured_prompt = ''

function! s:capture_ai_prompt(...) abort
    let s:captured_prompt = a:0 >= 1 ? a:1 : ''
    return 'fake-request'
endfunction

function! s:save_chat_globals() abort
    return {
        \ 'provider': g:wplus_ai_provider,
        \ 'model': g:wplus_ai_model,
        \ 'api_key': g:wplus_ai_api_key,
        \ 'azure_resource': g:wplus_ai_azure_resource,
        \ 'azure_deployment': g:wplus_ai_azure_deployment,
        \ 'block_sensitive': g:wplus_ai_block_sensitive_context,
        \ 'allow_sensitive': g:wplus_ai_allow_sensitive_context,
        \ }
endfunction

function! s:restore_chat_globals(saved) abort
    let g:wplus_ai_provider = a:saved.provider
    let g:wplus_ai_model = a:saved.model
    let g:wplus_ai_api_key = a:saved.api_key
    let g:wplus_ai_azure_resource = a:saved.azure_resource
    let g:wplus_ai_azure_deployment = a:saved.azure_deployment
    let g:wplus_ai_block_sensitive_context = a:saved.block_sensitive
    let g:wplus_ai_allow_sensitive_context = a:saved.allow_sensitive
endfunction

function! Test_ai_chat_multiturn_payload_all_providers() abort
    call wplus#ai#setup()
    let l:saved = s:save_chat_globals()
    try
        let l:msgs = [
            \ {'role': 'user', 'content': 'hello'},
            \ {'role': 'assistant', 'content': 'hi there'},
            \ {'role': 'user', 'content': 'explain foo'},
            \ ]

        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_model = 'gpt-4o'
        let g:wplus_ai_api_key = 'dummy'
        let l:oai = json_decode(wplus#ai#provider#build_chat_payload(l:msgs, 'sys prompt'))
        call assert_equal(4, len(l:oai.messages), 'OpenAI payload must include system + 3 turns')
        call assert_equal('system', l:oai.messages[0].role)
        call assert_equal('assistant', l:oai.messages[2].role)
        call assert_equal('explain foo', l:oai.messages[3].content)

        let g:wplus_ai_provider = 'claude'
        let g:wplus_ai_model = 'claude-3-5-sonnet'
        let l:cld = json_decode(wplus#ai#provider#build_chat_payload(l:msgs, 'sys prompt'))
        call assert_equal('sys prompt', l:cld.system)
        call assert_equal(3, len(l:cld.messages))
        call assert_equal('assistant', l:cld.messages[1].role)

        let g:wplus_ai_provider = 'ollama'
        let g:wplus_ai_model = 'qwen2.5-coder'
        let l:oll = json_decode(wplus#ai#provider#build_chat_payload(l:msgs, 'sys prompt'))
        call assert_equal(4, len(l:oll.messages))
        call assert_equal('assistant', l:oll.messages[2].role)

        let g:wplus_ai_provider = 'gemini'
        let g:wplus_ai_model = 'gemini-2.0-flash'
        let l:gem = json_decode(wplus#ai#provider#build_chat_payload(l:msgs, 'sys prompt'))
        call assert_equal('sys prompt', l:gem.systemInstruction.parts[0].text)
        call assert_equal(3, len(l:gem.contents))
        call assert_equal('model', l:gem.contents[1].role, 'Gemini must map assistant role to model')
        call assert_equal('explain foo', l:gem.contents[2].parts[0].text)
    finally
        call s:restore_chat_globals(l:saved)
    endtry
endfunction

function! Test_ai_chat_context_mentions_and_sensitive_block() abort
    call wplus#ai#setup()
    let l:saved = s:save_chat_globals()
    let l:root = tempname()
    let l:save_cwd = getcwd()
    let l:captured = []
    try
        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_model = 'gpt-4o'
        let g:wplus_ai_api_key = 'dummy'
        let g:wplus_ai_block_sensitive_context = 1
        let g:wplus_ai_allow_sensitive_context = 0

        call mkdir(l:root . '/.git', 'p')
        call mkdir(l:root . '/src', 'p')
        call wplus#root#clear_cache()

        let l:app_file = l:root . '/src/app.py'
        call writefile(['def calc(x):', '    return x + 1', 'y = calc(2)'], l:app_file)
        execute 'edit!' fnameescape(l:app_file)
        setlocal filetype=python
        let b:wplus_lsp_diags = {2: [{'sev': 1, 'msg': 'sample diag msg', 'col': 5}]}

        call wplus#ai#chat#clear()
        call wplus#ai#chat#_test_set_send_interceptor({msgs, sys, cb -> [add(l:captured, [msgs, sys]), cb('ok')]})
        call wplus#ai#chat#command(1, 1, 2, 'Explain @file @selection @diag')

        call assert_equal(1, len(l:captured), 'Safe target buffer must allow chat send')
        let l:sent_user = l:captured[0][0][-1].content
        call assert_match('src/app\.py', l:sent_user, '@file must include relative file path')
        call assert_match('def calc(x):', l:sent_user, '@file/@selection must include buffer code')
        call assert_match('sample diag msg', l:sent_user, '@diag must include LSP diagnostics')

        " Sensitive file (.env) must block @file mention and refuse request
        let l:captured = []
        let l:env_file = l:root . '/.env'
        call writefile(['SECRET_TOKEN=123456'], l:env_file)
        execute 'edit!' fnameescape(l:env_file)
        call wplus#ai#chat#clear()
        call wplus#ai#chat#command(0, 1, 1, 'Check @file')
        call assert_equal(0, len(l:captured), '.env target buffer must block chat @file request')

        " Normal filename with literal secret content must also block @file
        let l:bad_file = l:root . '/src/bad.py'
        call writefile(["api_key = 'abcdefghijklmnop'"], l:bad_file)
        execute 'edit!' fnameescape(l:bad_file)
        call wplus#ai#chat#clear()
        call wplus#ai#chat#command(0, 1, 1, 'Check @file')
        call assert_equal(0, len(l:captured), 'Secret content target buffer must block chat @file request')
    finally
        call wplus#ai#chat#_test_clear_send_interceptor()
        call wplus#ai#chat#clear()
        silent! execute 'cd' fnameescape(l:save_cwd)
        let l:cbuf = bufnr('^WplusAIChat$')
        if l:cbuf != -1
            silent! execute 'bwipeout!' l:cbuf
        endif
        silent! bwipeout!
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_chat_globals(l:saved)
    endtry
endfunction

function! Test_ai_chat_panel_history_and_code_block_extraction() abort
    call wplus#ai#setup()
    let l:saved = s:save_chat_globals()
    let l:saved_reg = getreg('"')
    try
        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_model = 'gpt-4o'
        let g:wplus_ai_api_key = 'dummy'

        enew!
        setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
        call setline(1, ['def hello():', '    pass'])

        call wplus#ai#chat#clear()
        let l:reply1 = "Here is an update:\n```python\ndef hello():\n    return 'hi'\n```"
        let l:reply2 = 'Second reply'
        let s:chat_turn = 0
        call wplus#ai#chat#_test_set_send_interceptor({msgs, sys, cb -> [
            \ execute('let s:chat_turn += 1'),
            \ cb(s:chat_turn == 1 ? l:reply1 : l:reply2),
            \ ]})

        call wplus#ai#chat#command(0, 1, 1, 'first question')
        call wplus#ai#chat#ask('second question')

        let l:hist = wplus#ai#chat#_test_history()
        call assert_equal(4, len(l:hist), 'History must store 2 user + 2 assistant messages')
        call assert_equal('user', l:hist[0].role)
        call assert_equal('assistant', l:hist[1].role)

        let l:cbuf = bufnr('^WplusAIChat$')
        call assert_true(l:cbuf != -1, 'WplusAIChat buffer must exist')
        let l:panel_text = join(getbufline(l:cbuf, 1, '$'), "\n")
        call assert_match('You', l:panel_text)
        call assert_match('AI', l:panel_text)
        call assert_match('Second reply', l:panel_text)

        " Extract first code block from assistant response and yank to register
        let l:extracted = wplus#ai#chat#extract_code_block()
        call assert_equal("def hello():\n    return 'hi'", l:extracted)
        call wplus#ai#chat#yank_block()
        call assert_equal("def hello():\n    return 'hi'", getreg('"'))

        call wplus#ai#chat#clear()
        call assert_equal(0, len(wplus#ai#chat#_test_history()), 'clear() must reset chat history')
    finally
        call setreg('"', l:saved_reg)
        call wplus#ai#chat#_test_clear_send_interceptor()
        call wplus#ai#chat#clear()
        let l:cbuf = bufnr('^WplusAIChat$')
        if l:cbuf != -1
            silent! execute 'bwipeout!' l:cbuf
        endif
        silent! bwipeout!
        call s:restore_chat_globals(l:saved)
    endtry
endfunction

function! Test_ai_chat_fix_diagnostic_uses_list_diagnostics() abort
    call wplus#ai#setup()
    let l:saved = s:save_chat_globals()
    try
        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_model = 'gpt-4o'
        let g:wplus_ai_api_key = 'dummy'
        enew!
        setlocal buftype=nofile bufhidden=wipe noswapfile filetype=c
        call setline(1, 'int x = ;')
        let b:wplus_lsp_diags = {1: [{'sev': 1, 'msg': 'undefined foo', 'col': 1}]}
        let s:captured_prompt = ''
        call wplus#ai#_test_set_send_interceptor(function('s:capture_ai_prompt'))
        try
            call wplus#ai#fix_diagnostic()
        catch
            call assert_report('fix_diagnostic must not fail on list diagnostics: ' . v:exception)
        endtry
        call assert_match('Diagnostic: undefined foo', s:captured_prompt,
            \ 'Diagnostic message must be included in the fix prompt')
    finally
        call wplus#ai#_test_clear_send_interceptor()
        silent! bwipeout!
        call s:restore_chat_globals(l:saved)
    endtry
endfunction

function! Test_ai_chat_selection_fallback_uses_current_buffer() abort
    call wplus#ai#setup()
    let l:saved = s:save_chat_globals()
    let l:captured = []
    try
        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_model = 'gpt-4o'
        let g:wplus_ai_api_key = 'dummy'
        enew!
        setlocal buftype= bufhidden=wipe noswapfile filetype=python
        call setline(1, ['line one = 1', 'line two = 2'])
        call wplus#ai#chat#clear()
        call wplus#ai#chat#_test_set_send_interceptor({msgs, sys, cb -> [add(l:captured, msgs), cb('ok')]})
        call wplus#ai#chat#ask('Summarize @selection')
        call assert_equal(1, len(l:captured), 'Chat request must be sent')
        let l:sent_user = l:captured[0][-1].content
        call assert_match('line one = 1', l:sent_user,
            \ '@selection without stored range must include current buffer lines')
        call assert_match('line two = 2', l:sent_user)
    finally
        call wplus#ai#chat#_test_clear_send_interceptor()
        call wplus#ai#chat#clear()
        let l:cbuf = bufnr('^WplusAIChat$')
        if l:cbuf != -1
            silent! execute 'bwipeout!' l:cbuf
        endif
        silent! bwipeout!
        call s:restore_chat_globals(l:saved)
    endtry
endfunction

function! Test_ai_chat_error_clears_pending_state() abort
    call wplus#ai#setup()
    let l:saved = s:save_chat_globals()
    try
        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_model = 'gpt-4o'
        let g:wplus_ai_api_key = 'dummy'
        enew!
        setlocal buftype=nofile bufhidden=wipe noswapfile
        call setline(1, ['hello'])
        call wplus#ai#chat#clear()
        call wplus#ai#chat#command(0, 1, 1, '')
        call wplus#ai#chat#_test_set_send_interceptor({msgs, sys, cb -> 'fake-request'})
        call wplus#ai#chat#ask('trigger error')
        call assert_equal(1, wplus#ai#chat#_test_is_pending())
        call wplus#ai#chat#_test_deliver_error('API Error: boom')
        call assert_equal(0, wplus#ai#chat#_test_is_pending(),
            \ 'Async AI error must clear the pending state')
        let l:cbuf = bufnr('^WplusAIChat$')
        let l:panel_text = l:cbuf == -1 ? '' : join(getbufline(l:cbuf, 1, '$'), "\n")
        call assert_notmatch('\.\.\. thinking \.\.\.', l:panel_text,
            \ 'Pending indicator must disappear after an error')
    finally
        call wplus#ai#chat#_test_clear_send_interceptor()
        call wplus#ai#chat#clear()
        let l:cbuf = bufnr('^WplusAIChat$')
        if l:cbuf != -1
            silent! execute 'bwipeout!' l:cbuf
        endif
        silent! bwipeout!
        call s:restore_chat_globals(l:saved)
    endtry
endfunction
