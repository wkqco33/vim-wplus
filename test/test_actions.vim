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
