" Action discovery and ordering in a fresh Vim session.

function! s:actions(...) abort
    return wplus#keys#actions#filter(wplus#keys#entries('actions'), get(a:, 1, ''))
endfunction

function! s:names(entries) abort
    return map(copy(a:entries), 'v:val.name')
endfunction

function! Test_action_priority_includes_recent_files_symbols_and_git_changes() abort
    for [l:query, l:command] in [
        \ ['최근 파일', 'Whistory'], ['파일 내 심볼', 'WoutlineToggle'],
        \ ['현재 파일 변경사항', 'WdiffviewFile'], ['프로젝트 변경사항', 'WdiffviewRepo'],
        \ ]
        call assert_equal(l:command, get(get(s:actions(l:query), 0, {}), 'name', ''), l:query)
    endfor
    if executable('git')
        call assert_equal('File required', get(get(s:actions('WdiffviewRepo'), 0, {}), 'reason', ''))
    endif
endfunction

function! Test_action_priority_uses_current_line_and_cached_file_changes() abort
    let l:dir = tempname()
    let l:servers = g:wplus_lsp_servers
    call mkdir(l:dir . '/.git', 'p')
    new
    let l:buf = bufnr('%')
    try
        execute 'noautocmd file' fnameescape(l:dir . '/sample.txt')
        call setline(1, ['warning on this line', 'no diagnostics'])
        let b:wplus_lsp_diags = {1: [{'sev': 2}]}
        let b:wplus_gitgutter_hunks = [{'new_start': 1, 'new_count': 1}]
        call cursor(1, 1)
        let l:entries = s:actions()
        call assert_equal('WlspProblems', l:entries[0].name, 'Disconnected Quick Fix must not be promoted')
        call assert_equal('추천', get(l:entries[0], 'badge', ''))
        call assert_equal(1, count(s:names(l:entries), 'WlspProblems'))
        if executable('git')
            call assert_equal('WdiffviewFile', l:entries[1].name)
        endif

        call cursor(2, 1)
        let l:entries = s:actions()
        call assert_equal(executable('git') ? 'WdiffviewFile' : 'WfindFiles', l:entries[0].name)
        unlet b:wplus_gitgutter_hunks
        call assert_equal('WfindFiles', s:actions()[0].name)
        call assert_equal('WlspProblems', s:actions('진단 목록')[0].name)
        if executable('cat')
            let g:wplus_lsp_servers = {'wpluspalette': ['cat']}
            setfiletype wpluspalette
            call wplus#lsp#_test_set_caps('wpluspalette', {'codeActionProvider': v:true})
            let b:wplus_lsp_diags = {1: [{'sev': 1}]}
            call cursor(1, 1)
            call assert_equal(['WlspCodeAction', 'WlspProblems'], s:names(s:actions()[:1]))
            call wplus#lsp#_test_set_caps('wpluspalette', {'codeActionProvider': v:false})
            call assert_equal('WlspProblems', s:actions()[0].name)
        endif
    finally
        call wplus#lsp#stop_all()
        let g:wplus_lsp_servers = l:servers
        execute 'bwipeout!' l:buf
        call delete(l:dir . '/.git', 'd')
        call delete(l:dir, 'd')
    endtry
endfunction

function! Test_action_priority_remembers_three_recent_actions_without_duplicates() abort
    let l:commands = ['Wtest', 'Wformat', 'WterminalToggle', 'WfindFiles']
    for l:command in l:commands
        execute 'command! ' . l:command . ' let g:wplus_test_recent_action = 1'
    endfor
    let l:enabled = g:wplus_format_enabled
    try
        for l:command in l:commands + ['Wformat']
            call wplus#keys#actions#run(l:command, win_getid(), bufnr('%'))
        endfor
        call wplus#keys#actions#run('Wtest', win_getid(), -1)
        let l:entries = s:actions()
        let l:recent = filter(copy(l:entries), 'get(v:val, "badge", "") ==# "최근"')
        call assert_equal(['Wformat', 'WfindFiles', 'WterminalToggle'], s:names(l:recent))
        call assert_equal(1, count(s:names(l:entries), 'Wformat'))
        call assert_equal(l:recent, l:entries[:2])
        call assert_equal('Wtest', s:actions('테스트 실행')[0].name)

        let b:wplus_lsp_diags = {line('.'): [{'sev': 1}]}
        call assert_equal(['WlspProblems', 'Wformat', 'WfindFiles', 'WterminalToggle'],
            \ s:names(s:actions()[:3]))

        let g:wplus_format_enabled = 0
        call assert_equal(['WfindFiles', 'WterminalToggle'],
            \ s:names(filter(s:actions(), 'get(v:val, "badge", "") ==# "최근"')))
    finally
        unlet! b:wplus_lsp_diags
        let g:wplus_format_enabled = l:enabled
        unlet! g:wplus_test_recent_action
        call wplus#run#setup()
        call wplus#format#setup()
        call wplus#terminal#setup()
        call wplus#finder#setup()
    endtry
endfunction
