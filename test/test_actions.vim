" Command discovery and execution through the shared popup.

function! s:find(query) abort
    return wplus#keys#actions#filter(wplus#keys#entries('actions'), a:query)
endfunction

function! s:popup_text(id) abort
    return join(getbufline(winbufnr(a:id), 1, '$'), "\n")
endfunction

function! Test_actions_searches_labels_aliases_and_commands() abort
    for l:query in ['이름 변경', 'Rename Symbol', 'WlspRename']
        let l:matches = s:find(l:query)
        call assert_equal('WlspRename', get(get(l:matches, 0, {}), 'name', ''), l:query)
    endfor
    call assert_equal('WfindFiles', s:find('')[0].name)
    call assert_equal('Wformat', s:find('포맷')[0].name)
    call assert_equal([], s:find('|q!'))
endfunction

function! Test_actions_hides_disabled_modules_and_explains_unavailable_lsp() abort
    let l:enabled = g:wplus_finder_enabled
    try
        let g:wplus_finder_enabled = 0
        call assert_equal([], s:find('WfindFiles'))
        call assert_equal('LSP connection required', s:find('WlspRename')[0].reason)
    finally
        let g:wplus_finder_enabled = l:enabled
    endtry
endfunction

function! Test_actions_reports_effective_normal_mappings() abort
    new
    let l:buf = bufnr('%')
    try
        nnoremap <buffer> <leader>ff <Nop>
        nnoremap <buffer> <F9> <Cmd>WfindFiles<CR>
        nnoremap <buffer> <F8> :WfindFiles<CR>:Wtest<CR>
        inoremap <buffer> <F10> <Cmd>WfindFiles<CR>
        call assert_equal(['<F9>'], s:find('WfindFiles')[0].keys)
        call assert_true(index(s:find('Wformat')[0].keys, '<leader>i') >= 0)
    finally
        execute 'bwipeout!' l:buf
    endtry
endfunction

function! Test_actions_popup_accepts_q_and_cancels_in_place() abort
    if !has('popupwin') | return | endif
    let l:win = win_getid()
    let l:pos = getcurpos()
    try
        execute 'WplusActions'
        let l:popup = popup_list()[0]
        for l:key in split('quick fix', '\zs')
            call wplus#keys#ui#filter(l:popup, l:key)
        endfor
        call assert_match('query: quick fix', s:popup_text(l:popup))
        call assert_match('Quick Fix', s:popup_text(l:popup))
        call wplus#keys#ui#filter(l:popup, "\<CR>")
        call assert_false(empty(popup_getpos(l:popup)), 'Unavailable action should stay visible')
        call assert_match('LSP connection required', s:popup_text(l:popup))
        call wplus#keys#ui#filter(l:popup, "\<Esc>")
        call assert_equal([], popup_list())
        call assert_equal(l:win, win_getid())
        call assert_equal(l:pos, getcurpos())
    finally
        call wplus#keys#close()
    endtry
endfunction

function! Test_actions_popup_dismisses_symbol_hover() abort
    if !has('popupwin') | return | endif
    call wplus#lsp#_test_show_hover({'contents': 'Symbol documentation'}, 0)
    let l:hover = wplus#lsp#_test_hover_winid()
    try
        call assert_false(empty(popup_getpos(l:hover)), 'Symbol hover should be open')
        WplusActions
        call assert_equal({}, popup_getpos(l:hover), 'Opening actions should close the hover')
        let l:popups = popup_list()
        call assert_equal(1, len(l:popups), 'Only the action popup should be open')
        call assert_match('Actions', s:popup_text(l:popups[0]))
    finally
        call wplus#keys#close()
        call popup_close(l:hover)
    endtry
endfunction

