" test/test_ai_providers.vim — Test AI provider table and payload generation

function! Test_ai_providers_payload_tokens_and_temp() abort
    call wplus#ai#setup()
    let g:wplus_ai_suggest_max_tokens = 777
    let g:wplus_ai_suggest_temperature = 0.123

    for l:provider in ['openai', 'claude', 'azure', 'ollama', 'gemini']
        let g:wplus_ai_provider = l:provider
        let g:wplus_ai_model = 'test-model'
        let g:wplus_ai_api_key = 'dummy-key'
        let g:wplus_ai_azure_resource = 'res'
        let g:wplus_ai_azure_deployment = 'dep'
        let g:wplus_ai_azure_api_version = '2023-05-15'

        let l:payload_str = wplus#ai#_test_build_suggest_payload('def foo():', '    pass')
        call assert_true(!empty(l:payload_str), 'Payload should not be empty for provider: ' . l:provider)
        let l:data = json_decode(l:payload_str)

        if l:provider ==# 'ollama'
            call assert_equal(777, l:data.options.num_predict, 'Ollama num_predict mismatch')
            call assert_equal(0.123, l:data.options.temperature, 'Ollama temperature mismatch')
        elseif l:provider ==# 'gemini'
            call assert_equal(777, l:data.generationConfig.maxOutputTokens, 'Gemini maxOutputTokens mismatch')
            call assert_equal(0.123, l:data.generationConfig.temperature, 'Gemini temperature mismatch')
        else
            let l:max_tok = get(l:data, 'max_tokens', get(l:data, 'max_completion_tokens', 0))
            call assert_equal(777, l:max_tok, l:provider . ' max_tokens mismatch')
            call assert_equal(0.123, l:data.temperature, l:provider . ' temperature mismatch')
        endif
    endfor
endfunction

