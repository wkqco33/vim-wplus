" test/test_wave1_ide.vim — Tests for Feature Wave 1 IDE enhancements

function! Test_finder_two_pane_preview_and_narrow_fallback() abort
    if !has('popupwin') | return | endif
    let l:saved_cols = &columns
    let l:saved_lines = &lines
    let l:dir = tempname()
    call mkdir(l:dir, 'p')
    let l:sample = l:dir . '/demo.py'
    call writefile([
        \ '# header',
        \ 'def helper():',
        \ '    return 1',
        \ 'def target_func():',
        \ '    return 42',
        \ ], l:sample)

    try
        " Wide terminal enables 2-pane preview
        set columns=120 lines=35
        let l:items = [{'text': 'target_func  demo.py:4', 'file': l:sample, 'lnum': 4, 'col': 5}]
        call wplus#finder#open(l:items, 'edit', 'Wave1 Preview', {'preview': 1})
        let l:st = wplus#finder#_test_state()
        call assert_true(l:st.winid > 0, 'List popup should open')
        call assert_true(l:st.preview_winid > 0, 'Preview popup should open on wide terminal')
        let l:prev_text = join(getbufline(winbufnr(l:st.preview_winid), 1, '$'), "\n")
        call assert_match('def target_func():', l:prev_text, 'Preview should render file contents')

        " Toggle preview with Ctrl-o
        call wplus#finder#filter(l:st.winid, "\<C-o>")
        let l:st2 = wplus#finder#_test_state()
        call assert_equal(-1, l:st2.preview_winid, 'Ctrl-o must close preview popup')

        " Toggle back on
        call wplus#finder#filter(l:st2.winid, "\<C-o>")
        let l:st3 = wplus#finder#_test_state()
        call assert_true(l:st3.preview_winid > 0, 'Second Ctrl-o must reopen preview popup')

        " Close both popups on Esc
        call wplus#finder#filter(l:st3.winid, "\<Esc>")
        call assert_equal([], popup_list(), 'Esc must close both list and preview popups')

        " Narrow terminal collapses to 1-pane automatically
        set columns=70 lines=24
        call wplus#finder#open(l:items, 'edit', 'Narrow', {'preview': 1})
        let l:st_narrow = wplus#finder#_test_state()
        call assert_equal(1, len(popup_list()), 'Narrow terminal must use single popup pane')
        call assert_equal(-1, l:st_narrow.preview_winid)
        call wplus#finder#filter(l:st_narrow.winid, "\<Esc>")
    finally
        silent! call popup_clear()
        let &columns = l:saved_cols
        let &lines = l:saved_lines
        call delete(l:dir, 'rf')
    endtry
endfunction

function! Test_grep_live_parse_line_and_command() abort
    call wplus#grep#setup()
    call assert_equal(2, exists(':WgrepLive'), ':WgrepLive command should exist')

    let l:parsed = wplus#grep#_test_parse_line('src/main.go:12:4:    fmt.Println("hi")')
    call assert_equal('src/main.go', l:parsed.file)
    call assert_equal(12, l:parsed.lnum)
    call assert_equal(4, l:parsed.col)
    call assert_match('src/main\.go:12:4:', l:parsed.text)

    let l:parsed2 = wplus#grep#_test_parse_line('notes/todo.txt:7:plain line')
    call assert_equal('notes/todo.txt', l:parsed2.file)
    call assert_equal(7, l:parsed2.lnum)
    call assert_equal(1, l:parsed2.col)
endfunction

