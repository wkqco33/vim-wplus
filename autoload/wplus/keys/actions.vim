" Action catalog for the command palette. Search text is display data only.

let s:actions = [
    \ ['WfindFiles', 'finder', '파일 열기', 'Open File Find Files',
    \     '프로젝트에서 파일명 검색'],
    \ ['WfindBuffers', 'finder', '버퍼 열기', 'Open Buffer Find Buffers',
    \     '열어 둔 버퍼를 찾아 전환'],
    \ ['Whistory', 'history', '최근 파일 열기', 'Open Recent Files File History',
    \     '최근에 편집한 파일을 찾아 열기'],
    \ ['WgrepRx', 'grep', '프로젝트 검색', 'Search in Files Project Grep Regex 파일에서 찾기 정규식',
    \     '정규식 입력 후 파일 내용 검색'],
    \ ['WexplorerToggle', 'explorer', '탐색기 열기/닫기', 'Toggle File Explorer 파일 트리',
    \     '사이드바 파일 트리 전환'],
    \ ['WoutlineToggle', 'outline', '파일 내 심볼', 'Find Document Symbols Outline 함수 클래스',
    \     '함수·클래스 목록을 옆에 표시'],
    \ ['WlspDefinition', 'lsp', '정의로 이동', 'Go to Definition',
    \     '커서 아래 심볼의 정의로 이동', 'textDocument/definition'],
    \ ['WlspRename', 'lsp', '이름 변경', 'Rename Symbol',
    \     '새 이름 입력 후 변경 미리보기', 'textDocument/rename'],
    \ ['WlspCodeAction', 'lsp', '빠른 수정 (Quick Fix)', 'Code Action',
    \     '현재 줄에서 적용할 수정 목록', 'textDocument/codeAction'],
    \ ['WlspProblems', 'lsp', '진단 목록', 'Problems Diagnostics Errors 오류',
    \     '전체 버퍼의 오류·경고 표시'],
    \ ['WdiffviewFile', 'diffview', '현재 파일 변경사항', 'Show File Changes Git Diff 변경 내역',
    \     '현재 파일을 Git HEAD와 비교'],
    \ ['WdiffviewRepo', 'diffview', '프로젝트 변경사항', 'Show Project Changes Repository Git Diff 변경 내역',
    \     '저장소 전체를 Git HEAD와 비교'],
    \ ['WgitStatus', 'gitstatus', 'Git 상태 / 스테이징', 'Git Status Stage Unstage Commit',
    \     '변경 파일 목록 확인, 스테이징 토글 및 AI 커밋'],
    \ ['WundoTree', 'undotree', '실행 취소 히스토리', 'Undo Tree History Restore',
    \     '현재 버퍼의 실행 취소 히스토리 탐색·복원'],
    \ ['Wformat', 'format', '파일 포맷', 'Format Document Formatting',
    \     '현재 버퍼의 서식·들여쓰기 정리'],
    \ ['Wtest', 'run', '테스트 실행', 'Run Tests',
    \     '저장 후 프로젝트 테스트 실행'],
    \ ['WterminalToggle', 'terminal', '터미널 열기/닫기', 'Toggle Terminal',
    \     '내장 터미널 창 표시 전환'],
    \ ['WplusTheme', 'theme', '테마 변경', 'Theme Colorscheme Dark Light',
    \     '내장 테마를 실시간 미리보기로 선택·적용'],
    \ ['WplusUpdateCheck', 'update', '업데이트 확인', 'Check Update Plugin Version',
    \     '원격 저장소의 vim-wplus 새 커밋 여부 확인'],
    \ ['WplusUpdate', 'update', '플러그인 업데이트', 'Update Plugin Self Update Upgrade',
    \     'vim-wplus를 최신 버전으로 업데이트 (fast-forward)'],
    \ ]
let s:recent = []

function! s:is_registered(action) abort
    return get(g:, 'wplus_' . a:action[1] . '_enabled', 1) && exists(':' . a:action[0]) == 2
endfunction

