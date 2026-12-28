" test/test_ai_project_context.vim — Project-aware Ghost Text context tests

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

function! Test_ai_project_context_file_header_and_relative_path() abort
    call s:setup_openai_env()
    let l:saved = s:save_ai_globals()
    let l:root = tempname()
    let l:save_cwd = getcwd()
    try
        call mkdir(l:root . '/.git', 'p')
        call mkdir(l:root . '/pkg', 'p')
        call wplus#root#clear_cache()

        let l:lines = ['import json', 'class OrderItem:', '    pass']
        for l:i in range(4, 129)
            call add(l:lines, 'def filler_' . l:i . '(): return ' . l:i)
        endfor
        call add(l:lines, 'item = ')
        let l:file = l:root . '/pkg/service.py'
        call writefile(l:lines, l:file)

        let g:wplus_ai_suggest_context_lines = 40
        execute 'edit!' fnameescape(l:file)
        setlocal filetype=python
        call cursor(130, 8)
        let l:prefix = wplus#ai#context#get_prefix(130, 8, 40)
        let l:data = json_decode(wplus#ai#_test_build_suggest_payload(l:prefix, ''))
        let l:user = l:data.messages[1].content

        call assert_match('File: pkg/service\.py', l:user, 'Prompt should include relative path from project root')
        call assert_match('<FILE_HEADER>', l:user, 'Long file should include <FILE_HEADER>')
        call assert_match('import json', l:user, 'File header should keep top imports')
        call assert_match('class OrderItem:', l:user, 'File header should keep top type definitions')

        " Short file: top lines already inside prefix -> no duplicate <FILE_HEADER>
        let l:short_file = l:root . '/pkg/short.py'
        call writefile(['import json', 'x = 1', 'y = '], l:short_file)
        execute 'edit!' fnameescape(l:short_file)
        setlocal filetype=python
        call cursor(3, 5)
        let l:short_prefix = wplus#ai#context#get_prefix(3, 5, 40)
        let l:short_data = json_decode(wplus#ai#_test_build_suggest_payload(l:short_prefix, ''))
        call assert_notmatch('<FILE_HEADER>', l:short_data.messages[1].content, 'Short file must not duplicate prefix in <FILE_HEADER>')
    finally
        silent! execute 'cd' fnameescape(l:save_cwd)
        silent! execute 'bwipeout!'
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_ai_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_context_nearby_lsp_diagnostics() abort
    call s:setup_openai_env()
    let l:saved = s:save_ai_globals()
    try
        enew!
        setlocal buftype=nofile bufhidden=wipe noswapfile filetype=go
        let l:lines = []
        for l:i in range(1, 85)
            call add(l:lines, 'var x' . l:i . ' = ' . l:i)
        endfor
        call setline(1, l:lines)
        call cursor(12, 1)
        let b:wplus_lsp_diags = {
            \ 10: [{'sev': 1, 'msg': 'undefined: userRepo', 'col': 5}],
            \ 11: [{'sev': 1, 'msg': "api_key = 'abcdefghijklmnop'", 'col': 1}],
            \ 80: [{'sev': 2, 'msg': 'far warning', 'col': 1}],
            \ }

        let l:prefix = wplus#ai#context#get_prefix(12, 1, 20)
        let l:data = json_decode(wplus#ai#_test_build_suggest_payload(l:prefix, ''))
        let l:user = l:data.messages[1].content

        call assert_match('Diagnostics nearby:', l:user, 'Prompt should include nearby diagnostics section')
        call assert_match('L10 \[error\]: undefined: userRepo', l:user, 'Nearby diagnostic should be formatted with line and severity')
        call assert_notmatch('far warning', l:user, 'Far diagnostics must be excluded')
        call assert_notmatch('abcdefghijklmnop', l:user, 'Sensitive diagnostic text must be excluded')
    finally
        unlet! b:wplus_lsp_diags
        bwipeout!
        call s:restore_ai_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_context_jaccard_related_buffers() abort
    call s:setup_openai_env()
    let l:saved = s:save_ai_globals()
    let l:root = tempname()
    let l:save_cwd = getcwd()
    let l:bufs = []
    try
        call mkdir(l:root . '/.git', 'p')
        call wplus#root#clear_cache()

        let l:file_a = l:root . '/orders.py'
        call writefile([
            \ 'class OrderProcessor:',
            \ '    def calculate_discount(self, total, coupon):',
            \ '        return self.apply_coupon(total, coupon)',
            \ ], l:file_a)

        let l:file_b = l:root . '/math_ops.py'
        call writefile([
            \ 'class MatrixSolver:',
            \ '    def eigenvalue(self, matrix):',
            \ '        return matrix',
            \ ], l:file_b)

        let l:file_cur = l:root . '/checkout.py'
        call writefile([
            \ 'def run_checkout(processor, total, coupon):',
            \ '    # OrderProcessor calculate_discount apply_coupon',
            \ '    return processor.',
            \ ], l:file_cur)

        execute 'edit!' fnameescape(l:file_a)
        setlocal filetype=python bufhidden=hide
        call add(l:bufs, bufnr('%'))

        execute 'edit!' fnameescape(l:file_b)
        setlocal filetype=python bufhidden=hide
        call add(l:bufs, bufnr('%'))

        execute 'edit!' fnameescape(l:file_cur)
        setlocal filetype=python bufhidden=hide
        call add(l:bufs, bufnr('%'))
        call cursor(3, 22)

        let l:prefix = wplus#ai#context#get_prefix(3, 22, 50)
        let l:data = json_decode(wplus#ai#_test_build_suggest_payload(l:prefix, ''))
        let l:user = l:data.messages[1].content

        call assert_match('<RELATED_CONTEXT>', l:user, 'Related open buffers should produce <RELATED_CONTEXT>')
        let l:rel_block = matchstr(l:user, '\m<RELATED_CONTEXT>\zs\_.\{-}\ze</RELATED_CONTEXT>')
        call assert_match('calculate_discount', l:rel_block, 'High-overlap buffer A snippet should be included')
        call assert_notmatch('MatrixSolver', l:rel_block, 'Unrelated buffer B snippet should be excluded')
    finally
        silent! execute 'cd' fnameescape(l:save_cwd)
        for l:b in l:bufs
            silent! execute 'bwipeout!' l:b
        endfor
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_ai_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_context_alternate_file_and_local_import() abort
    call s:setup_openai_env()
    let l:saved = s:save_ai_globals()
    let l:root = tempname()
    let l:save_cwd = getcwd()
    try
        call mkdir(l:root . '/.git', 'p')
        call mkdir(l:root . '/include', 'p')
        call mkdir(l:root . '/src', 'p')
        call wplus#root#clear_cache()

        call writefile([
            \ 'class Widget {',
            \ 'public:',
            \ '    int compute(int x);',
            \ '};',
            \ ], l:root . '/include/widget.hpp')
        call writefile([
            \ '#include "widget.hpp"',
            \ 'int Widget::',
            \ ], l:root . '/src/widget.cpp')

        execute 'edit!' fnameescape(l:root . '/src/widget.cpp')
        setlocal filetype=cpp
        call cursor(2, 13)
        let l:cpp_prefix = wplus#ai#context#get_prefix(2, 13, 50)
        let l:cpp_data = json_decode(wplus#ai#_test_build_suggest_payload(l:cpp_prefix, ''))
        let l:cpp_user = l:cpp_data.messages[1].content

        call assert_match('widget\.hpp', l:cpp_user, 'C++ source should include alternate header path')
        call assert_match('int compute', l:cpp_user, 'C++ source should include declarations from alternate header')
        silent! execute 'bwipeout!'

        call writefile([
            \ 'def calc_tax(amount: int) -> int:',
            \ '    return amount // 10',
            \ ], l:root . '/pricing.py')
        call writefile([
            \ 'from pricing import calc_tax',
            \ 'def total_price(amount):',
            \ '    return ',
            \ ], l:root . '/checkout.py')

        execute 'edit!' fnameescape(l:root . '/checkout.py')
        setlocal filetype=python
        call cursor(3, 12)
        let l:py_prefix = wplus#ai#context#get_prefix(3, 12, 50)
        let l:py_data = json_decode(wplus#ai#_test_build_suggest_payload(l:py_prefix, ''))
        let l:py_user = l:py_data.messages[1].content

        call assert_match('pricing\.py', l:py_user, 'Python file should reference imported local module')
        call assert_match('def calc_tax', l:py_user, 'Python file should include imported function signature')
    finally
        silent! execute 'cd' fnameescape(l:save_cwd)
        silent! execute 'bwipeout!'
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_ai_globals(l:saved)
    endtry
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

function! Test_ai_project_context_blocks_sensitive_external_sources() abort
    call s:setup_openai_env()
    let l:saved = s:save_ai_globals()
    let l:root = tempname()
    let l:save_cwd = getcwd()
    let l:bufs = []
    try
        let g:wplus_ai_block_sensitive_context = 1
        let g:wplus_ai_allow_sensitive_context = 0
        call mkdir(l:root . '/.git', 'p')
        call wplus#root#clear_cache()

        let l:env_file = l:root . '/.env'
        call writefile(['TokenSync = "secret_env_marker"', 'API_KEY=abcdefghijklmno12345'], l:env_file)
        let l:sec_name = l:root . '/private.key'
        call writefile(['def build_order():', '    secret_named_marker = 1'], l:sec_name)
        let l:bad_helper = l:root . '/helper.py'
        call writefile([
            \ 'def build_order_helper():',
            \ "    api_key = 'abcdefghijklmnop'",
            \ '    return "leaked_inline_secret"',
            \ ], l:bad_helper)
        let l:app_file = l:root . '/app.py'
        call writefile([
            \ 'def main():',
            \ '    # build_order build_order_helper TokenSync',
            \ '    return ',
            \ ], l:app_file)

        for l:f in [l:env_file, l:sec_name, l:bad_helper]
            execute 'edit!' fnameescape(l:f)
            setlocal filetype=python bufhidden=hide
            call add(l:bufs, bufnr('%'))
        endfor

        execute 'edit!' fnameescape(l:app_file)
        setlocal filetype=python bufhidden=hide
        call add(l:bufs, bufnr('%'))
        call cursor(3, 12)
        let l:prefix = wplus#ai#context#get_prefix(3, 12, 50)

        let l:chat_str = wplus#ai#_test_build_suggest_payload(l:prefix, '')
        call assert_notmatch('secret_env_marker', l:chat_str, '.env buffer must never leak into chat payload')
        call assert_notmatch('secret_named_marker', l:chat_str, 'Secret key filename buffer must never leak into chat payload')
        call assert_notmatch('leaked_inline_secret', l:chat_str, 'Buffer with literal secret must never leak into chat payload')

        let g:wplus_ai_provider = 'ollama'
        let g:wplus_ai_model = 'qwen2.5-coder:7b'
        let g:wplus_ai_ollama_fim = 1
        let l:fim_str = wplus#ai#_test_build_suggest_payload(l:prefix, '')
        call assert_notmatch('secret_env_marker', l:fim_str, '.env buffer must never leak into FIM payload')
        call assert_notmatch('secret_named_marker', l:fim_str, 'Secret key filename buffer must never leak into FIM payload')
        call assert_notmatch('leaked_inline_secret', l:fim_str, 'Buffer with literal secret must never leak into FIM payload')
    finally
        silent! execute 'cd' fnameescape(l:save_cwd)
        for l:b in l:bufs
            silent! execute 'bwipeout!' l:b
        endfor
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_ai_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_context_toggle_and_budget() abort
    call s:setup_openai_env()
    let l:saved = s:save_ai_globals()
    let l:root = tempname()
    let l:save_cwd = getcwd()
    let l:bufs = []
    try
        call mkdir(l:root . '/.git', 'p')
        call wplus#root#clear_cache()
        call wplus#ai#project_context#_test_clear_recent_edits()

        let l:other = l:root . '/other.py'
        let l:other_lines = ['class SharedWidget:']
        for l:i in range(1, 30)
            call add(l:other_lines, '    def method_' . l:i . '(self): return "' . repeat('x', 40) . '"')
        endfor
        call writefile(l:other_lines, l:other)

        let l:main = l:root . '/main.py'
        let l:main_lines = ['import os', 'class LocalCfg: pass']
        for l:i in range(3, 90)
            call add(l:main_lines, 'v' . l:i . ' = ' . l:i)
        endfor
        call add(l:main_lines, '# SharedWidget method_1 method_2')
        call writefile(l:main_lines, l:main)

        execute 'edit!' fnameescape(l:other)
        setlocal filetype=python bufhidden=hide
        call add(l:bufs, bufnr('%'))

        execute 'edit!' fnameescape(l:main)
        setlocal filetype=python bufhidden=hide
        call add(l:bufs, bufnr('%'))
        call cursor(91, 1)
        let b:wplus_lsp_diags = {91: [{'sev': 1, 'msg': 'sample diag', 'col': 1}]}
        call wplus#ai#project_context#_test_record_edit(999, l:root . '/z.py', 5, 'a', 'b')

        let l:prefix = wplus#ai#context#get_prefix(91, 1, 20)

        " Disabled toggle must omit all extra project context sections
        let g:wplus_ai_suggest_project_context = 0
        let l:off_data = json_decode(wplus#ai#_test_build_suggest_payload(l:prefix, ''))
        let l:off_user = l:off_data.messages[1].content
        call assert_notmatch('<FILE_HEADER>', l:off_user)
        call assert_notmatch('<RELATED_CONTEXT>', l:off_user)
        call assert_notmatch('<RECENT_EDITS>', l:off_user)
        call assert_notmatch('Diagnostics nearby:', l:off_user)

        " Small char budget must cap the bundle length
        let g:wplus_ai_suggest_project_context = 1
        let g:wplus_ai_suggest_context_chars = 200
        let l:bundle = wplus#ai#project_context#build_bundle(l:prefix, '', 91)
        let l:total = strlen(l:bundle.header) + strlen(l:bundle.diagnostics) + strlen(l:bundle.recent_edits) + strlen(l:bundle.snippets)
        call assert_true(l:total <= 260, 'Bundle extra context should respect g:wplus_ai_suggest_context_chars budget')
    finally
        unlet! b:wplus_lsp_diags
        call wplus#ai#project_context#_test_clear_recent_edits()
        silent! execute 'cd' fnameescape(l:save_cwd)
        for l:b in l:bufs
            silent! execute 'bwipeout!' l:b
        endfor
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_ai_globals(l:saved)
    endtry
endfunction
