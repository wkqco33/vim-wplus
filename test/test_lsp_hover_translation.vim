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

function! s:show(contents) abort
    call wplus#lsp#_test_show_hover({'contents': a:contents}, 0)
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
