" test/test_ai_project_index.vim — Repository index, ranking and repo context tests

function! s:setup_env() abort
    call wplus#ai#setup()
    let g:wplus_ai_provider = 'openai'
    let g:wplus_ai_model = 'test-model'
    let g:wplus_ai_api_key = 'dummy-key'
    let g:wplus_ai_completion_model = ''
    let g:wplus_ai_ollama_fim = 0
    let g:wplus_ai_suggest_project_context = 1
    let g:wplus_ai_suggest_context_chars = 3000
    let g:wplus_ai_suggest_repo_index = 1
    let g:wplus_ai_suggest_index_max_files = 2000
    let g:wplus_ai_suggest_index_ttl = 60
    let g:wplus_ai_suggest_index_cache = 0
endfunction

function! s:save_globals() abort
    let l:names = [
        \ 'wplus_ai_provider', 'wplus_ai_model', 'wplus_ai_api_key',
        \ 'wplus_ai_completion_model', 'wplus_ai_ollama_fim',
        \ 'wplus_ai_suggest_project_context', 'wplus_ai_suggest_context_chars',
        \ 'wplus_ai_suggest_repo_index', 'wplus_ai_suggest_index_max_files',
        \ 'wplus_ai_suggest_index_ttl', 'wplus_ai_suggest_index_cache',
        \ ]
    let l:saved = {}
    for l:name in l:names
        let l:saved[l:name] = exists('g:' . l:name) ? g:[l:name] : v:null
    endfor
    return l:saved
endfunction

function! s:restore_globals(saved) abort
    for [l:name, l:val] in items(a:saved)
        if type(l:val) == v:t_number || type(l:val) == v:t_string || type(l:val) == v:t_float
            let g:[l:name] = l:val
        elseif type(l:val) == v:t_list || type(l:val) == v:t_dict
            let g:[l:name] = deepcopy(l:val)
        elseif !has_key(g:, l:name) && l:val is v:null
            continue
        endif
    endfor
endfunction

