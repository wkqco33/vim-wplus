" Action catalog for the command palette. Search text is display data only.

let s:actions = [
    \ ['WfindFiles', 'finder', '파일 열기', 'Open File Find Files',
    \     '프로젝트에서 파일명 검색'],
    \ ['WfindBuffers', 'finder', '버퍼 열기', 'Open Buffer Find Buffers',
    \     '열어 둔 버퍼를 찾아 전환'],
    \ ['WgrepRx', 'grep', '프로젝트 검색', 'Search in Files Project Grep Regex 파일에서 찾기 정규식',
    \     '정규식 입력 후 파일 내용 검색'],
    \ ['WexplorerToggle', 'explorer', '탐색기 열기/닫기', 'Toggle File Explorer 파일 트리',
    \     '사이드바 파일 트리 전환'],
    \ ['WlspDefinition', 'lsp', '정의로 이동', 'Go to Definition',
    \     '커서 아래 심볼의 정의로 이동', 'textDocument/definition'],
    \ ['WlspRename', 'lsp', '이름 변경', 'Rename Symbol',
    \     '새 이름 입력 후 변경 미리보기', 'textDocument/rename'],
    \ ['WlspCodeAction', 'lsp', '빠른 수정 (Quick Fix)', 'Code Action',
    \     '현재 줄에서 적용할 수정 목록', 'textDocument/codeAction'],
    \ ['WlspProblems', 'lsp', '진단 목록', 'Problems Diagnostics Errors 오류',
    \     '전체 버퍼의 오류·경고 표시'],
    \ ['Wformat', 'format', '파일 포맷', 'Format Document Formatting',
    \     '현재 버퍼의 서식·들여쓰기 정리'],
    \ ['Wtest', 'run', '테스트 실행', 'Run Tests',
    \     '저장 후 프로젝트 테스트 실행'],
    \ ['WterminalToggle', 'terminal', '터미널 열기/닫기', 'Toggle Terminal',
    \     '내장 터미널 창 표시 전환'],
    \ ]

function! s:is_registered(action) abort
    return get(g:, 'wplus_' . a:action[1] . '_enabled', 1) && exists(':' . a:action[0]) == 2
endfunction

function! s:reason(action) abort
    return len(a:action) > 5 ? wplus#lsp#action_unavailable(a:action[5]) : ''
endfunction

function! wplus#keys#actions#entries() abort
    let l:targets = {'call wplus#format#run()': 'Wformat', 'WplusTerminalToggle': 'WterminalToggle'}
    for l:action in s:actions
        let l:targets[l:action[0]] = l:action[0]
    endfor
    let l:shortcuts = wplus#keys#action_shortcuts(l:targets)
    let l:entries = []
    for l:action in s:actions
        if !s:is_registered(l:action) | continue | endif
        let [l:name, l:module, l:label, l:aliases, l:description] = l:action[0:4]
        let l:keys = get(l:shortcuts, l:name, [])
        let l:reason = s:reason(l:action)
        call add(l:entries, {
            \ 'name': l:name, 'label': l:label, 'keys': l:keys, 'reason': l:reason,
            \ 'description': l:description,
            \ 'search': join([l:label, l:aliases, l:name, l:module] + l:keys, ' '),
            \ 'text': l:label . '  :' . l:name . ' — ' . l:description
            \     . (empty(l:reason) ? '' : '  [' . l:reason . ']'),
            \ })
    endfor
    return l:entries
endfunction

function! wplus#keys#actions#filter(entries, query) abort
    let l:query = trim(a:query)
    return empty(l:query) ? copy(a:entries) : matchfuzzy(a:entries, l:query, {'key': 'search'})
endfunction

function! wplus#keys#actions#run(name, winid, bufnr) abort
    if win_getid() != a:winid || bufnr('%') != a:bufnr
        call wplus#util#warn_msg('keys', 'Action cancelled: editing context changed')
        return
    endif
    for l:action in s:actions
        if l:action[0] !=# a:name | continue | endif
        if !s:is_registered(l:action)
            call wplus#util#warn_msg('keys', 'Action is no longer available: ' . l:action[2])
            return
        endif
        let l:reason = s:reason(l:action)
        if !empty(l:reason)
            call wplus#util#warn_msg('keys', l:reason)
            return
        endif
        execute l:action[0]
        return
    endfor
endfunction