function! Test_ai_gemini_extract_and_error() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'gemini'
    let g:wplus_ai_model = 'gemini-2.0-flash'
    let g:wplus_ai_api_key = 'test-key'
    
    let l:sample_resp = {
        \ 'candidates': [{
        \   'content': {
        \     'parts': [{'text': 'print("hello gemini")'}]
        \   }
        \ }]
        \ }
    call assert_equal('print("hello gemini")', wplus#ai#provider#extract_content(l:sample_resp))

    let l:error_resp = {'error': {'message': 'Invalid API Key'}}
    call assert_equal('Invalid API Key', wplus#ai#provider#extract_error(l:error_resp))
endfunction

function! Test_ai_suggest_payload_includes_scope_and_symbols() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_model = 'test-model'
    let g:wplus_ai_api_key = 'dummy-key'
    let g:wplus_ai_ollama_fim = 0

    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, [
        \ 'def helper():',
        \ '    return 1',
        \ '',
        \ 'def foo():',
        \ '    x = helper()',
        \ '    ',
        \ ])
    call cursor(6, 1)

    let l:payload_str = wplus#ai#_test_build_suggest_payload('def foo():', '')
    let l:data = json_decode(l:payload_str)
    let l:user = l:data['messages'][-1].content
    call assert_match('def foo', l:user, 'Current scope should be injected into the suggest prompt')
    call assert_match('helper', l:user, 'Workspace symbols should be injected into the suggest prompt')

    bwipeout!
endfunction

function! Test_ai_completion_model_separate_from_default() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_model = 'deepseek-v4-flash'
    let g:wplus_ai_api_key = 'dummy-key'
    let g:wplus_ai_completion_model = 'qwen2.5-coder:3b'
    let g:wplus_ai_ollama_fim = 0

    " Command payload (commit/comment/refactor) must use the default model.
    let l:cmd_str = wplus#ai#_test_build_request_payload('Explain this code')
    let l:cmd = json_decode(l:cmd_str)
    call assert_equal('deepseek-v4-flash', l:cmd.model, 'Command requests should use the default model')

    " Suggest payload (chat path) must use the completion model.
    let l:sug_str = wplus#ai#_test_build_suggest_payload('def foo():', '')
    let l:sug = json_decode(l:sug_str)
    call assert_equal('qwen2.5-coder:3b', l:sug.model, 'Suggest (chat) should use the completion model')

    let g:wplus_ai_completion_model = ''
endfunction

function! Test_ai_suggest_accepts_completion_only_model() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_api_key = 'dummy-key'
    let g:wplus_ai_model = ''
    let g:wplus_ai_completion_model = 'qwen2.5-coder:3b'
    call assert_true(wplus#ai#http#_test_suggest_ready(), 'Ghost Text should work when only the completion model is configured')
    let g:wplus_ai_completion_model = ''
endfunction

function! Test_ai_completion_model_falls_back_to_default() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_model = 'deepseek-v4-flash'
    let g:wplus_ai_api_key = 'dummy-key'
    let g:wplus_ai_ollama_fim = 0
    let g:wplus_ai_completion_model = ''

    let l:sug_str = wplus#ai#_test_build_suggest_payload('def foo():', '')
    let l:sug = json_decode(l:sug_str)
    call assert_equal('deepseek-v4-flash', l:sug.model, 'Suggest should fall back to default model when completion model unset')
endfunction

function! Test_ai_completion_model_used_in_ollama_fim() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'ollama'
    let g:wplus_ai_model = 'deepseek-v4-flash'
    let g:wplus_ai_completion_model = 'qwen2.5-coder:3b'
    let g:wplus_ai_ollama_fim = 1

    let l:payload_str = wplus#ai#_test_build_suggest_payload('def foo():', '    return')
    let l:data = json_decode(l:payload_str)
    call assert_equal('qwen2.5-coder:3b', l:data.model, 'Ollama FIM should use the completion model')
    call assert_equal('def foo():', l:data.prompt, 'FIM prompt should be the prefix')
    call assert_equal('    return', l:data.suffix, 'FIM suffix should be preserved')

    let g:wplus_ai_completion_model = ''
endfunction

function! Test_ai_ollama_thinking_setting_is_enabled_in_payload() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'ollama'
    let g:wplus_ai_model = 'thinking-model'
    let g:wplus_ai_ollama_think = 0
    let l:data = json_decode(wplus#ai#_test_build_suggest_payload('x', ''))
    call assert_equal(v:false, l:data.think, 'Ghost Text must disable Ollama thinking when configured off')
    let g:wplus_ai_ollama_think = 1
    let l:data = json_decode(wplus#ai#_test_build_suggest_payload('x', ''))
    call assert_equal(v:true, l:data.think, 'Ghost Text must preserve enabled Ollama thinking')
    let g:wplus_ai_ollama_think = 0
endfunction

function! Test_ai_sanitizes_control_characters() abort
    call wplus#ai#setup()
    let l:clean = wplus#ai#_test_sanitize_text("ok\tline\nnext\<Esc>\<C-U>")
    call assert_equal("ok\tline\nnext", l:clean, 'AI output must not contain control characters')
endfunction

function! Test_ai_blocks_sensitive_context() abort
    call wplus#ai#setup()
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0
    call assert_true(wplus#ai#_test_is_sensitive("api_key = 'abcdefghijklmnop'"), 'Credential-like assignments must be blocked')
    call assert_true(wplus#ai#_test_is_sensitive("-----BEGIN PRIVATE KEY-----\nbase64-secret-material\n-----END PRIVATE KEY-----"), 'Private keys must be blocked')
    let g:wplus_ai_allow_sensitive_context = 1
    call assert_false(wplus#ai#_test_is_sensitive("api_key = 'allowed-by-explicit-override'"), 'Explicit override should be honored')
    let g:wplus_ai_allow_sensitive_context = 0
    call assert_false(wplus#ai#_test_is_sensitive("let g:wplus_ai_api_key = ''               \" API 키 필수 설정"), 'Empty quotes with inline comments must not be blocked')
    call assert_false(wplus#ai#_test_is_sensitive("let g:wplus_ai_api_key = $OPENAI_API_KEY  \" 환경 변수 권장"), 'Environment variable references with comments must not be blocked')
    call assert_false(wplus#ai#_test_is_sensitive("g:wplus_ai_api_key\nAuthorization: Bearer ollama\nsecret-api-key-12345"), 'Documentation/config references must not be blocked')
    unlet! g:wplus_ai_allow_sensitive_context
endfunction

function! Test_ai_blocks_common_credential_formats() abort
    call wplus#ai#setup()
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0

    for l:secret in [
        \ 'aws_access_key_id = AKIA1234567890ABCDEF',
        \ 'api_key = ghp_abcdefghijklmnopqrstuvwxyz0123456789',
        \ 'api_key = github_pat_abcdefghijklmnopqrstuvwxyz0123456789',
        \ ]
        call assert_true(wplus#ai#_test_is_sensitive(l:secret), 'Credential format must be blocked: ' . l:secret)
    endfor
endfunction

function! Test_ai_allows_safe_secret_references_when_protection_is_enabled() abort
    call wplus#ai#setup()
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0

    call assert_false(wplus#ai#_test_is_sensitive("let g:wplus_ai_api_key = ''"), 'Empty values are not secrets')
    call assert_false(wplus#ai#_test_is_sensitive('api_key = $OPENAI_API_KEY'), 'Environment references are safe')
    call assert_false(wplus#ai#_test_is_sensitive('api_key = config.api_key'), 'Member references are safe')
endfunction

function! Test_ai_unknown_provider_fails_loudly() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'antropic'  " Typo!
    let g:wplus_ai_api_key = 'test-key'

    let l:payload = wplus#ai#_test_build_suggest_payload('def foo():', '')
    call assert_equal('', l:payload, 'Unknown provider should return empty payload and log error')
endfunction

function! Test_ai_get_api_endpoint_without_arguments() abort
    call wplus#ai#setup()
    for l:provider in ['openai', 'claude', 'azure', 'ollama']
        let g:wplus_ai_provider = l:provider
        let g:wplus_ai_azure_resource = 'testres'
        let g:wplus_ai_azure_deployment = 'testdep'
        let g:wplus_ai_azure_api_version = '2023-05-15'

        let l:ep1 = wplus#ai#_test_get_api_endpoint()
        call assert_true(!empty(l:ep1), 'Endpoint without args should not be empty for provider: ' . l:provider)

        let l:ep2 = wplus#ai#_test_get_api_endpoint({'user': 'test'})
        call assert_equal(l:ep1, l:ep2, 'Endpoint with spec should match endpoint without args for provider: ' . l:provider)
    endfor
endfunction

function! Test_ai_commit_diff_max_bytes_default() abort
    call wplus#ai#setup()
    call assert_equal(32768, g:wplus_ai_commit_diff_max_bytes, 'Default commit diff max bytes should be 32768')
endfunction

function! Test_ai_large_payload_stdin_chunked() abort
    if !has('job')
        return
    endif
    call wplus#ai#setup()
    " Keep this below the platform pipe-buffer size. A synchronous Vimscript
    " callback cannot drain stdout while ch_sendraw() is blocked on E631; the
    " production request path also enforces bounded request sizes separately.
    let l:large_payload = repeat('X', 32768)
    let l:received = []
    let l:cmd = has('win32') ? ['more'] : ['cat']
    let l:job = job_start(l:cmd, {
        \ 'in_mode': 'raw',
        \ 'out_mode': 'raw',
        \ 'out_cb': {_ch, msg -> add(l:received, msg)},
        \ })
    if type(l:job) != v:t_job
        return
    endif
    call wplus#ai#_test_write_payload_stdin(l:job, l:large_payload)
    sleep 50m
    let l:total_len = len(join(l:received, ''))
    call assert_equal(32768, l:total_len, 'Bounded payload should be sent without E631 error')
    silent! call job_stop(l:job)
endfunction

function! Test_ai_smart_tab_and_plug_mappings() abort
    call wplus#ai#setup()
    
    " Test smart_tab when no suggestion
    call wplus#ai#dismiss_suggestion()
    call assert_false(wplus#ai#has_suggestion(), 'Should have no suggestion')
    call assert_equal("\<Tab>", wplus#ai#smart_tab(), 'smart_tab should return <Tab> when no suggestion')

    " Test smart_tab when suggestion exists
    enew
    setlocal buftype=nofile bufhidden=wipe noswapfile
    call wplus#ai#_test_set_suggestion('const answer = 42;')
    call assert_true(wplus#ai#has_suggestion(), 'Should have suggestion')
    call assert_match("^\<Cmd>", wplus#ai#smart_tab(), 'smart_tab should accept through a <Cmd> call')
    call wplus#ai#suggest#apply_pending('all')
    call assert_equal('const answer = 42;', getline(1), 'Accepted suggestion should be inserted')
    call assert_false(wplus#ai#has_suggestion(), 'Suggestion should be consumed after accept')
    bwipeout!

    " Test Plug mappings exist in insert mode
    call assert_true(!empty(maparg('<Plug>WaiAcceptSuggest', 'i')), '<Plug>WaiAcceptSuggest should be defined')
    call assert_true(!empty(maparg('<Plug>WaiAcceptWord', 'i')), '<Plug>WaiAcceptWord should be defined')
    call assert_true(!empty(maparg('<Plug>WaiSmartTab', 'i')), '<Plug>WaiSmartTab should be defined')
endfunction

function! Test_ai_suggest_rejects_stale_and_noise_content() abort
    call wplus#ai#setup()
    call assert_equal('', wplus#ai#security#clean_suggest_content('@'), 'A lone @ is not a useful ghost-text suggestion')
    call assert_equal('', wplus#ai#security#clean_suggest_content('  @  '), 'Whitespace around noise must also be rejected')
endfunction

function! Test_ai_clean_commit_message() abort
    call wplus#ai#setup()
    let l:raw_with_think = "<think>\nThinking about changes...\n</think>\nfeat(ai): add smart tab completion\n\n- Support smart tab\n- Fix commit prompt"
    let l:cleaned = wplus#ai#_test_clean_commit(l:raw_with_think)
    call assert_equal("feat(ai): add smart tab completion\n\n- Support smart tab\n- Fix commit prompt", l:cleaned, 'Should strip <think> tags')

    let l:raw_with_markdown = "```gitcommit\nfix(git): improve commit message generation\n\n- Add diff stat\n```"
    let l:cleaned2 = wplus#ai#_test_clean_commit(l:raw_with_markdown)
    call assert_equal("fix(git): improve commit message generation\n\n- Add diff stat", l:cleaned2, 'Should strip markdown fences')
endfunction

function! Test_ai_commit_prompt_structure() abort
    call wplus#ai#setup()
    let l:stat = " src/main.rs | 10 +++++-----\n 1 file changed, 5 insertions(+), 5 deletions(-)"
    let l:diff = "diff --git a/src/main.rs b/src/main.rs\n--- a/src/main.rs\n+++ b/src/main.rs\n@@ -1,3 +1,3 @@"
    let l:prompt = wplus#ai#_test_build_commit_prompt(l:stat, l:diff)
    
    call assert_true(l:prompt =~# 'Conventional Commits', 'Prompt should guide Conventional Commits')
    call assert_true(l:prompt =~# 'concise', 'Commit prompt should request a concise message')
    call assert_true(l:prompt =~# 'single-line', 'Commit prompt should prefer a single-line summary')
    call assert_false(l:prompt =~# 'structured and detailed', 'Commit prompt should not request detailed messages')
    call assert_false(l:prompt =~# 'all significant modified modules/files', 'Commit prompt should not enumerate every changed file')
    call assert_true(l:prompt =~# 'src/main\.rs', 'Prompt should include diff stat')
    call assert_true(l:prompt =~# 'diff --git', 'Prompt should include diff content')
endfunction

function! Test_ai_commit_prompt_adapts_to_change_scale() abort
    call wplus#ai#setup()
    " Small change: keep concise single-line guidance.
    let l:small_stat = " src/main.rs | 10 +++++-----\n 1 file changed, 5 insertions(+), 5 deletions(-)"
    let l:small_diff = "diff --git a/src/main.rs b/src/main.rs\n--- a/src/main.rs\n+++ b/src/main.rs\n@@ -1,3 +1,3 @@"
    let l:small_prompt = wplus#ai#_test_build_commit_prompt(l:small_stat, l:small_diff)
    call assert_true(l:small_prompt =~# 'single-line', 'Small changes should prefer a single-line summary')

    " Large change: request a detailed body that covers the full scope.
    let l:large_stat = " src/a.rs | 100 +++++++++++\n src/b.rs | 200 +++++++++++\n src/c.rs | 300 +++++++++++\n src/d.rs | 400 +++++++++++\n src/e.rs | 500 +++++++++++\n 5 files changed, 1500 insertions(+), 0 deletions(-)"
    let l:large_diff = "diff --git a/src/a.rs b/src/a.rs\n--- a/src/a.rs\n+++ b/src/a.rs\n@@ -1,3 +1,3 @@"
    let l:large_prompt = wplus#ai#_test_build_commit_prompt(l:large_stat, l:large_diff)
    call assert_true(l:large_prompt =~# 'extensive', 'Large changes should request a detailed body')
    call assert_true(l:large_prompt =~# 'bullets', 'Large changes should request bullet points')
    call assert_true(l:large_prompt =~# 'full scope', 'Large changes should cover the full scope')
endfunction

function! Test_ai_commit_diff_truncates_at_file_boundary() abort
    call wplus#ai#setup()
    let l:diff = "diff --git a/a.rs b/a.rs\n--- a/a.rs\n+++ b/a.rs\n@@ -1,3 +1,3 @@\n+line1\n"
        \ . "diff --git a/b.rs b/b.rs\n--- a/b.rs\n+++ b/b.rs\n@@ -1,3 +1,3 @@\n+line2\n"
        \ . "diff --git a/c.rs b/c.rs\n--- a/c.rs\n+++ b/c.rs\n@@ -1,3 +1,3 @@\n+line3\n"
    " Limit that lands inside the second file: must keep only the first file.
    let l:cut = wplus#ai#_test_truncate_diff(l:diff, 80)
    call assert_true(l:cut =~# 'diff --git a/a\.rs', 'Truncated diff should keep the first file')
    call assert_false(l:cut =~# 'diff --git a/b\.rs', 'Truncated diff must not cut mid-file into the second file')
endfunction

function! Test_ai_accept_word_facade_resolves() abort
    call wplus#ai#setup()
    " Both word-wise facade helpers must resolve to real functions without E117
    let l:word = wplus#ai#accept_word_suggestion()
    call assert_equal('', l:word, 'accept_word_suggestion should return empty string when no suggestion')
    call wplus#ai#accept_suggestion_insert_word()
endfunction

function! s:capture_prompt(prompt, ...) abort
    let s:test_last_prompt = a:prompt
endfunction

function! Test_ai_ex_range_consistency() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_api_key = 'test-key'
    let g:wplus_ai_model = 'test-model'

    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, ['line 1', 'line 2', 'line 3', 'line 4', 'line 5'])

    " Set stale visual marks pointing to lines 4-5
    call setpos("'<", [bufnr('%'), 4, 1, 0])
    call setpos("'>", [bufnr('%'), 5, 1, 0])

    let s:test_last_prompt = ''
    call wplus#ai#_test_set_send_interceptor(function('s:capture_prompt'))

    " Execute WaiComment on 2,3
    2,3WaiComment
    call assert_match('line 2\nline 3', s:test_last_prompt, 'WaiComment must use the Ex command range, not visual marks')
    call assert_notmatch('line 4', s:test_last_prompt, 'WaiComment must not include stale visual marks')

    " Execute WaiReview on single line 2
    2WaiReview
    call assert_match('line 2', s:test_last_prompt, 'WaiReview on line 2 must review line 2')
    call assert_notmatch('line 1', s:test_last_prompt, 'WaiReview on line 2 must not fall back to entire buffer')

    call wplus#ai#_test_clear_send_interceptor()
    bwipeout!
endfunction

function! Test_ai_is_sensitive_file() abort
    call wplus#ai#setup()
    call assert_true(wplus#ai#security#is_sensitive_file('.env'), '.env must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('.env.prod'), '.env.* must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('server.key'), '*.key must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('cert.pem'), '*.pem must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('id_rsa.key'), 'key file must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('path/to/.env.local'), 'relative path to sensitive file must be detected')
    call assert_false(wplus#ai#security#is_sensitive_file('main.rs'), 'normal source files must not be blocked')
    call assert_false(wplus#ai#security#is_sensitive_file('config.go'), 'config.go must not be blocked')
    call assert_false(wplus#ai#security#is_sensitive_file('tokenizer.py'),
        \ 'Source files with token in the name must not be blocked by substring patterns')
    call assert_false(wplus#ai#security#is_sensitive_file('secrets.py'),
        \ 'Source files with secret in the name must not be blocked by substring patterns')
    call assert_false(wplus#ai#security#is_sensitive_file('credentials.py'),
        \ 'Source files with credential in the name must not be blocked by substring patterns')
    call assert_true(wplus#ai#security#is_sensitive_file('id_rsa'),
        \ 'Built-in private key names must still be blocked')
endfunction

function! Test_ai_commit_blocks_staged_sensitive_file() abort
    call wplus#ai#setup()
    let s:test_last_prompt = ''
    call wplus#ai#_test_set_send_interceptor(function('s:capture_prompt'))

    " Paths with spaces or separators must be checked as file paths, not parsed
    " from the human-readable `git diff --stat` layout.
    let l:paths = ['src/main.rs', 'config with | delimiter/.env']
    call wplus#ai#_test_on_commit_paths_done('/dummy', l:paths)
    call assert_equal('', s:test_last_prompt, 'AI request must be blocked when staged changes contain sensitive files')

    call wplus#ai#_test_clear_send_interceptor()
endfunction

function! Test_openai_reasoning_effort_payload() abort
    let l:saved_provider = g:wplus_ai_provider
    let l:saved_model = g:wplus_ai_model
    try
        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_model = 'Qwen3.8-Flash-Next'
        unlet! g:wplus_ai_openai_reasoning_effort g:wplus_ai_suggest_reasoning_effort

        let l:suggest_default = json_decode(wplus#ai#provider#build_suggest_payload('return ', ''))
        call assert_false(has_key(l:suggest_default, 'reasoning_effort'),
            \ 'reasoning_effort must be omitted when unset')

        let g:wplus_ai_openai_reasoning_effort = 'low'
        let l:cmd_low = json_decode(wplus#ai#provider#build_request_payload('usr'))
        let l:suggest_low = json_decode(wplus#ai#provider#build_suggest_payload('return ', ''))
        call assert_equal('low', get(l:cmd_low, 'reasoning_effort', ''))
        call assert_equal('low', get(l:suggest_low, 'reasoning_effort', ''))

        let g:wplus_ai_suggest_reasoning_effort = 'none'
        let l:cmd_still_low = json_decode(wplus#ai#provider#build_request_payload('usr'))
        let l:suggest_none = json_decode(wplus#ai#provider#build_suggest_payload('return ', ''))
        call assert_equal('low', get(l:cmd_still_low, 'reasoning_effort', ''))
        call assert_equal('none', get(l:suggest_none, 'reasoning_effort', ''))
    finally
        unlet! g:wplus_ai_openai_reasoning_effort g:wplus_ai_suggest_reasoning_effort
        let g:wplus_ai_provider = l:saved_provider
        let g:wplus_ai_model = l:saved_model
    endtry
endfunction

function! Test_ai_security_blocks_quoted_json_literals_and_symlinks() abort
    call wplus#ai#setup()
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0

    " Quoted JSON/YAML/TOML keys and quoted secrets with dots/underscores/brackets
    call assert_true(wplus#ai#_test_is_sensitive('{"api_key": "abcdefghijklmnop"}'),
        \ 'JSON quoted api_key assignment must be blocked')
    call assert_true(wplus#ai#_test_is_sensitive("'password': 'MySecret[2026]!'"),
        \ 'Single-quoted key and bracketed password literal must be blocked')
    let l:jwt_like = 'eyJ' . repeat('a', 12) . '.' . repeat('b', 12) . '.' . repeat('c', 12)
    call assert_true(wplus#ai#_test_is_sensitive('access_token = "' . l:jwt_like . '"'),
        \ 'Quoted JWT-shaped literal with dots must not be mistaken for member access')
    call assert_true(wplus#ai#_test_is_sensitive('secret_key = "sk_live_' . repeat('x', 16) . '"'),
        \ 'Quoted snake_case-shaped secret literal must be blocked')

    " Truncated private key (missing END line) and PGP private key
    call assert_true(wplus#ai#_test_is_sensitive("-----BEGIN RSA PRIVATE KEY-----\nMIIEowIBAAKCAQEA"),
        \ 'Truncated private key header without END footer must still be blocked')
    call assert_true(wplus#ai#_test_is_sensitive("-----BEGIN PGP PRIVATE KEY BLOCK-----\nVersion: GnuPG"),
        \ 'PGP private key header must be blocked')

    " Standalone token without assignment keyword
    call assert_true(wplus#ai#_test_is_sensitive('export const t = "ghp_' . repeat('a', 24) . '"'),
        \ 'Standalone GitHub token must be blocked even without api_key keyword')

    " Case-insensitive sensitive filenames and symlink resolution
    call assert_true(wplus#ai#security#is_sensitive_file('.ENV.LOCAL'),
        \ 'Uppercase .ENV.LOCAL must be detected as sensitive')
    if has('unix')
        let l:dir = tempname()
        call mkdir(l:dir, 'p')
        let l:target = l:dir . '/.env'
        let l:link = l:dir . '/notes.txt'
        call writefile(['OK=1'], l:target)
        call system('ln -s ' . shellescape(l:target) . ' ' . shellescape(l:link))
        try
            call assert_true(wplus#ai#security#is_sensitive_file(l:link),
                \ 'Symlink pointing to .env must be blocked')
        finally
            call delete(l:dir, 'rf')
        endtry
    endif
endfunction

function! Test_ai_provider_handles_non_dict_json_and_commit_escapes() abort
    call wplus#ai#setup()
    let l:saved_provider = g:wplus_ai_provider
    let l:saved_prompt = get(g:, 'wplus_ai_commit_prompt', '')
    try
        for l:prov in ['openai', 'claude', 'azure', 'ollama', 'gemini']
            let g:wplus_ai_provider = l:prov
            call assert_equal('', wplus#ai#provider#extract_content(v:null),
                \ l:prov . ' extract_content must handle v:null safely')
            call assert_equal('', wplus#ai#provider#extract_content([]),
                \ l:prov . ' extract_content must handle list JSON safely')
            call assert_equal('', wplus#ai#provider#extract_error(v:null),
                \ l:prov . ' extract_error must handle v:null safely')
        endfor

        let g:wplus_ai_commit_prompt = "Stat:\n{stat}\nDiff:\n{diff}"
        let l:diff = '+printf("hello\n"); // \0 \1 &'
        let l:built = wplus#ai#provider#build_commit_prompt('1 file', l:diff)
        call assert_true(stridx(l:built, l:diff) >= 0,
            \ 'Custom commit prompt must preserve backslashes and backreferences verbatim')
    finally
        let g:wplus_ai_provider = l:saved_provider
        let g:wplus_ai_commit_prompt = l:saved_prompt
    endtry
endfunction


function! Test_ai_curl_config_has_private_permissions() abort
    if !has('unix') | return | endif
    let l:file = wplus#ai#http#write_curl_config(['Content-Type: application/json'])
    try
        call assert_false(empty(l:file), 'permission setup should allow the request')
        if !empty(l:file)
            call assert_equal('rw-------', getfperm(l:file))
            call assert_equal(['header = "Content-Type: application/json"'], readfile(l:file))
        endif
    finally
        call wplus#ai#http#cleanup_curl_config(l:file)
    endtry
endfunction

function! Test_ai_hover_guard_allows_source_files_but_blocks_secrets() abort
    call wplus#ai#setup()
    let l:saved_name = bufname('%')
    let l:saved_patterns = copy(g:wplus_ai_sensitive_files)
    let l:saved_block = get(g:, 'wplus_ai_block_sensitive_context', 1)
    let l:saved_allow = get(g:, 'wplus_ai_allow_sensitive_context', 0)
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0
    try
        execute 'file ' . fnameescape(tempname() . '/tokenizer.py')
        call assert_false(wplus#ai#security#reject_sensitive('["Read the file."]', 'hover'),
            \ 'Hover translation must not be blocked by a source file name')
        call assert_false(wplus#ai#security#reject_sensitive('["Read the file."]'),
            \ 'Default AI requests must not be blocked by a source file name')
        call assert_true(wplus#ai#security#reject_sensitive('["api_key = ''abcdefghijklmnop''"]', 'hover'),
            \ 'Credential-like hover prose must stay blocked')
        execute 'file ' . fnameescape(tempname() . '/.env')
        call assert_true(wplus#ai#security#reject_sensitive('["Read the file."]', 'hover'),
            \ 'Secret file names must still block hover translation')
        call assert_true(wplus#ai#security#reject_sensitive('["Read the file."]'),
            \ 'Default requests keep the broader file path guard')
        call add(g:wplus_ai_sensitive_files, '*.sql')
        execute 'file ' . fnameescape(tempname() . '/schema.sql')
        call assert_true(wplus#ai#security#reject_sensitive('["Read the file."]', 'hover'),
            \ 'User extension patterns must still block hover translation')
    finally
        let g:wplus_ai_sensitive_files = l:saved_patterns
        let g:wplus_ai_block_sensitive_context = l:saved_block
        let g:wplus_ai_allow_sensitive_context = l:saved_allow
        if empty(l:saved_name)
            0file
        else
            execute 'file ' . fnameescape(l:saved_name)
        endif
    endtry
endfunction

function! Test_ai_hover_payload_disables_reasoning_by_default() abort
    let l:saved = [g:wplus_ai_provider, g:wplus_ai_model]
    try
        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_model = 'Qwen3.8-Flash-Next'
        unlet! g:wplus_ai_openai_reasoning_effort g:wplus_ai_suggest_reasoning_effort g:wplus_ai_hover_reasoning_effort
        call wplus#ai#provider#_test_clear_reasoning_effort_state()

        let l:hover = json_decode(wplus#ai#provider#build_request_payload('usr', 0, 0.0, 'hover'))
        call assert_equal('none', get(l:hover, 'reasoning_effort', ''),
            \ 'Hover translation must not spend the token budget on reasoning')
        let l:command = json_decode(wplus#ai#provider#build_request_payload('usr'))
        call assert_false(has_key(l:command, 'reasoning_effort'),
            \ 'Command requests keep the previous default')
        let l:suggest = json_decode(wplus#ai#provider#build_suggest_payload('return ', ''))
        call assert_false(has_key(l:suggest, 'reasoning_effort'),
            \ 'Suggest requests keep the previous default')

        let g:wplus_ai_hover_reasoning_effort = 'low'
        let l:hover_low = json_decode(wplus#ai#provider#build_request_payload('usr', 0, 0.0, 'hover'))
        call assert_equal('low', get(l:hover_low, 'reasoning_effort', ''))

        call wplus#ai#provider#mark_reasoning_effort_rejected('low')
        let l:hover_after = json_decode(wplus#ai#provider#build_request_payload('usr', 0, 0.0, 'hover'))
        call assert_false(has_key(l:hover_after, 'reasoning_effort'),
            \ 'A rejected effort value must not be sent again')
    finally
        call wplus#ai#provider#_test_clear_reasoning_effort_state()
        unlet! g:wplus_ai_openai_reasoning_effort g:wplus_ai_suggest_reasoning_effort g:wplus_ai_hover_reasoning_effort
        let [g:wplus_ai_provider, g:wplus_ai_model] = l:saved
    endtry
endfunction

function! Test_ai_hover_retry_strips_rejected_reasoning_effort() abort
    let l:saved = [g:wplus_ai_provider, g:wplus_ai_model]
    try
        let g:wplus_ai_provider = 'openai'
        let g:wplus_ai_model = 'gpt-4o-mini'
        unlet! g:wplus_ai_hover_reasoning_effort g:wplus_ai_openai_reasoning_effort
        call wplus#ai#provider#_test_clear_reasoning_effort_state()

        let l:payload = wplus#ai#provider#build_request_payload('usr', 0, 0.0, 'hover')
        call assert_equal('none', wplus#ai#provider#payload_reasoning_effort(l:payload))
        call assert_true(wplus#ai#provider#is_reasoning_effort_error(
            \ {'error': {'message': 'Unsupported parameter: reasoning_effort'}}),
            \ 'Reasoning effort rejections must be detected')
        call assert_false(wplus#ai#provider#is_reasoning_effort_error(
            \ {'error': {'message': 'rate limit exceeded'}}))
        let l:stripped = wplus#ai#provider#strip_reasoning_effort(l:payload)
        call assert_equal('', wplus#ai#provider#payload_reasoning_effort(l:stripped))
        call assert_equal('gpt-4o-mini', get(json_decode(l:stripped), 'model', ''))

        call wplus#ai#provider#mark_reasoning_effort_rejected('none')
        let l:retry = json_decode(wplus#ai#provider#build_request_payload('usr', 0, 0.0, 'hover'))
        call assert_false(has_key(l:retry, 'reasoning_effort'),
            \ 'The rejected default must not be sent again in this session')
    finally
        call wplus#ai#provider#_test_clear_reasoning_effort_state()
        unlet! g:wplus_ai_hover_reasoning_effort g:wplus_ai_openai_reasoning_effort
        let [g:wplus_ai_provider, g:wplus_ai_model] = l:saved
    endtry
endfunction

function! Test_ai_extract_content_handles_text_parts_and_reports_truncation() abort
    let l:saved = g:wplus_ai_provider
    try
        let g:wplus_ai_provider = 'openai'
        let l:parts = {'choices': [{'finish_reason': 'stop', 'message': {'content': [
            \ {'type': 'text', 'text': '안녕'}, {'type': 'text', 'text': '하세요'}]}}]}
        call assert_equal('안녕하세요', wplus#ai#provider#extract_content(l:parts),
            \ 'OpenAI-compatible content parts must be joined')

        let l:truncated = {'choices': [{'finish_reason': 'length', 'message': {'content': v:null}}],
            \ 'usage': {'completion_tokens_details': {'reasoning_tokens': 2048}}}
        call assert_equal('', wplus#ai#provider#extract_content(l:truncated))
        let l:reason = wplus#ai#provider#empty_content_reason(l:truncated)
        call assert_match('finish_reason=length', l:reason)
        call assert_match('reasoning_tokens=2048', l:reason)
    finally
        let g:wplus_ai_provider = l:saved
    endtry
endfunction