function! Test_lsp_doc_symbols_flatten_and_breadcrumbs() abort
    call wplus#lsp#setup()
    let l:file = tempname() . '.py'
    call writefile(['class MyClass:', '    def my_method(self):', '        pass', '', 'def top_fn():', '    pass'], l:file)

    try
        execute 'edit' fnameescape(l:file)
        let l:buf = bufnr('%')
        let l:syms = [
            \ {
            \   'name': 'MyClass',
            \   'kind': 5,
            \   'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 2, 'character': 12}},
            \   'selectionRange': {'start': {'line': 0, 'character': 6}, 'end': {'line': 0, 'character': 13}},
            \   'children': [
            \     {
            \       'name': 'my_method',
            \       'kind': 6,
            \       'range': {'start': {'line': 1, 'character': 4}, 'end': {'line': 2, 'character': 12}},
            \       'selectionRange': {'start': {'line': 1, 'character': 8}, 'end': {'line': 1, 'character': 17}},
            \     }
            \   ]
            \ },
            \ {
            \   'name': 'top_fn',
            \   'kind': 12,
            \   'range': {'start': {'line': 4, 'character': 0}, 'end': {'line': 5, 'character': 8}},
            \   'selectionRange': {'start': {'line': 4, 'character': 4}, 'end': {'line': 4, 'character': 10}},
            \ },
            \ ]

        let l:flat = wplus#lsp#_test_flatten_doc_symbols(l:syms, l:file)
        call assert_equal(3, len(l:flat))
        call assert_match('MyClass\.my_method', l:flat[1].text)
        call assert_equal(2, l:flat[1].lnum)

        call wplus#lsp#_test_set_symbols(l:buf, l:syms)
        call assert_equal('MyClass', wplus#lsp#breadcrumb(l:buf, 1))
        call assert_equal('MyClass › my_method', wplus#lsp#breadcrumb(l:buf, 3))
        call assert_equal('', wplus#lsp#breadcrumb(l:buf, 4))
        call assert_equal('top_fn', wplus#lsp#breadcrumb(l:buf, 5))

        call assert_equal(2, exists(':WlspDocSymbols'))
        call assert_match('WlspDocSymbols', maparg(g:mapleader . 'ls', 'n'))
    finally
        bwipeout!
        call delete(l:file)
    endtry
endfunction

function! Test_lsp_virtual_diagnostics_render_and_toggle() abort
    if !has('textprop') | return | endif
    call wplus#lsp#setup()
    let l:saved_virt = get(g:, 'wplus_lsp_virtual_diag', 1)
    let g:wplus_lsp_virtual_diag = 1

    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile
    call setline(1, ['let x = 1', 'let y = 2'])
    let l:buf = bufnr('%')

    try
        let l:diags = {
            \ '1': [
            \   {'sev': 2, 'msg': 'minor warning', 'col': 1},
            \   {'sev': 1, 'msg': 'fatal error here', 'col': 1},
            \ ],
            \ }
        call wplus#lsp#_test_render_virtual_diags(l:buf, l:diags)
        let l:props = prop_list(1, {'bufnr': l:buf})
        let l:virts = filter(copy(l:props), 'v:val.type ==# "WplusLspVirtErr"')
        call assert_equal(1, len(l:virts), 'Highest severity diagnostic should render once per line')

        " Toggle off via :WlspVirtualDiag
        let b:wplus_lsp_diags = {'1': [{'sev': 1, 'msg': 'fatal error here', 'col': 1}]}
        WlspVirtualDiag
        call assert_equal(0, g:wplus_lsp_virtual_diag)
        let l:after = filter(prop_list(1, {'bufnr': l:buf}), 'v:val.type =~# "^WplusLspVirt"')
        call assert_equal(0, len(l:after), 'Toggling virtual diags off must clear props')
    finally
        let g:wplus_lsp_virtual_diag = l:saved_virt
        bwipeout!
    endtry
endfunction

function! Test_lsp_hover_merges_diagnostics_and_focuses_on_second_call() abort
    if !has('popupwin') | return | endif
    call wplus#lsp#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile
    call setline(1, ['foo()', 'bar()'])
    let b:wplus_lsp_diags = {1: [{'sev': 1, 'msg': 'undefined foo', 'col': 1}]}

    try
        call wplus#lsp#_test_show_hover({'contents': 'func foo() int'}, 0)
        let l:winid = wplus#lsp#_test_hover_winid()
        call assert_true(l:winid > 0, 'Hover popup should open')
        let l:text = join(getbufline(winbufnr(l:winid), 1, '$'), "\n")
        call assert_match('\[Error\] undefined foo', l:text)
        call assert_match('func foo() int', l:text)

        " Second manual hover focuses popup for scrolling instead of closing/re-requesting
        call wplus#lsp#hover()
        let l:focused_id = wplus#lsp#_test_hover_winid()
        call assert_true(l:focused_id > 0, 'Focused hover popup should be open')
        call assert_match('Hover', get(popup_getoptions(l:focused_id), 'title', ''))

        call wplus#lsp#_hover_filter(l:focused_id, 'q')
        call assert_equal(-1, wplus#lsp#_test_hover_winid(), 'q in focused hover must close it')
    finally
        silent! call popup_clear()
        bwipeout!
    endtry
endfunction

function! Test_lsp_info_and_restart_commands_exist() abort
    call wplus#lsp#setup()
    call assert_equal(2, exists(':WlspInfo'))
    call assert_equal(2, exists(':WlspRestart'))

    enew!
    setlocal buftype= bufhidden=wipe noswapfile filetype=python
    call setline(1, ['modified line'])
    let l:orig = bufnr('%')

    WlspInfo
    let l:ibuf = bufnr('__WplusLspInfo__')
    call assert_true(l:ibuf != -1 && l:ibuf != l:orig, ':WlspInfo should open in a new window when modified')
    let l:content = join(getbufline(l:ibuf, 1, '$'), "\n")
    call assert_match('Filetype:', l:content)
    call assert_match('Active Servers', l:content)

    silent! execute 'bwipeout!' l:ibuf
    silent! execute 'bwipeout!' l:orig
endfunction
