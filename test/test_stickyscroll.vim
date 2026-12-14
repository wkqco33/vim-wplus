" test/test_stickyscroll.vim — Sticky Scroll scope collection and popup collision safety

function! Test_stickyscroll_lsp_symbols_hierarchy() abort
    call wplus#stickyscroll#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    let l:lines = ['class OrderService:']
    for l:i in range(2, 9)
        call add(l:lines, '    # pad ' . l:i)
    endfor
    call add(l:lines, '    def calculate(self, order):')
    for l:i in range(11, 30)
        call add(l:lines, '        x = ' . l:i)
    endfor
    call setline(1, l:lines)
    let l:buf = bufnr('%')

    let l:symbols = [{
        \ 'name': 'OrderService',
        \ 'kind': 5,
        \ 'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 29, 'character': 0}},
        \ 'children': [
        \   {
        \     'name': 'calculate',
        \     'kind': 6,
        \     'range': {'start': {'line': 9, 'character': 4}, 'end': {'line': 24, 'character': 0}},
        \     'children': [
        \       {
        \         'name': 'x',
        \         'kind': 13,
        \         'range': {'start': {'line': 10, 'character': 8}, 'end': {'line': 10, 'character': 14}},
        \       },
        \     ],
        \   },
        \ ],
        \ }]

    " Both class (L1) and method (L10) are above top_line=12
    let l:scopes = wplus#stickyscroll#_test_collect_from_symbols(l:buf, l:symbols, 18, 12, 3)
    call assert_equal(['class OrderService:', '    def calculate(self, order):'], l:scopes,
        \ 'Nested LSP scopes above top_line should be returned outer-to-inner')

    " Method (L10) is visible when top_line=8 -> only class (L1) should appear
    let l:scopes2 = wplus#stickyscroll#_test_collect_from_symbols(l:buf, l:symbols, 18, 8, 3)
    call assert_equal(['class OrderService:'], l:scopes2,
        \ 'Scopes already visible on screen must not be duplicated in sticky header')

    bwipeout!
endfunction

function! Test_stickyscroll_regex_fallback_and_max_lines() abort
    call wplus#stickyscroll#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, [
        \ 'class Outer:',
        \ '    class Inner:',
        \ '        def method(self):',
        \ '            def nested():',
        \ '                pass',
        \ '                return 1',
        \ ])
    let l:buf = bufnr('%')

    " top_line=5 means lines 1..4 are scrolled off-screen; max_lines=2 keeps innermost 2
    let l:scopes = wplus#stickyscroll#collect_scopes(l:buf, 6, 5, 2)
    call assert_equal(['        def method(self):', '            def nested():'], l:scopes,
        \ 'Regex fallback should collect enclosing headers up to max_lines')

    " With max_lines=4 all 4 headers are returned outer-to-inner
    let l:all_scopes = wplus#stickyscroll#collect_scopes(l:buf, 6, 5, 4)
    call assert_equal(4, len(l:all_scopes), 'All 4 enclosing scopes should be detected')
    call assert_equal('class Outer:', l:all_scopes[0])
    bwipeout!
endfunction

function! Test_stickyscroll_toggle_and_hide_when_cursor_collides() abort
    call wplus#stickyscroll#setup()
    let l:saved_enabled = g:wplus_stickyscroll_enabled
    try
        let l:scopes = ['class A:', '    def b(self):', '        def c():']
        call assert_equal([], wplus#stickyscroll#_test_clamp_scopes(l:scopes, 10, 10),
            \ 'Sticky scroll must hide when cursor sits on top_line')
        call assert_equal(['        def c():'], wplus#stickyscroll#_test_clamp_scopes(l:scopes, 11, 10),
            \ 'Sticky scroll must clamp lines so popup never covers cursor')
        call assert_equal(l:scopes, wplus#stickyscroll#_test_clamp_scopes(l:scopes, 15, 10),
            \ 'Full scopes shown when cursor has sufficient room below top_line')

        let g:wplus_stickyscroll_enabled = 1
        WstickyScrollToggle
        call assert_equal(0, g:wplus_stickyscroll_enabled, 'Toggle must disable sticky scroll')
        WstickyScrollToggle
        call assert_equal(1, g:wplus_stickyscroll_enabled, 'Second toggle must re-enable sticky scroll')
    finally
        let g:wplus_stickyscroll_enabled = l:saved_enabled
    endtry
endfunction
