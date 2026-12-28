" test/test_ai_project_recent.vim — Project context recent edits, FIM injection and large-buffer guards

function! s:setup_openai_env() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_model = 'test-model'
    let g:wplus_ai_api_key = 'dummy-key'
    let g:wplus_ai_completion_model = ''
    let g:wplus_ai_ollama_fim = 0
    let g:wplus_ai_suggest_project_context = 1
    let g:wplus_ai_suggest_context_chars = 3000
endfunction

function! s:save_ai_globals() abort
    return {
        \ 'provider': g:wplus_ai_provider,
        \ 'model': g:wplus_ai_model,
        \ 'api_key': g:wplus_ai_api_key,
        \ 'completion_model': g:wplus_ai_completion_model,
        \ 'ollama_fim': g:wplus_ai_ollama_fim,
        \ 'context_lines': g:wplus_ai_suggest_context_lines,
        \ 'block_sensitive': g:wplus_ai_block_sensitive_context,
        \ 'allow_sensitive': g:wplus_ai_allow_sensitive_context,
        \ 'project_context': get(g:, 'wplus_ai_suggest_project_context', 1),
        \ 'context_chars': get(g:, 'wplus_ai_suggest_context_chars', 3000),
        \ }
endfunction

function! s:restore_ai_globals(saved) abort
    let g:wplus_ai_provider = a:saved.provider
    let g:wplus_ai_model = a:saved.model
    let g:wplus_ai_api_key = a:saved.api_key
    let g:wplus_ai_completion_model = a:saved.completion_model
    let g:wplus_ai_ollama_fim = a:saved.ollama_fim
    let g:wplus_ai_suggest_context_lines = a:saved.context_lines
    let g:wplus_ai_block_sensitive_context = a:saved.block_sensitive
    let g:wplus_ai_allow_sensitive_context = a:saved.allow_sensitive
    let g:wplus_ai_suggest_project_context = a:saved.project_context
    let g:wplus_ai_suggest_context_chars = a:saved.context_chars
endfunction

function! Test_ai_project_context_recent_edits() abort
    call s:setup_openai_env()
    let l:saved = s:save_ai_globals()
    let l:root = tempname()
    let l:save_cwd = getcwd()
    try
        call mkdir(l:root . '/.git', 'p')
        call mkdir(l:root . '/pkg', 'p')
        call wplus#root#clear_cache()
        call wplus#ai#project_context#_test_clear_recent_edits()

        let l:cur_file = l:root . '/pkg/main.py'
        let l:lines = []
        for l:i in range(1, 100)
            call add(l:lines, 'line_' . l:i . ' = ' . l:i)
        endfor
        call writefile(l:lines, l:cur_file)
        execute 'edit!' fnameescape(l:cur_file)
        setlocal filetype=python
        let l:cur_buf = bufnr('%')

        call wplus#ai#project_context#_test_record_edit(999, l:root . '/pkg/model.py', 10, 'old_field = 1', 'new_field = 2')
        call wplus#ai#project_context#_test_record_edit(l:cur_buf, l:cur_file, 98, 'line_98 = 98', 'line_98 = 999')

        call cursor(100, 1)
        let l:prefix = wplus#ai#context#get_prefix(100, 1, 20)
        let l:data = json_decode(wplus#ai#_test_build_suggest_payload(l:prefix, ''))
        let l:user = l:data.messages[1].content

        call assert_match('<RECENT_EDITS>', l:user, 'Prompt should include <RECENT_EDITS> for non-adjacent edits')
        call assert_match('new_field = 2', l:user, 'Remote recent edit should be included')
        call assert_notmatch('line_98 = 999', l:user, 'Adjacent edit near cursor must be excluded to avoid redundancy')
    finally
        call wplus#ai#project_context#_test_clear_recent_edits()
        silent! execute 'cd' fnameescape(l:save_cwd)
        silent! execute 'bwipeout!'
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_ai_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_context_fim_comment_injection_and_compat() abort
    call wplus#ai#setup()
    let l:saved = s:save_ai_globals()
    let l:root = tempname()
    let l:save_cwd = getcwd()
    try
        let g:wplus_ai_provider = 'ollama'
        let g:wplus_ai_model = 'qwen2.5-coder:7b'
        let g:wplus_ai_completion_model = 'qwen2.5-coder:7b'
        let g:wplus_ai_ollama_fim = 1
        let g:wplus_ai_suggest_project_context = 1
        let g:wplus_ai_suggest_context_chars = 3000
        call wplus#ai#project_context#_test_clear_recent_edits()

        " Unnamed empty buffer with no external context: prompt must stay exact prefix
        enew!
        setlocal buftype=nofile bufhidden=wipe noswapfile
        let l:compat_data = json_decode(wplus#ai#_test_build_suggest_payload('def foo():', '    return'))
        call assert_equal('def foo():', l:compat_data.prompt, 'FIM prompt without extra context must stay exact prefix')
        bwipeout!

        " Named file with project context: comment header injected before prefix
        call mkdir(l:root . '/.git', 'p')
        call mkdir(l:root . '/pkg', 'p')
        call wplus#root#clear_cache()
        let l:lines = ['import sys', 'class Config:', '    pass']
        for l:i in range(4, 120)
            call add(l:lines, 'x' . l:i . ' = ' . l:i)
        endfor
        let l:file = l:root . '/pkg/service.py'
        call writefile(l:lines, l:file)
        execute 'edit!' fnameescape(l:file)
        setlocal filetype=python
        call cursor(120, 1)

        let l:prefix = "def run():\n    return "
        let l:fim_data = json_decode(wplus#ai#_test_build_suggest_payload(l:prefix, ''))
        call assert_match('# Path: pkg/service\.py', l:fim_data.prompt, 'FIM prompt should inject comment-formatted path')
        call assert_match('# import sys', l:fim_data.prompt, 'FIM prompt should inject comment-formatted file header')
        call assert_true(strpart(l:fim_data.prompt, strlen(l:fim_data.prompt) - strlen(l:prefix)) ==# l:prefix,
            \ 'FIM prompt must end with exact original prefix')
    finally
        silent! execute 'cd' fnameescape(l:save_cwd)
        silent! execute 'bwipeout!'
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_ai_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_context_large_buffer_is_not_snapshotted() abort
    call s:setup_openai_env()
    let l:saved = s:save_ai_globals()
    let l:buf = -1
    try
        call wplus#ai#project_context#_test_clear_recent_edits()
        enew!
        setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
        execute 'file ' . fnameescape(tempname() . '.py')
        let l:lines = map(range(1, 2001), "'line_' . v:val")
        call setline(1, l:lines)
        let l:buf = bufnr('%')
        call wplus#ai#project_context#snapshot_buffer(l:buf)
        call setline(1, 'changed_line_1')
        call wplus#ai#project_context#record_edit(l:buf)
        let l:recent = wplus#ai#project_context#get_recent_edits(0, 0, 1000)
        call assert_equal('', l:recent, 'Buffers over 2000 lines must not be snapshotted or recorded')
    finally
        call wplus#ai#project_context#_test_clear_recent_edits()
        if l:buf > 0
            silent! execute 'bwipeout!' l:buf
        endif
        call s:restore_ai_globals(l:saved)
    endtry
endfunction