function! Test_actions_popup_describes_the_current_selection_in_korean() abort
    if !has('popupwin') | return | endif
    let l:columns = &columns
    let l:lines = &lines
    try
        set columns=40 lines=15
        WplusActions
        let l:popup = popup_list()[0]
        call assert_match('프로젝트에서 파일명 검색', s:popup_text(l:popup))
        call wplus#keys#ui#filter(l:popup, "\<Down>")
        call assert_match('열어 둔 버퍼를 찾아 전환', s:popup_text(l:popup))
        call assert_notmatch('프로젝트에서 파일명 검색', s:popup_text(l:popup))

        WplusActions 프로젝트 검색
        let l:popup = popup_list()[0]
        call assert_match('정규식 입력 후 파일 내용 검색', s:popup_text(l:popup))
        call assert_match('Enter run', s:popup_text(l:popup))
        call wplus#keys#ui#filter(l:popup, "\<Tab>")
        call assert_notmatch('정규식 입력 후 파일 내용 검색', s:popup_text(l:popup))
    finally
        call wplus#keys#close()
        let &columns = l:columns
        let &lines = l:lines
    endtry
endfunction

function! Test_actions_tab_preserves_reference_and_query_is_data() abort
    if !has('popupwin') | return | endif
    unlet! g:wplus_test_action_query
    try
        WplusActions | let g:wplus_test_action_query = 1
        let l:popup = popup_list()[0]
        call assert_false(exists('g:wplus_test_action_query'))
        call wplus#keys#ui#filter(l:popup, "\<CR>")
        call assert_false(empty(popup_getpos(l:popup)), 'Empty selection should stay open')
        call wplus#keys#ui#filter(l:popup, "\<Tab>")
        call assert_match('Keys ', s:popup_text(l:popup))
        call wplus#keys#ui#filter(l:popup, "\<Tab>")
        call assert_match('Commands ', s:popup_text(l:popup))
        call wplus#keys#ui#filter(l:popup, 'q')
        call assert_equal([], popup_list())
    finally
        call wplus#keys#close()
        unlet! g:wplus_test_action_query
    endtry
endfunction

function! Test_actions_shows_priority_badges_only_when_browsing() abort
    if !has('popupwin') | return | endif
    new
    let l:buf = bufnr('%')
    try
        let b:wplus_lsp_diags = {1: [{'sev': 1}]}
        WplusActions
        let l:popup = popup_list()[0]
        call assert_match('\m> 진단 목록.\{-}추천', s:popup_text(l:popup))
        WplusActions 진단 목록
        let l:popup = popup_list()[0]
        call assert_match('> 진단 목록', s:popup_text(l:popup))
        call assert_notmatch('추천', s:popup_text(l:popup))
    finally
        call wplus#keys#close()
        execute 'bwipeout!' l:buf
    endtry
endfunction