function! Test_ai_project_index_builds_symbols_and_limits() abort
    call s:setup_env()
    let l:saved = s:save_globals()
    let l:root = tempname()
    try
        call mkdir(l:root . '/.git', 'p')
        call mkdir(l:root . '/src', 'p')
        call mkdir(l:root . '/unopened', 'p')
        call wplus#root#clear_cache()
        call wplus#ai#project_context#index#reset()

        call writefile([
            \ 'class OrderProcessor:',
            \ '    def calculate_discount(self, total):',
            \ '        return total',
            \ ], l:root . '/src/orders.py')
        call writefile([
            \ 'def compute_tax(amount):',
            \ '    return amount // 10',
            \ ], l:root . '/unopened/tax.py')
        call writefile(['package util', 'func Helper(x int) int { return x }'], l:root . '/src/util.go')
        call writefile(['API_KEY=abcdefghijklmno12345'], l:root . '/.env')
        let l:big = ['def huge_value(): return 1']
        for l:i in range(1, 4000)
            call add(l:big, 'x' . l:i . ' = "' . repeat('y', 20) . '"')
        endfor
        call writefile(l:big, l:root . '/src/big.py')

        let l:idx = wplus#ai#project_context#index#refresh_now(l:root)
        call assert_true(has_key(l:idx.files, 'src/orders.py'), 'Index should include python files')
        call assert_true(has_key(l:idx.files, 'unopened/tax.py'), 'Index should include files that were never opened')
        call assert_true(has_key(l:idx.files, 'src/util.go'), 'Index should include go files')
        call assert_false(has_key(l:idx.files, '.env'), 'Sensitive files must be excluded from the index')
        call assert_false(has_key(l:idx.files, 'src/big.py'), 'Files over the byte limit must be excluded')

        let l:syms = l:idx.files['src/orders.py'].symbols
        call assert_equal('OrderProcessor', l:syms[0].name)
        call assert_equal('class', l:syms[0].kind)
        call assert_equal(1, l:syms[0].lnum)
        call assert_equal('calculate_discount', l:syms[1].name)
        call assert_equal(2, l:syms[1].lnum)
        call assert_true(has_key(l:idx.token_index, 'calculate'), 'Token index should index split identifier words')
        call assert_true(has_key(l:idx.token_index, 'discount'), 'Token index should index snake_case parts')

        " max_files caps the indexed set and records truncation
        let g:wplus_ai_suggest_index_max_files = 2
        call wplus#ai#project_context#index#reset()
        let l:capped = wplus#ai#project_context#index#refresh_now(l:root)
        call assert_true(len(l:capped.files) <= 2, 'Index must respect max_files')
        call assert_equal(1, l:capped.truncated, 'Truncated index must be flagged')
    finally
        call wplus#ai#project_context#index#reset()
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_index_rank_prefers_imports_and_identifiers() abort
    call s:setup_env()
    let l:saved = s:save_globals()
    let l:root = tempname()
    try
        call mkdir(l:root . '/.git', 'p')
        call wplus#root#clear_cache()
        call wplus#ai#project_context#index#reset()

        call writefile([
            \ 'def calc_tax(amount):',
            \ '    return amount // 10',
            \ 'def unrelated_helper():',
            \ '    return 1',
            \ ], l:root . '/pricing.py')
        call writefile([
            \ 'def calc_tax(amount):',
            \ '    return amount // 20',
            \ ], l:root . '/legacy.py')
        call writefile([
            \ 'from pricing import calc_tax',
            \ 'def total_price(amount):',
            \ '    return calc_tax(amount)',
            \ ], l:root . '/checkout.py')
        call writefile([
            \ 'class ServerConfig:',
            \ '    def getHTTPResponse(self): pass',
            \ ], l:root . '/http_server.py')
        call writefile([
            \ 'def calcTax(amount):',
            \ '    return amount // 30',
            \ ], l:root . '/camel.py')
        call writefile([
            \ 'from checkout import total_price',
            \ 'report = total_price(10)',
            \ ], l:root . '/report.py')

        let l:idx = wplus#ai#project_context#index#refresh_now(l:root)
        let l:ctx = wplus#ai#project_context#repo#build_ctx(l:root, l:idx, l:root . '/checkout.py')
        call assert_true(has_key(l:ctx.imports, 'pricing.py'), 'Local python import must be resolved')
        call assert_true(has_key(l:ctx.reverse, 'report.py'), 'Reverse import edges must be discovered')

        let l:q = {'calc': 1, 'tax': 1}
        let l:cands = wplus#ai#project_context#rank#find(l:idx, l:q, l:ctx, 5)
        call assert_true(len(l:cands) >= 1, 'Ranking should find calc_tax')
        call assert_equal('pricing.py', l:cands[0].path
            \ , 'Imported file symbol must outrank an identical unrelated symbol')
        call assert_equal('calc_tax', l:cands[0].name)
        call assert_true(index(map(copy(l:cands), 'v:val.name'), 'unrelated_helper') < 0
            \ , 'Unrelated symbols must not be returned')
        let l:all = wplus#ai#project_context#rank#find(l:idx, l:q, l:ctx, 10)
        call assert_true(index(map(copy(l:all), 'v:val.name'), 'calcTax') >= 0,
            \ 'camelCase symbol matching the query must be ranked')

        let l:words = wplus#ai#project_context#similarity#split_words('HTTPServerConfig')
        call assert_true(index(l:words, 'http') >= 0 && index(l:words, 'server') >= 0
            \ && index(l:words, 'config') >= 0, 'CamelCase identifiers must be split into words')
        let l:words2 = wplus#ai#project_context#similarity#split_words('getHTTPResponse')
        call assert_true(index(l:words2, 'get') >= 0 && index(l:words2, 'response') >= 0
            \ , 'Acronym boundaries must be split')
    finally
        call wplus#ai#project_context#index#reset()
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_index_transitive_and_reverse_imports() abort
    call s:setup_env()
    let l:saved = s:save_globals()
    let l:root = tempname()
    try
        call mkdir(l:root . '/.git', 'p')
        call wplus#root#clear_cache()
        call wplus#ai#project_context#index#reset()

        call writefile(['def c_func(): return 3'], l:root . '/c.py')
        call writefile(['from c import c_func', 'def b_func(): return c_func()'], l:root . '/b.py')
        call writefile(['from b import b_func', 'def a_func(): return b_func()'], l:root . '/a.py')
        call writefile(['from a import a_func', 'def d_func(): return a_func()'], l:root . '/d.py')

        let l:idx = wplus#ai#project_context#index#refresh_now(l:root)
        let l:ctx = wplus#ai#project_context#repo#build_ctx(l:root, l:idx, l:root . '/a.py')
        call assert_true(has_key(l:ctx.imports, 'b.py'), 'Direct import must be in ctx.imports')
        call assert_true(has_key(l:ctx.transitive, 'c.py'), 'Depth-2 import must be in ctx.transitive')
        call assert_true(has_key(l:ctx.reverse, 'd.py'), 'Reverse import must be in ctx.reverse')
        call assert_false(has_key(l:ctx.imports, 'c.py'), 'Transitive import must not be reported as direct')

        call mkdir(l:root . '/pkg', 'p')
        call writefile(['def helper(): return 1'], l:root . '/pkg/helper.py')
        call writefile(['def sub_thing(): return 2'], l:root . '/pkg/sub.py')
        call writefile([
            \ 'from . import helper',
            \ 'from .sub import sub_thing',
            \ 'def pkg_entry(): return helper.helper() + sub_thing()',
            \ ], l:root . '/pkg/main.py')
        call wplus#ai#project_context#index#reset()
        let l:idx2 = wplus#ai#project_context#index#refresh_now(l:root)
        let l:imports = l:idx2.files['pkg/main.py'].imports
        call assert_true(index(l:imports, 'pkg/helper.py') >= 0,
            \ 'from . import helper must resolve to the sibling module')
        call assert_true(index(l:imports, 'pkg/sub.py') >= 0,
            \ 'from .sub import name must resolve relative to the package')
    finally
        call wplus#ai#project_context#index#reset()
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_index_bundle_uses_repo_snippets_and_map() abort
    call s:setup_env()
    let l:saved = s:save_globals()
    let l:root = tempname()
    try
        call mkdir(l:root . '/.git', 'p')
        call mkdir(l:root . '/src', 'p')
        call wplus#root#clear_cache()
        call wplus#ai#project_context#index#reset()
        call wplus#ai#project_context#_test_clear_recent_edits()

        call writefile([
            \ 'def compute_tax(amount):',
            \ '    # tax bracket helper',
            \ '    return amount // 10',
            \ ], l:root . '/src/tax.py')
        call mkdir(l:root . '/src/util', 'p')
        call writefile(['def nested_helper(): return 1'], l:root . '/src/util/extra.py')
        call writefile([
            \ 'def invoice_total(amount):',
            \ '    # compute_tax amount tax bracket helper',
            \ '    return ',
            \ ], l:root . '/src/app.py')

        call wplus#ai#project_context#index#refresh_now(l:root)

        execute 'edit!' fnameescape(l:root . '/src/app.py')
        setlocal filetype=python
        call cursor(3, 12)
        let l:prefix = wplus#ai#context#get_prefix(3, 12, 50)
        let l:data = json_decode(wplus#ai#_test_build_suggest_payload(l:prefix, ''))
        let l:user = l:data.messages[1].content

        call assert_match('<PROJECT_MAP>', l:user, 'Indexed repository should add a project map')
        call assert_match('src/', l:user, 'Project map should describe top-level directories')
        let l:map = matchstr(l:user, '\m<PROJECT_MAP>\zs\_.\{-}\ze</PROJECT_MAP>')
        call assert_true(stridx(l:map, 'src/ (') < stridx(l:map, '  src/util/ ('),
            \ 'Project map must list a parent directory before its children')
        call assert_match('<RELATED_CONTEXT>', l:user, 'Repository snippets should be included')
        let l:rel = matchstr(l:user, '\m<RELATED_CONTEXT>\zs\_.\{-}\ze</RELATED_CONTEXT>')
        call assert_match('def compute_tax', l:rel, 'Unopened repository symbol snippet should be included')
        call assert_match('return amount // 10', l:rel, 'Snippet should include the function body')
        call assert_notmatch('invoice_total', l:rel, 'Current file symbols must not be repeated as repo snippets')

        " Lines already present in the prefix are filtered out of repo snippets
        let l:dup_prefix = l:prefix . "\ndef compute_tax(amount):"
        let l:snip = wplus#ai#project_context#repo#collect_snippets(
            \ l:root, wplus#ai#project_context#index#get(l:root), l:root . '/src/app.py',
            \ l:dup_prefix, '', 3000)
        call assert_true(stridx(l:snip, 'def compute_tax(amount):') < 0,
            \ 'Repository snippets must drop lines already present in the prefix')
    finally
        call wplus#ai#project_context#index#reset()
        silent! execute 'bwipeout!'
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_index_blocks_sensitive_and_budget() abort
    call s:setup_env()
    let l:saved = s:save_globals()
    let l:root = tempname()
    try
        call mkdir(l:root . '/.git', 'p')
        call mkdir(l:root . '/src', 'p')
        call wplus#root#clear_cache()
        call wplus#ai#project_context#index#reset()
        call wplus#ai#project_context#_test_clear_recent_edits()

        call writefile([
            \ 'def leak_marker():',
            \ "    api_key = 'abcdefghijklmnop'",
            \ '    return "leaked_inline_secret"',
            \ ], l:root . '/src/leak.py')
        call writefile(['def private_marker(): return "private_key_secret"'], l:root . '/src/private.key')
        call writefile([
            \ 'def app_entry(amount):',
            \ '    # leak_marker private_marker amount secret',
            \ '    return ',
            \ ], l:root . '/src/app.py')
        call wplus#ai#project_context#index#refresh_now(l:root)

        execute 'edit!' fnameescape(l:root . '/src/app.py')
        setlocal filetype=python
        call cursor(3, 12)
        let l:prefix = wplus#ai#context#get_prefix(3, 12, 50)

        let l:payload = wplus#ai#_test_build_suggest_payload(l:prefix, '')
        call assert_notmatch('leaked_inline_secret', l:payload, 'Secret content must not leak through repo snippets')
        call assert_notmatch('abcdefghijklmnop', l:payload, 'Credential-like lines must not leak through repo snippets')
        call assert_notmatch('private_key_secret', l:payload, 'Sensitive filenames must not leak through the index')

        let g:wplus_ai_suggest_context_chars = 200
        let l:bundle = wplus#ai#project_context#build_bundle(l:prefix, '', 3)
        let l:total = strlen(l:bundle.header) + strlen(l:bundle.diagnostics)
            \ + strlen(l:bundle.recent_edits) + strlen(l:bundle.snippets)
            \ + strlen(l:bundle.repo_map)
        call assert_true(l:total <= 260, 'All extra context sections including repo map must respect the budget')
    finally
        call wplus#ai#project_context#index#reset()
        call wplus#ai#project_context#_test_clear_recent_edits()
        silent! execute 'bwipeout!'
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_index_cold_cache_never_blocks_request_path() abort
    call s:setup_env()
    let l:saved = s:save_globals()
    let l:root = tempname()
    try
        call mkdir(l:root . '/.git', 'p')
        call writefile(['def quick_helper(): return 1'], l:root . '/helper.py')
        call wplus#root#clear_cache()
        call wplus#ai#project_context#index#reset()

        call assert_equal({}, wplus#ai#project_context#index#get(l:root),
            \ 'Cold cache lookup must return an empty index without building synchronously')
        call assert_false(wplus#ai#project_context#index#is_building(l:root),
            \ 'Cold cache lookup must not start a synchronous build')

        call wplus#ai#project_context#index#maybe_refresh(l:root)
        call assert_true(wplus#ai#project_context#index#is_building(l:root),
            \ 'maybe_refresh must schedule a background build instead of running inline')
        call assert_true(WaitUntil({-> !wplus#ai#project_context#index#is_building(l:root)}, 3000),
            \ 'Background index build should finish')
        let l:idx = wplus#ai#project_context#index#get(l:root)
        call assert_true(has_key(l:idx.files, 'helper.py'), 'Background build must populate the index')
    finally
        call wplus#ai#project_context#index#reset()
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_index_resolves_c_cpp_js_go_and_vim_imports() abort
    call s:setup_env()
    let l:saved = s:save_globals()
    let l:root = tempname()
    try
        call mkdir(l:root . '/.git', 'p')
        call mkdir(l:root . '/include', 'p')
        call mkdir(l:root . '/src', 'p')
        call mkdir(l:root . '/web', 'p')
        call mkdir(l:root . '/goapp', 'p')
        call mkdir(l:root . '/autoload/wplus/foo', 'p')
        call mkdir(l:root . '/plugin', 'p')
        call wplus#root#clear_cache()
        call wplus#ai#project_context#index#reset()

        call writefile(['class Widget {', 'public:', '    int compute(int x);', '};'], l:root . '/include/widget.hpp')
        call writefile(['#include "widget.hpp"', 'int Widget::'], l:root . '/src/widget.cpp')
        call writefile(['export function helper() { return 1; }'], l:root . '/web/util.js')
        call writefile(["import { helper } from './util.js'", 'helper();'], l:root . '/web/app.js')
        call writefile(['package goapp', 'func A() int { return 1 }'], l:root . '/goapp/a.go')
        call writefile(['package goapp', 'func B() int { return 2 }'], l:root . '/goapp/b.go')
        call writefile(['function! wplus#foo#bar#baz() abort', '    return 1', 'endfunction'],
            \ l:root . '/autoload/wplus/foo/bar.vim')
        call writefile(['function! TestRef() abort', '    call wplus#foo#bar#baz()', 'endfunction'],
            \ l:root . '/plugin/main.vim')

        let l:idx = wplus#ai#project_context#index#refresh_now(l:root)
        call assert_true(index(l:idx.files['src/widget.cpp'].imports, 'include/widget.hpp') >= 0,
            \ 'C++ #include "..." must resolve')
        call assert_true(index(l:idx.files['web/app.js'].imports, 'web/util.js') >= 0,
            \ 'JS relative import must resolve')
        call assert_true(index(l:idx.files['goapp/a.go'].imports, 'goapp/b.go') >= 0,
            \ 'Go same-directory files must resolve')
        call assert_true(index(l:idx.files['plugin/main.vim'].imports, 'autoload/wplus/foo/bar.vim') >= 0,
            \ 'Vim wplus#...# autoload references must resolve')
    finally
        call wplus#ai#project_context#index#reset()
        call delete(l:root, 'rf')
        call wplus#root#clear_cache()
        call s:restore_globals(l:saved)
    endtry
endfunction

function! Test_ai_project_index_disk_cache_and_invalidation() abort
    call s:setup_env()
    let l:saved = s:save_globals()
    let l:root = tempname()
    let l:cache_home = tempname()
    let l:old_xdg = $XDG_CACHE_HOME
    try
        let $XDG_CACHE_HOME = l:cache_home
        let g:wplus_ai_suggest_index_cache = 1
        call mkdir(l:root . '/.git', 'p')
        call writefile(['def before_symbol(): return 1'], l:root . '/mod.py')
        call wplus#ai#project_context#index#reset()

        call wplus#ai#project_context#index#refresh_now(l:root)
        let l:cache_file = wplus#ai#project_context#index#cache_path(l:root)
        call assert_true(filereadable(l:cache_file), 'Disk cache file must be written')
        call assert_true(has_key(wplus#ai#project_context#index#refresh_now(l:root).files, 'mod.py'))

        " Memory reset must not read the disk cache on the request path; the
        " background refresh loads it and repopulates memory.
        call wplus#ai#project_context#index#reset()
        call assert_equal({}, wplus#ai#project_context#index#get(l:root),
            \ 'index#get must be memory-only and never load the disk cache synchronously')
        call wplus#ai#project_context#index#maybe_refresh(l:root)
        call assert_true(WaitUntil({-> !wplus#ai#project_context#index#is_building(l:root)}, 3000),
            \ 'Background refresh should finish')
        let l:loaded = wplus#ai#project_context#index#get(l:root)
        call assert_true(has_key(l:loaded, 'files'), 'Disk cache should be loaded into memory in the background')
        call assert_equal('before_symbol', l:loaded.files['mod.py'].symbols[0].name)

        " Invalidate the file, rewrite it, and rebuild
        call writefile(['def after_symbol(): return 2'], l:root . '/mod.py')
        call wplus#ai#project_context#index#invalidate(0, l:root . '/mod.py')
        let l:rebuilt = wplus#ai#project_context#index#refresh_now(l:root)
        call assert_equal('after_symbol', l:rebuilt.files['mod.py'].symbols[0].name,
            \ 'Invalidated file must be rescanned')
    finally
        let $XDG_CACHE_HOME = l:old_xdg
        call wplus#ai#project_context#index#reset()
        call delete(l:root, 'rf')
        call delete(l:cache_home, 'rf')
        call wplus#root#clear_cache()
        call s:restore_globals(l:saved)
    endtry
endfunction
