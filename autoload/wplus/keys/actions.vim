" Action catalog for the command palette. Search text is display data only.

let s:actions = [
    \ ['WfindFiles', 'finder', '파일 열기', 'Open File Find Files'],
    \ ['WfindBuffers', 'finder', '버퍼 열기', 'Open Buffer Find Buffers'],
    \ ['WgrepRx', 'grep', '프로젝트 검색', 'Search in Files Project Grep Regex 파일에서 찾기 정규식'],
    \ ['WexplorerToggle', 'explorer', '탐색기 열기/닫기', 'Toggle File Explorer 파일 트리'],
    \ ['WlspDefinition', 'lsp', '정의로 이동', 'Go to Definition', 'textDocument/definition'],
    \ ['WlspRename', 'lsp', '이름 변경', 'Rename Symbol', 'textDocument/rename'],
    \ ['WlspCodeAction', 'lsp', '빠른 수정 (Quick Fix)', 'Code Action', 'textDocument/codeAction'],
    \ ['WlspProblems', 'lsp', '진단 목록', 'Problems Diagnostics Errors 오류'],
    \ ['Wformat', 'format', '파일 포맷', 'Format Document Formatting'],
    \ ['Wtest', 'run', '테스트 실행', 'Run Tests'],
    \ ['WterminalToggle', 'terminal', '터미널 열기/닫기', 'Toggle Terminal'],
    \ ]

function! s:is_registered(action) abort
    return get(g:, 'wplus_' . a:action[1] . '_enabled', 1) && exists(':' . a:action[0]) == 2
endfunction

function! s:reason(action) abort
    return len(a:action) > 4 ? wplus#lsp#action_unavailable(a:action[4]) : ''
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
        let [l:name, l:module, l:label, l:aliases] = l:action[0:3]
        let l:keys = get(l:shortcuts, l:name, [])
        let l:reason = s:reason(l:action)
        call add(l:entries, {
            \ 'name': l:name, 'label': l:label, 'keys': l:keys, 'reason': l:reason,
            \ 'search': join([l:label, l:aliases, l:name, l:module] + l:keys, ' '),
            \ 'text': l:label . '  :' . l:name . (empty(l:reason) ? '' : '  [' . l:reason . ']'),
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