function! s:reason(action) abort
    if len(a:action) > 5
        return wplus#lsp#action_unavailable(a:action[5])
    endif
    if a:action[1] ==# 'diffview'
        if !executable('git') | return 'Git required' | endif
        let l:file = expand('%:p')
        if &buftype !=# '' || empty(l:file) | return 'File required' | endif
        if empty(wplus#util#find_git_root(fnamemodify(l:file, ':h')))
            return 'Git repository required'
        endif
    endif
    if a:action[1] ==# 'update'
        return wplus#update#action_unavailable()
    endif
    if a:action[1] ==# 'gitstatus'
        return wplus#gitstatus#action_unavailable()
    endif
    return ''
endfunction

function! s:recommended() abort
    let l:names = []
    let l:diagnostics = get(get(b:, 'wplus_lsp_diags', {}), line('.'), [])
    for l:diagnostic in l:diagnostics
        if get(l:diagnostic, 'sev', 1) <= 2
            let l:names = ['WlspCodeAction', 'WlspProblems']
            break
        endif
    endfor
    if !empty(get(b:, 'wplus_gitgutter_hunks', []))
        call add(l:names, 'WdiffviewFile')
    endif
    return l:names
endfunction

function! wplus#keys#actions#entries() abort
    let l:targets = {
        \ 'call wplus#format#run()': 'Wformat',
        \ 'WplusTerminalToggle': 'WterminalToggle',
        \ 'call wplus#diffview#open()': 'WdiffviewFile',
        \ 'call wplus#diffview#open_all()': 'WdiffviewRepo',
        \ }
    for l:action in s:actions
        let l:targets[l:action[0]] = l:action[0]
    endfor
    let l:shortcuts = wplus#keys#action_shortcuts(l:targets)
    let l:recommended = s:recommended()
    let l:priorities = l:recommended + s:recent
    let l:entries = []
    for l:action in s:actions
        if !s:is_registered(l:action) | continue | endif
        let [l:name, l:module, l:label, l:aliases, l:description] = l:action[0:4]
        let l:keys = get(l:shortcuts, l:name, [])
        let l:reason = s:reason(l:action)
        let l:priority = empty(l:reason) ? index(l:priorities, l:name) : -1
        let l:badge = l:priority < 0 ? '' : l:priority < len(l:recommended) ? '추천' : '최근'
        call add(l:entries, {
            \ 'name': l:name, 'label': l:label, 'keys': l:keys, 'reason': l:reason,
            \ 'description': l:description, 'badge': l:badge,
            \ 'priority': l:priority < 0 ? len(l:priorities) : l:priority,
            \ 'search': join([l:label, l:aliases, l:name, l:module] + l:keys, ' '),
            \ 'text': l:label . '  :' . l:name . ' — ' . l:description
            \     . (empty(l:reason) ? '' : '  [' . l:reason . ']'),
            \ })
    endfor
    return l:entries
endfunction

function! wplus#keys#actions#filter(entries, query) abort
    let l:query = trim(a:query)
    if empty(l:query)
        return sort(copy(a:entries), {a, b -> a.priority - b.priority})
    endif
    return matchfuzzy(a:entries, l:query, {'key': 'search'})
endfunction

function! s:find_action(name) abort
    for l:action in s:actions
        if l:action[0] ==# a:name | return l:action | endif
    endfor
    return []
endfunction

function! s:unavailable(action) abort
    if empty(a:action) || !s:is_registered(a:action)
        return 'Action is no longer available'
    endif
    return s:reason(a:action)
endfunction

function! wplus#keys#actions#unavailable(name) abort
    return s:unavailable(s:find_action(a:name))
endfunction

function! wplus#keys#actions#run(name, winid, bufnr) abort
    if win_getid() != a:winid || bufnr('%') != a:bufnr
        call wplus#util#warn_msg('keys', 'Action cancelled: editing context changed')
        return
    endif
    let l:action = s:find_action(a:name)
    if empty(l:action) | return | endif
    let l:reason = s:unavailable(l:action)
    if !empty(l:reason)
        call wplus#util#warn_msg('keys', l:reason)
        return
    endif
    execute l:action[0]
    call filter(s:recent, 'v:val !=# a:name')
    call insert(s:recent, a:name)
    let s:recent = s:recent[:2]
endfunction