function! Test_actions_statusline_shows_only_a_valid_entry_point() abort
    let l:leader = g:mapleader
    let l:enabled = g:wplus_keys_enabled
    try
        call assert_match('<Space>? Actions', wplus#statusline#active())
        let g:mapleader = '\'
        call assert_match(':WplusActions Actions', wplus#statusline#active())
        let g:wplus_keys_enabled = 0
        call assert_notmatch(' Actions ', wplus#statusline#active())
    finally
        let g:mapleader = l:leader
        let g:wplus_keys_enabled = l:enabled
    endtry
endfunction

function! Test_actions_executes_only_the_selected_command_in_the_source_window() abort
    if !has('popupwin') | return | endif
    command! Wtest let g:wplus_test_action_dispatch = [win_getid(), bufnr('%'), getcurpos()]
    let l:context = [win_getid(), bufnr('%'), getcurpos()]
    try
        execute 'WplusActions 테스트 실행'
        call wplus#keys#ui#filter(popup_list()[0], "\<CR>")
        call feedkeys('', 'x')
        call assert_equal(l:context, get(g:, 'wplus_test_action_dispatch', []))
        call assert_equal([], popup_list())

        unlet! g:wplus_test_action_dispatch
        execute 'WplusActions Wtest'
        let l:popup = popup_list()[0]
        new
        let l:other = bufnr('%')
        try
            call wplus#keys#ui#filter(l:popup, "\<CR>")
            call feedkeys('', 'x')
            call assert_false(exists('g:wplus_test_action_dispatch'))
        finally
            execute 'bwipeout!' l:other
        endtry
    finally
        call wplus#keys#close()
        unlet! g:wplus_test_action_dispatch
        call wplus#run#setup()
    endtry
endfunction

function! Test_actions_popup_rechecks_lsp_readiness_on_enter() abort
    if !has('popupwin') || !executable('cat') | return | endif
    let l:servers = g:wplus_lsp_servers
    new
    let l:buf = bufnr('%')
    command! WlspCodeAction let g:wplus_test_live_action_dispatch = bufnr('%')
    try
        let g:wplus_lsp_servers = {'wpluspalettelive': ['cat']}
        execute 'noautocmd file' fnameescape(tempname())
        setfiletype wpluspalettelive
        WplusActions WlspCodeAction
        let l:popup = popup_list()[0]
        call assert_match('LSP server is starting', s:popup_text(l:popup))

        call wplus#lsp#_test_set_caps('wpluspalettelive', {'codeActionProvider': v:false})
        call wplus#keys#ui#filter(l:popup, "\<CR>")
        call assert_equal([l:popup], popup_list())
        call assert_match('LSP action unsupported', s:popup_text(l:popup))
        call assert_false(exists('g:wplus_test_live_action_dispatch'))

        call wplus#lsp#_test_set_caps('wpluspalettelive', {'codeActionProvider': v:true})
        call wplus#keys#ui#filter(l:popup, "\<CR>")
        call feedkeys('', 'x')
        call assert_equal(l:buf, get(g:, 'wplus_test_live_action_dispatch', -1))
        call assert_equal([], popup_list())
    finally
        call wplus#keys#close()
        call wplus#lsp#stop_all()
        let g:wplus_lsp_servers = l:servers
        command! WlspCodeAction call wplus#lsp#code_action()
        unlet! g:wplus_test_live_action_dispatch
        execute 'bwipeout!' l:buf
    endtry
endfunction

function! Test_actions_popup_resize_keeps_selection_description_and_hint_visible() abort
    if !has('popupwin') | return | endif
    let l:columns = &columns
    let l:lines = &lines
    try
        set columns=100 lines=40
        WplusActions
        let l:popup = popup_list()[0]
        for l:index in range(8)
            call wplus#keys#ui#filter(l:popup, "\<Down>")
        endfor
        let l:before = getbufline(winbufnr(l:popup), 1, '$')
        let l:description = l:before[-2]

        set columns=40 lines=12
        doautocmd VimResized
        redraw!
        let l:after = getbufline(winbufnr(l:popup), 1, '$')
        let l:pos = popup_getpos(l:popup)
        call assert_equal([l:popup], popup_list())
        call assert_true(len(l:after) < len(l:before), 'The result list should shrink')
        call assert_true(len(l:after) <= l:pos.core_height, 'All content should fit the popup')
        call assert_equal(l:before[0], l:after[0])
        call assert_equal(strcharpart(l:description, 0, 10), strcharpart(l:after[-2], 0, 10))
        call assert_match('Enter run', l:after[-1])

        call wplus#keys#ui#filter(l:popup, "\<Esc>")
        doautocmd VimResized
        call assert_equal([], popup_list())
    finally
        call wplus#keys#close()
        let &columns = l:columns
        let &lines = l:lines
    endtry
endfunction

function! Test_actions_popup_switches_groups_with_left_and_right_arrows() abort
    if !has('popupwin') | return | endif
    let l:columns = &columns
    let l:lines = &lines
    try
        set columns=100 lines=30
        WplusActions
        let l:popup = popup_list()[0]
        call assert_match('\[전체\]', s:popup_text(l:popup))
        call assert_match('←→ group', s:popup_text(l:popup))

        " Move right to nav (탐색), then edit (편집), then git (Git)
        call wplus#keys#ui#filter(l:popup, "\<Right>")
        call assert_match('\[탐색\]', s:popup_text(l:popup))
        call assert_match('Harpoon', s:popup_text(l:popup))

        call wplus#keys#ui#filter(l:popup, "\<Right>")
        call assert_match('\[편집\]', s:popup_text(l:popup))
        call assert_match('파일 포맷', s:popup_text(l:popup))

        call wplus#keys#ui#filter(l:popup, "\<Right>")
        call assert_match('\[Git\]', s:popup_text(l:popup))
        call assert_match('Git Blame', s:popup_text(l:popup))

        " Tab to Keys preserves the active group filter
        call wplus#keys#ui#filter(l:popup, "\<Tab>")
        call assert_match('Keys ', s:popup_text(l:popup))
        call assert_match('\[Git\]', s:popup_text(l:popup))

        " Left wraps back from first group (전체) to last group
        call wplus#keys#ui#filter(l:popup, "\<Tab>")
        call wplus#keys#ui#filter(l:popup, "\<Tab>")
        call wplus#keys#ui#filter(l:popup, "\<Tab>")
        call assert_match('Actions ', s:popup_text(l:popup))
        call wplus#keys#ui#filter(l:popup, "\<Left>")
        call wplus#keys#ui#filter(l:popup, "\<Left>")
        call wplus#keys#ui#filter(l:popup, "\<Left>")
        call assert_match('\[전체\]', s:popup_text(l:popup))
        call wplus#keys#ui#filter(l:popup, "\<Left>")
        call assert_match('\[도구\]', s:popup_text(l:popup))
        call assert_match('플러그인 상태 점검', s:popup_text(l:popup))

        " Narrow terminal still keeps active group visible
        set columns=40 lines=15
        doautocmd VimResized
        redraw!
        call assert_match('\[도구\]', s:popup_text(l:popup))
    finally
        call wplus#keys#close()
        let &columns = l:columns
        let &lines = l:lines
    endtry
endfunction

function! Test_actions_and_keys_include_new_vscode_features() abort
    let l:actions = wplus#keys#entries('actions')
    let l:commands = wplus#keys#entries('commands')
    let l:modules = wplus#keys#entries('modules')

    for [l:cmd, l:group, l:key] in [
        \ ['WaiChat', 'ai', ''],
        \ ['WaiChatToggle', 'ai', '<leader>at'],
        \ ['WaiChatClear', 'ai', ''],
        \ ['WstickyScrollToggle', 'ui', ''],
        \ ['WgrepReplace', 'edit', '<leader>xR'],
        \ ['WtestNearest', 'run', '<leader>rT'],
        \ ['WtestNearestClear', 'run', ''],
        \ ]
        let l:hit = filter(copy(l:actions), 'v:val.name ==# l:cmd')
        call assert_equal(1, len(l:hit), l:cmd . ' must be registered in <leader>? Actions')
        call assert_equal(l:group, l:hit[0].group, l:cmd . ' group mismatch in <leader>?')
        if !empty(l:key)
            call assert_true(index(l:hit[0].keys, l:key) >= 0, l:cmd . ' should advertise ' . l:key)
        endif
        call assert_equal(1, len(filter(copy(l:commands), 'v:val.name ==# l:cmd')),
            \ l:cmd . ' must appear in :WplusCommands')
    endfor

    call assert_equal('ui', wplus#keys#module_group('stickyscroll'))
    call assert_equal('edit', wplus#keys#module_group('replace'))
    call assert_equal(1, len(filter(copy(l:modules), 'v:val.name ==# "stickyscroll"')))
    call assert_equal(1, len(filter(copy(l:modules), 'v:val.name ==# "replace"')))
endfunction
