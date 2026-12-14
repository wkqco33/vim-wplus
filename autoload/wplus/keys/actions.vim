" Action catalog for the command palette. Search text is display data only.

let s:actions = [
    \ ['WfindFiles', 'finder', '파일 열기', 'Open File Find Files',
    \     '프로젝트에서 파일명 검색'],
    \ ['WfindBuffers', 'finder', '버퍼 열기', 'Open Buffer Find Buffers',
    \     '열어 둔 버퍼를 찾아 전환'],
    \ ['Whistory', 'history', '최근 파일 열기', 'Open Recent Files File History',
    \     '최근에 편집한 파일을 찾아 열기'],
    \ ['WhistoryProject', 'history', '프로젝트 최근 파일', 'Project Recent Files History',
    \     '현재 프로젝트에서 최근에 편집한 파일 열기'],
    \ ['WgrepRx', 'grep', '프로젝트 검색', 'Search in Files Project Grep Regex 파일에서 찾기 정규식',
    \     '정규식 입력 후 파일 내용 검색'],
    \ ['WgrepWord', 'grep', '커서 단어 프로젝트 검색', 'Grep Word Under Cursor Search Project',
    \     '커서 아래 단어를 프로젝트 전체에서 검색'],
    \ ['WgrepLive', 'grep', '라이브 검색 팝업 (미리보기)', 'Live Grep Preview Popup',
    \     '검색 결과를 미리보기 팝업으로 즉시 탐색'],
    \ ['WgrepReplace', 'replace', '프로젝트 검색·치환 (Diff 미리보기)', 'Project Search Replace Diff Preview',
    \     '검색어·치환어 Diff를 미리보고 선택 항목만 적용'],
    \ ['WexplorerToggle', 'explorer', '탐색기 열기/닫기', 'Toggle File Explorer 파일 트리',
    \     '사이드바 파일 트리 전환'],
    \ ['WexplorerFind', 'explorer', '현재 파일 탐색기에서 찾기', 'Reveal File in Explorer',
    \     '파일 트리에서 현재 버퍼 위치로 이동'],
    \ ['WoutlineToggle', 'outline', '파일 내 심볼', 'Find Document Symbols Outline 함수 클래스',
    \     '함수·클래스 목록을 옆에 표시'],
    \ ['WharpoonAdd', 'harpoon', 'Harpoon 슬롯에 추가', 'Harpoon Add Slot Pin File',
    \     '자주 쓰는 현재 파일을 빠른 이동 슬롯에 등록'],
    \ ['WharpoonList', 'harpoon', 'Harpoon 슬롯 목록', 'Harpoon List Slots Jump',
    \     '등록된 Harpoon 파일 목록 열기 및 이동'],
    \ ['WharpoonRemove', 'harpoon', 'Harpoon 슬롯에서 제거', 'Harpoon Remove Slot Unpin',
    \     '현재 파일을 Harpoon 슬롯에서 삭제'],
    \ ['A', 'altfile', '대응 파일 전환', 'Alternate File Header Source Test',
    \     '소스 파일과 헤더/테스트 파일 간 이동'],
    \ ['WlspDefinition', 'lsp', '정의로 이동', 'Go to Definition',
    \     '커서 아래 심볼의 정의로 이동', 'textDocument/definition'],
    \ ['WlspTypeDefinition', 'lsp', '타입 정의로 이동', 'Go to Type Definition',
    \     '심볼의 타입 정의 위치로 이동', 'textDocument/typeDefinition'],
    \ ['WlspImplementation', 'lsp', '구현으로 이동', 'Go to Implementation',
    \     '인터페이스·추상 메서드의 구현체로 이동', 'textDocument/implementation'],
    \ ['WlspReferences', 'lsp', '참조 찾기', 'Find References',
    \     '심볼이 사용된 모든 위치 목록 표시', 'textDocument/references'],
    \ ['WlspHover', 'lsp', '심볼 정보 보기 (Hover)', 'Hover Documentation Type Info',
    \     '커서 아래 심볼의 타입·문서 팝업 표시', 'textDocument/hover'],
    \ ['WlspRename', 'lsp', '이름 변경', 'Rename Symbol',
    \     '새 이름 입력 후 변경 미리보기', 'textDocument/rename'],
    \ ['WlspCodeAction', 'lsp', '빠른 수정 (Quick Fix)', 'Code Action',
    \     '현재 줄에서 적용할 수정 목록', 'textDocument/codeAction'],
    \ ['WlspOrganizeImports', 'lsp', 'Import 정리', 'Organize Imports Sort',
    \     '미사용 import 제거 및 정렬', 'textDocument/codeAction'],
    \ ['WlspProblems', 'lsp', '진단 목록', 'Problems Diagnostics Errors 오류',
    \     '전체 버퍼의 오류·경고 표시'],
    \ ['WlspDiagPopup', 'lsp', '현재 줄 진단 상세', 'Diagnostic Popup Line Error',
    \     '현재 줄의 오류·경고 메시지 팝업 표시'],
    \ ['WlspInlayHints', 'lsp', 'Inlay Hints 토글', 'Toggle Inlay Hints Type Hints',
    \     '타입·매개변수 인라인 힌트 표시 전환'],
    \ ['WlspDocSymbols', 'lsp', '문서 심볼 퍼지 점프', 'Document Symbols Fuzzy Jump',
    \     '현재 파일의 함수·클래스 심볼을 미리보기 팝업으로 점프', 'textDocument/documentSymbol'],
    \ ['WlspSymbols', 'lsp', '워크스페이스 심볼 검색', 'Workspace Symbols Project',
    \     '프로젝트 전체 심볼 검색', 'workspace/symbol'],
    \ ['WlspVirtualDiag', 'lsp', '인라인 진단 가상 텍스트 토글', 'Toggle Virtual Diagnostics Inline',
    \     '줄 끝 인라인 오류·경고 가상 텍스트 표시 전환'],
    \ ['WlspInfo', 'lsp', 'LSP 서버 정보 보기', 'LSP Info Server Status Capabilities',
    \     '현재 버퍼 및 활성 LSP 서버 상태·기능 확인'],
    \ ['WlspRestart', 'lsp', 'LSP 서버 재시작', 'Restart LSP Server Reload',
    \     '현재 파일타입의 LSP 서버 중지 후 재시작'],
    \ ['WdiffviewFile', 'diffview', '현재 파일 변경사항', 'Show File Changes Git Diff 변경 내역',
    \     '현재 파일을 Git HEAD와 비교'],
    \ ['WdiffviewRepo', 'diffview', '프로젝트 변경사항', 'Show Project Changes Repository Git Diff 변경 내역',
    \     '저장소 전체를 Git HEAD와 비교'],
    \ ['WdiffviewStaged', 'diffview', '스테이징된 변경사항', 'Show Staged Changes Git Diff',
    \     'git add 된 staged 변경사항만 비교'],
    \ ['WgitStatus', 'gitstatus', 'Git 상태 / 스테이징', 'Git Status Stage Unstage Commit',
    \     '변경 파일 목록 확인, 스테이징 토글 및 AI 커밋'],
    \ ['WgitBranch', 'gitstatus', 'Git 브랜치 전환/생성', 'Git Branch Switch Checkout Create',
    \     '브랜치 목록에서 전환하거나 새 브랜치 생성'],
    \ ['WgitLog', 'gitstatus', 'Git 커밋 로그 보기', 'Git Log History Commits Diff',
    \     '최근 커밋 이력을 탐색하고 커밋 Diff 열기'],
    \ ['BlamerToggle', 'blame', 'Git Blame 토글', 'Toggle Git Blame Author',
    \     '현재 줄의 커밋 작성자·날짜 인라인 표시 전환'],
    \ ['WplusGitStageHunk', 'gitgutter', '현재 Hunk 스테이징', 'Stage Git Hunk',
    \     '커서 위치의 변경 블록을 git stage'],
    \ ['WplusGitRevertHunk', 'gitgutter', '현재 Hunk 되돌리기', 'Revert Git Hunk Undo',
    \     '커서 위치의 변경 블록을 HEAD로 복원'],
    \ ['WconflictNext', 'conflict', '다음 충돌로 이동', 'Next Merge Conflict',
    \     '다음 Git 병합 충돌 마커로 이동'],
    \ ['WconflictOurs', 'conflict', '충돌: Ours 선택', 'Resolve Conflict Ours',
    \     '현재 병합 충돌에서 내 변경사항(ours) 채택'],
    \ ['WconflictTheirs', 'conflict', '충돌: Theirs 선택', 'Resolve Conflict Theirs',
    \     '현재 병합 충돌에서 상대 변경사항(theirs) 채택'],
    \ ['WundoTree', 'undotree', '실행 취소 히스토리', 'Undo Tree History Restore',
    \     '현재 버퍼의 실행 취소 히스토리 탐색·복원'],
    \ ['Wformat', 'format', '파일 포맷', 'Format Document Formatting',
    \     '현재 버퍼의 서식·들여쓰기 정리'],
    \ ['WeditorconfigReload', 'editorconfig', 'EditorConfig 다시 적용', 'Reload EditorConfig Indent Format',
    \     '현재 버퍼에 .editorconfig 규칙 다시 적용'],
    \ ['WmulticursorAddNext', 'multicursor', '다중 커서: 다음 일치 추가', 'Multicursor Add Next Match',
    \     '현재 단어와 일치하는 다음 위치에 커서 추가'],
    \ ['WmulticursorSelectAll', 'multicursor', '다중 커서: 모두 선택', 'Multicursor Select All Matches',
    \     '현재 단어의 모든 일치 위치에 다중 커서 생성'],
    \ ['Wrun', 'run', '현재 파일 실행', 'Run Current File Execute',
    \     '현재 파일의 언어/프로젝트 설정에 맞춰 실행'],
    \ ['Wbuild', 'run', '프로젝트 빌드', 'Build Project Compile',
    \     '프로젝트 빌드 명령 실행'],
    \ ['Wtest', 'run', '테스트 실행', 'Run Tests',
    \     '저장 후 프로젝트 테스트 실행'],
    \ ['WtestNearest', 'run', '커서 위치 단일 테스트 실행', 'Run Nearest Test',
    \     '커서가 속한 테스트 함수만 실행하고 결과 표시'],
    \ ['WtestNearestClear', 'run', '테스트 인라인 마커 지우기', 'Clear Nearest Test Markers',
    \     '현재 버퍼의 단일 테스트 PASS/FAIL 마커 제거'],
    \ ['WrunTask', 'run', '프로젝트 태스크 선택 실행', 'Run Task Picker Taskfile Makefile npm',
    \     'Taskfile·Makefile·package.json 스크립트 선택 실행'],
    \ ['WterminalToggle', 'terminal', '터미널 열기/닫기', 'Toggle Terminal',
    \     '내장 터미널 창 표시 전환'],
    \ ['WterminalNext', 'terminal', '다음 터미널 전환/생성', 'Next Terminal Switch New',
    \     '실행 중인 다음 터미널로 전환하거나 새 터미널 생성'],
    \ ['WterminalList', 'terminal', '터미널 목록 선택', 'Terminal List Switcher',
    \     '열려 있는 다중 터미널 목록에서 선택 전환'],
    \ ['Bdelete', 'bufdelete', '버퍼 닫기 (창 유지)', 'Delete Buffer Close Keep Window',
    \     '창 레이아웃을 유지한 채 현재 버퍼만 닫기'],
    \ ['WtodoFind', 'todo', 'TODO / FIXME 찾기', 'Find TODO FIXME HACK',
    \     '프로젝트 내 TODO·FIXME·HACK 주석 검색'],
    \ ['WtodoQuickfix', 'todo', 'TODO 목록 (Quickfix)', 'TODO Quickfix List',
    \     'TODO·FIXME 항목을 Quickfix 창에 모아서 보기'],
    \ ['WmarksList', 'marks', '북마크 목록', 'Marks List Bookmarks',
    \     '현재 버퍼 및 전역 마크 목록 팝업'],
    \ ['WscratchToggle', 'scratch', '스크래치 버퍼 토글', 'Toggle Scratch Buffer Notes',
    \     '임시 메모용 스크래치 버퍼 열기/닫기'],
    \ ['WsessionSave', 'session', '세션 저장', 'Save Session Workspace',
    \     '현재 창·버퍼·탭 레이아웃을 세션으로 저장'],
    \ ['WsessionLoad', 'session', '세션 불러오기', 'Load Session Workspace',
    \     '저장된 세션 목록에서 불러오기'],
    \ ['WfoldToggle', 'fold', '접기/펼치기 토글', 'Toggle Fold',
    \     '커서 위치 코드 폴드 열기/닫기'],
    \ ['WfoldOpenAll', 'fold', '모든 폴드 펼치기', 'Open All Folds',
    \     '현재 버퍼의 모든 접힌 영역 펼치기'],
    \ ['WfoldCloseAll', 'fold', '모든 폴드 접기', 'Close All Folds',
    \     '현재 버퍼의 모든 폴드 영역 접기'],
    \ ['WaiCommitMsg', 'ai', 'AI 커밋 메시지 생성', 'AI Commit Message',
    \     'staged 변경사항으로 커밋 메시지 초안 작성'],
    \ ['WaiEdit', 'ai', 'AI 인라인 코드 편집', 'AI Edit Instruction Range Inline',
    \     '선택 영역에 자연어 지시로 코드 수정 미리보기'],
    \ ['WaiFixDiag', 'ai', 'AI 진단 오류 수정', 'AI Fix Diagnostic Error',
    \     '현재 줄의 LSP 오류를 AI로 수정 제안'],
    \ ['WaiToggleSuggest', 'ai', 'AI 인라인 제안 토글', 'Toggle AI Inline Suggest',
    \     '자동 인라인 코드 완성 제안 켜기/끄기'],
    \ ['WaiCancel', 'ai', 'AI 요청 취소', 'Cancel AI Requests',
    \     '진행 중인 모든 AI 요청 중단'],
    \ ['WaiChat', 'ai', 'AI 채팅 패널 열기/질문', 'AI Chat Side Panel',
    \     '우측 분할창에서 멀티턴 AI 채팅 실행 (@file/@selection/@diag/@diff)'],
    \ ['WaiChatToggle', 'ai', 'AI 채팅 패널 토글', 'Toggle AI Chat Panel',
    \     'AI 채팅 사이드 패널 표시 전환'],
    \ ['WaiChatClear', 'ai', 'AI 채팅 기록 초기화', 'Clear AI Chat History',
    \     'AI 채팅 패널의 대화 내역 비우기'],
    \ ['WstickyScrollToggle', 'stickyscroll', 'Sticky Scroll 토글', 'Toggle Sticky Scroll Header',
    \     '창 상단 현재 함수·클래스 스코프 고정 표시 전환'],
    \ ['WplusTheme', 'theme', '테마 변경', 'Theme Colorscheme Dark Light',
    \     '내장 테마를 실시간 미리보기로 선택·적용'],
    \ ['WplusHealth', 'health', '플러그인 상태 점검', 'Health Check Diagnostics',
    \     '환경·의존성·키맵 충돌 진단 리포트 열기'],
    \ ['WprojectEdit', 'project', '프로젝트 설정 편집', 'Edit Project Config .wplus.vim',
    \     '.wplus.vim 프로젝트별 설정 파일 열기'],
    \ ['WprojectReload', 'project', '프로젝트 설정 다시 읽기', 'Reload Project Config .wplus.vim',
    \     '.wplus.vim 설정 변경사항 즉시 반영'],
    \ ['WmdPreview', 'markdown', 'Markdown 미리보기', 'Markdown Preview Browser HTML',
    \     '현재 Markdown 문서를 웹 브라우저로 열기'],
    \ ['WmdPreviewRefresh', 'markdown', 'Markdown 미리보기 새로고침', 'Markdown Preview Refresh Reload',
    \     '열린 Markdown 미리보기 HTML 갱신'],
    \ ['WmdPreviewStop', 'markdown', 'Markdown 미리보기 중지', 'Markdown Preview Stop Close',
    \     '라이브 서버 중지 및 임시 파일 정리'],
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
    if a:action[1] ==# 'markdown'
        if a:action[0] ==# 'WmdPreview'
            return wplus#markdown#is_markdown_buffer() ? '' : 'Markdown buffer required'
        endif
        return wplus#markdown#is_active() ? '' : 'No active preview'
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
    if wplus#markdown#is_markdown_buffer()
        call add(l:names, 'WmdPreview')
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
            \ 'name': l:name, 'module': l:module,
            \ 'group': wplus#keys#module_group(l:module),
            \ 'label': l:label, 'keys': l:keys, 'reason': l:reason,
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
