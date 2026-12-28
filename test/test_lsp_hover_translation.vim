" Hover translation tests use the existing AI send interceptor without HTTP.

let s:requests = []

function! s:capture(prompt, OnContent, ...) abort
    let l:payload = json_decode(split(a:prompt, "\n", 1)[-1])
    call add(s:requests, {'payload': l:payload, 'reply': a:OnContent})
    return ''
endfunction

function! s:setup() abort
    let s:requests = []
    let l:config = [get(g:, 'wplus_lsp_hover_translate', 0), g:wplus_ai_enabled, g:wplus_ai_provider, g:wplus_ai_model]
    let g:wplus_lsp_hover_translate = 1
    let g:wplus_ai_enabled = 1
    let g:wplus_ai_provider = 'ollama'
    let g:wplus_ai_model = 'test-model'
    call wplus#ai#_test_set_send_interceptor(function('s:capture'))
    enew!
    call setline(1, 'first second')
    return l:config
endfunction

function! s:cleanup(config) abort
    call wplus#lsp#close_hover()
    call wplus#ai#_test_clear_send_interceptor()
    let [g:wplus_lsp_hover_translate, g:wplus_ai_enabled, g:wplus_ai_provider, g:wplus_ai_model] = a:config
    bwipeout!
endfunction

function! s:show(contents, ...) abort
    call call('wplus#lsp#_test_show_hover', [{'contents': a:contents}, 0] + a:000)
endfunction

function! s:lines() abort
    return getbufline(winbufnr(wplus#lsp#_test_hover_winid()), 1, '$')
endfunction

function! Test_lsp_hover_translates_only_markdown_prose() abort
    let l:config = s:setup()
    try
        let b:wplus_lsp_diags = {1: [{'sev': 1, 'msg': 'Keep diagnostic'}]}
        let l:original = ['````python', 'def read(path):', '```', '````', '', 'Read the file.', 'Uses ``path`name`` by default.', '    example_call()']
        call s:show({'kind': 'markdown', 'value': join(l:original, "\n")})
        call assert_equal(l:original, s:lines()[2:])
        call assert_equal(['Read the file.', 'Uses', 'by default.'], get(get(s:requests, 0, {}), 'payload', []))
        if !empty(s:requests)
            call wplus#lsp#hover()
            call call(s:requests[0].reply, [json_encode(['파일을 읽습니다.', '사용 대상', '기본값입니다.'])])
            call assert_equal(['[Error] Keep diagnostic'], s:lines()[:0])
            let l:original[5:6] = ['파일을 읽습니다.', '사용 대상 ``path`name`` 기본값입니다.']
            call assert_equal(l:original, s:lines()[2:])
        endif
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_preserves_ambiguous_and_disabled_content() abort
    let l:config = s:setup()
    try
        let l:text = "def read(path):\nRead the file."
        call s:show({'kind': 'plaintext', 'value': l:text})
        call assert_equal(split(l:text, "\n"), s:lines())
        call s:show(l:text)
        call s:show({'kind': 'markdown', 'value': "Read the file.\n~~~python\ndef read(path):"})
        call s:show({'kind': 'markdown', 'value': "```python\nread()\n```\nUses `across\nMiddle of code.\nlines` safely."})
        call assert_equal([], s:requests)
        let g:wplus_lsp_hover_translate = 0
        call s:show([{'language': 'python', 'value': 'def read(path):'}, 'Read the file.'])
        call assert_equal(['def read(path):', 'Read the file.'], s:lines())
        let g:wplus_lsp_hover_translate = 1
        let g:wplus_ai_enabled = 0
        call s:show([{'language': 'python', 'value': 'def read(path):'}, 'Read the file.'])
        call assert_equal([], s:requests)
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_translates_fenced_legacy_markdown() abort
    let l:config = s:setup()
    try
        let l:original = ['~~~~python', 'read()', '~~~', 'Hidden code text.', '~~~~', '', 'Read the file.']
        call s:show(join(l:original, "\n"))
        call assert_equal(['Read the file.'], get(get(s:requests, 0, {}), 'payload', []))
        if !empty(s:requests)
            call call(s:requests[0].reply, ['["파일을 읽습니다."]'])
            let l:original[-1] = '파일을 읽습니다.'
            call assert_equal(l:original, s:lines())
        endif
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_translates_documentation_without_code() abort
    let l:config = s:setup()
    try
        let l:cases = [
            \ ['vscode-html-language-server', {'kind': 'markdown', 'value': "The input element represents a typed data field.\n\n![Baseline icon](data:image/svg+xml;base64,abc) Browser support\n\n[MDN Reference](https://example.test/input)"},
            \  ['The input element represents a typed data field.'], ['입력란입니다.'],
            \  ['입력란입니다.', '', '![Baseline icon](data:image/svg+xml;base64,abc) Browser support', '', '[MDN Reference](https://example.test/input)']],
            \ ['vscode-css-language-server', {'kind': 'markdown', 'value': "Sets the color of an element\\.\n\nSyntax: &lt;color&gt;"},
            \  ['Sets the color of an element'], ['요소의 색을 지정합니다'], ['요소의 색을 지정합니다\.', '', 'Syntax: &lt;color&gt;']],
            \ ['vscode-json-language-server', ['Return the configured value\.'],
            \  ['Return the configured value'], ['설정값을 반환합니다'], ['설정값을 반환합니다\.']],
            \ ['yaml-language-server', {'kind': 'markdown', 'value': "Choose the `safe` value.\n\n- Keep defaults."},
            \  ['Choose the', 'value.', 'Keep defaults.'], ['선택할 값은', '입니다.', '기본값을 유지합니다.'],
            \  ['선택할 값은 `safe` 입니다.', '', '- 기본값을 유지합니다.']],
            \ ['marksman', {'kind': 'markdown', 'value': "# Config\n\nReturn the configured value.\n\n- Keep defaults."},
            \  ['Config', 'Return the configured value.', 'Keep defaults.'], ['설정', '설정값을 반환합니다.', '기본값을 유지합니다.'],
            \  ['# 설정', '', '설정값을 반환합니다.', '', '- 기본값을 유지합니다.']],
            \ ]
        for [l:server, l:contents, l:payload, l:reply, l:lines] in l:cases
            let s:requests = []
            call s:show(l:contents, l:server)
            call assert_equal([l:payload], map(copy(s:requests), 'v:val.payload'), l:server)
            if !empty(s:requests)
                call call(s:requests[0].reply, [json_encode(l:reply)])
                call assert_equal(l:lines, s:lines(), l:server)
            endif
        endfor
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_translates_link_and_list_prose() abort
    let l:config = s:setup()
    try
        let l:original = ['```go', 'func ReadConfig() int', '```', '',
            \ 'See [fmt.Println](https://example.test/Println) for details.',
            \ '- Keep the input unchanged.', '2. Uses `CONFIG_PATH` by default.',
            \ '    example_call()', '| Name | Meaning |', '> Leave this block quote.', '-     indented shell command',
            \ '[Broken link](https://example.test', '[reference]: https://example.test']
        call s:show({'kind': 'markdown', 'value': join(l:original, "\n")})
        call assert_equal([['See', 'for details.', 'Keep the input unchanged.', 'Uses', 'by default.']],
            \ map(copy(s:requests), 'v:val.payload'))
        if !empty(s:requests)
            call call(s:requests[0].reply, [json_encode(['참고', '자세한 설명', '입력을 유지합니다.',
                \ '사용 대상', '기본값입니다.'])])
            let l:original[4:6] = ['참고 [fmt.Println](https://example.test/Println) 자세한 설명',
                \ '- 입력을 유지합니다.', '2. 사용 대상 `CONFIG_PATH` 기본값입니다.']
            call assert_equal(l:original, s:lines())
        endif
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_preserves_unverified_documentation() abort
    let l:config = s:setup()
    try
        call s:show({'kind': 'markdown', 'value': 'Read the configured value.'}, 'custom-server')
        call s:show({'kind': 'plaintext', 'value': "read_config settings.conf\nRead the configured value."}, 'yaml-language-server')
        call s:show(['read_config settings.conf'], 'custom-server')
        call s:show({'kind': 'markdown', 'value': "Read the configured value.\n\n- ```sh\nread_config settings.conf"}, 'marksman')
        call s:show({'kind': 'markdown', 'value': "Read the configured value.\n[Broken link and `code\nUnclosed inline code."}, 'marksman')
        call s:show({'kind': 'markdown', 'value': "Read the configured value.\napi_key='dummy-hover-credential'"}, 'yaml-language-server')
        call assert_equal([], s:requests)
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_translates_bash_symbol_comments() abort
    let l:config = s:setup()
    try
        let &l:filetype = 'sh'
        let l:original = ['Function: **read_config** - *defined on line 4*', '', '```txt',
            \ '!/bin/bash', 'Read the configuration file.', 'Uses `CONFIG_PATH` by default.',
            \ '~~~sh', 'read_config settings.conf', '~~~', '```']
        call s:show({'kind': 'markdown', 'value': join(l:original, "\n")})
        call assert_equal(l:original, s:lines())
        call assert_equal([['Read the configuration file.', 'Uses', 'by default.']],
            \ map(copy(s:requests), 'v:val.payload'))
        if !empty(s:requests)
            call call(s:requests[-1].reply, [json_encode(['설정 파일을 읽습니다.', '사용 값은', '기본값입니다.'])])
            let l:original[4:5] = ['설정 파일을 읽습니다.', '사용 값은 `CONFIG_PATH` 기본값입니다.']
            call assert_equal(l:original, s:lines())
        endif

        let &l:filetype = 'bash'
        call s:show({'kind': 'markdown', 'value': "Variable: **CONFIG_PATH** - *defined on line 8*\n\n```txt\nPath to the configuration file.\n```"})
        call assert_equal(['Path to the configuration file.'], get(get(s:requests, 1, {}), 'payload', []))
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_preserves_unknown_and_sensitive_bash_content() abort
    let l:config = s:setup()
    try
        let &l:filetype = 'sh'
        let l:header = 'Function: **read_config** - *defined in lib/config.sh*'
        call s:show({'kind': 'markdown', 'value': l:header})
        call s:show({'kind': 'markdown', 'value': l:header . "\n\n```txt\nRead the configuration file."})
        call s:show({'kind': 'markdown', 'value': l:header . "\n\n```txt\nRead the configuration file.\napi_key='dummy-hover-credential'\n```"})
        call s:show({'kind': 'markdown', 'value': "```txt\nRead the configuration file.\n```"})
        call s:show({'kind': 'markdown', 'value': "``` man\necho: echo [-neE] [arg ...]\n    Write arguments to the standard output.\n```"})
        call assert_equal([], s:requests)
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_translates_bash_help_prose() abort
    let l:config = s:setup()
    try
        let &l:filetype = 'sh'
        let l:original = ['``` man',
            \ 'if: if COMMANDS; then COMMANDS; [ elif COMMANDS; then COMMANDS; ]... [ else COMMANDS; ] fi',
            \ '    Execute commands based on conditional.', '',
            \ "    The `if COMMANDS' list is executed.  If its exit status is zero, then the",
            \ "    `then COMMANDS' list is executed.  Otherwise, each `elif COMMANDS' list is",
            \ '    executed in turn, and if its exit status is zero, the corresponding', '',
            \ '    Exit Status:', '    Returns the status of the last command executed.', '```']
        call s:show({'kind': 'markdown', 'value': join(l:original, "\n")}, 'bash-language-server')
        call assert_equal(l:original, s:lines())
        call assert_equal([['Execute commands based on conditional.', 'The',
            \ 'list is executed.  If its exit status is zero, then the',
            \ 'list is executed.  Otherwise, each', 'list is',
            \ 'executed in turn, and if its exit status is zero, the corresponding',
            \ 'Returns the status of the last command executed.']], map(copy(s:requests), 'v:val.payload'))
        if !empty(s:requests)
            call call(s:requests[0].reply, [json_encode(['조건에 따라 명령을 실행합니다.', '다음',
                \ '목록을 실행합니다.', '목록을 실행합니다. 그 외에는', '목록을', '차례로 실행합니다.',
                \ '마지막으로 실행한 명령의 종료 상태를 반환합니다.'])])
            let l:original[2] = '    조건에 따라 명령을 실행합니다.'
            let l:original[4:6] = ["    다음 `if COMMANDS' 목록을 실행합니다.",
                \ "    `then COMMANDS' 목록을 실행합니다. 그 외에는 `elif COMMANDS' 목록을", '    차례로 실행합니다.']
            let l:original[9] = '    마지막으로 실행한 명령의 종료 상태를 반환합니다.'
            call assert_equal(l:original, s:lines())
        endif
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_preserves_bash_help_examples_and_man_pages() abort
    let l:config = s:setup()
    try
        let &l:filetype = 'sh'
        let l:help = ['``` man', 'echo: echo [-neE] [arg ...]', '    Write arguments to the standard output.',
            \ '', '    Options:', '      -n  do not append a newline',
            \ '    Examples:', '    echo hello', '', '    Exit Status:', '    Returns success.', '```']
        call s:show({'kind': 'markdown', 'value': join(l:help, "\n")}, 'bash-language-server')
        call assert_equal([['Write arguments to the standard output.', 'Returns success.']], map(copy(s:requests), 'v:val.payload'))
        if !empty(s:requests)
            call call(s:requests[0].reply, [json_encode(['인자를 출력합니다.', '성공을 반환합니다.'])])
            let l:help[2] = '    인자를 출력합니다.'
            let l:help[10] = '    성공을 반환합니다.'
            call assert_equal(l:help, s:lines())
        endif
        let s:requests = []
        let l:man = "``` man\nNAME\n       ls - list directory contents\n\nSYNOPSIS\n       ls [OPTION]... [FILE]...\n```"
        call s:show({'kind': 'markdown', 'value': l:man}, 'bash-language-server')
        call assert_equal(split(l:man, "\n"), s:lines())
        call assert_equal([], s:requests)
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_ignores_invalid_and_stale_translation() abort
    let l:config = s:setup()
    try
        let l:first = [{'language': 'python', 'value': 'first()'}, 'First description.']
        let l:second = [{'language': 'python', 'value': 'second()'}, 'Second description.']
        call s:show(l:first)
        call s:show(l:second)
        call assert_equal(2, len(s:requests))
        if len(s:requests) == 2
            call call(s:requests[0].reply, ['["오래된 설명"]'])
            call call(s:requests[1].reply, ['["여분", "설명"]'])
            call assert_equal(['second()', 'Second description.'], s:lines())
            call s:show(l:second)
            call cursor(1, 7)
            call call(s:requests[-1].reply, ['["이전 위치의 설명"]'])
            call assert_equal(['second()', 'Second description.'], s:lines())
            call wplus#lsp#close_hover()
            call call(s:requests[-1].reply, ['["닫힌 팝업의 설명"]'])
            call assert_equal(-1, wplus#lsp#_test_hover_winid())
        endif
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_blocks_sensitive_files_and_content() abort
    let l:config = s:setup()
    try
        call s:show([{'language': 'python', 'value': "api_key = 'dummy-hover-credential'"}, 'Read the file.'])
        execute 'file ' . fnameescape(tempname() . '/.env')
        call s:show([{'language': 'python', 'value': 'read()'}, 'Read the file.'])
        call assert_equal([], s:requests)
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! s:with_file(name) abort
    execute 'file ' . fnameescape(tempname() . '/' . a:name)
endfunction

function! Test_lsp_hover_translates_source_files_with_secret_like_names() abort
    let l:config = s:setup()
    try
        for l:name in ['tokenizer.py', 'secrets.py', 'credentials.py', 'secret_store.py']
            call s:with_file(l:name)
            let s:requests = []
            call s:show({'kind': 'markdown', 'value': "```python\ndef read(path):\n```\nRead the file."})
            call assert_equal(1, len(s:requests), l:name . ' must still request a translation')
        endfor
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_blocks_secret_file_names() abort
    let l:config = s:setup()
    try
        for l:name in ['.env', '.env.local', 'server.pem', 'id_rsa']
            call s:with_file(l:name)
            let s:requests = []
            call s:show({'kind': 'markdown', 'value': "```python\ndef read(path):\n```\nRead the file."})
            call assert_equal([], s:requests, l:name . ' must not be sent to the AI provider')
        endfor
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_blocks_credential_like_prose_in_source_files() abort
    let l:config = s:setup()
    try
        call s:with_file('tokenizer.py')
        let s:requests = []
        call s:show({'kind': 'markdown', 'value': "```python\ndef read(path):\n```\napi_key = 'abcdefghijklmnop'"})
        call assert_equal([], s:requests, 'Credential-like hover prose must stay blocked')
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_logs_skip_reason_when_logging_enabled() abort
    let l:config = s:setup()
    let l:saved = [get(g:, 'wplus_lsp_log_enabled', 0), get(g:, 'wplus_lsp_debug', 0), get(g:, 'wplus_log_file', ''), getcwd()]
    let l:dir = tempname()
    try
        let l:work = l:dir . '/work'
        call mkdir(l:work, 'p')
        execute 'cd ' . fnameescape(l:work)
        let g:wplus_lsp_log_enabled = 1
        let g:wplus_lsp_debug = 0
        let g:wplus_log_file = l:dir . '/wplus.log'
        call s:with_file('tokenizer.py')
        let s:requests = []
        call s:show({'kind': 'markdown', 'value': 'Read the file.'})
        call assert_false(filereadable(l:work . '/lsp.log'), 'lsp log must not be written into cwd')
        let l:log = filereadable(g:wplus_log_file) ? join(readfile(g:wplus_log_file), "\n") : ''
        call assert_match('HOVER_SKIP', l:log)
        call assert_match('no prose span', l:log)
    finally
        execute 'cd ' . fnameescape(l:saved[3])
        let g:wplus_lsp_log_enabled = l:saved[0]
        let g:wplus_lsp_debug = l:saved[1]
        if empty(l:saved[2])
            silent! unlet g:wplus_log_file
        else
            let g:wplus_log_file = l:saved[2]
        endif
        call delete(l:dir, 'rf')
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_applies_fenced_json_translation() abort
    let l:config = s:setup()
    try
        let l:hover = {'kind': 'markdown', 'value': "```python\ndef read(path):\n```\nRead the file."}
        call s:show(l:hover)
        if !empty(s:requests)
            call call(s:requests[0].reply, ["```json\n[\"파일을 읽습니다.\"]\n```"])
            call assert_equal('파일을 읽습니다.', s:lines()[-1], 'Fenced JSON must still apply')
        endif
        let s:requests = []
        call s:show(l:hover)
        if !empty(s:requests)
            call call(s:requests[0].reply, ["Here is the result:\n[\"파일을 읽습니다.\"]"])
            call assert_equal('파일을 읽습니다.', s:lines()[-1], 'Leading prose must not discard the array')
        endif
    finally
        call s:cleanup(l:config)
    endtry
endfunction

function! Test_lsp_hover_applies_index_keyed_object_translation() abort
    let l:config = s:setup()
    try
        let l:hover = {'kind': 'markdown', 'value': "```python\ndef read(path):\n```\nRead the file.\nKeep the input unchanged."}
        call s:show(l:hover)
        if !empty(s:requests)
            call call(s:requests[0].reply, ['{"0": "파일을 읽습니다.", "1": "입력을 유지합니다.", "5": "extra"}'])
            call assert_equal(['파일을 읽습니다.', '입력을 유지합니다.'], s:lines()[-2:],
                \ 'Index-keyed objects must apply and extra keys must be ignored')
        endif
        let s:requests = []
        call s:show(l:hover)
        if !empty(s:requests)
            call call(s:requests[0].reply, ['{"0": "파일을 읽습니다."}'])
            call assert_equal(['Read the file.', 'Keep the input unchanged.'], s:lines()[-2:],
                \ 'A missing index must leave the popup untouched')
        endif
    finally
        call s:cleanup(l:config)
    endtry
endfunction
