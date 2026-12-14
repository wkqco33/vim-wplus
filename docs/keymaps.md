# 명령 팔레트와 단축키 가이드

> [← README](../README.md) · [설정 레퍼런스](config.md) · [AI 가이드](ai.md)

현재 Vim 세션에 등록된 키는 `:WplusKeys`에서 확인하고, 기본 키맵은 `:help wplus-keymaps`에서 찾아볼 수 있습니다.

---

## 1. 작업 검색과 키맵 확인

`<leader>?` 또는 `:WplusActions`로 명령 팔레트를 엽니다. 작업명, 별칭, Ex 명령명으로 검색할 수 있습니다.
예를 들어 `이름 변경`, `rename symbol`, `WlspRename`은 같은 작업을 찾습니다.
현재 Normal 모드에서 해당 작업을 직접 호출하는 단축키가 있으면 오른쪽에 표시합니다.
선택한 작업의 한글 설명은 목록 아래에 표시됩니다. `Enter`로 작업을 실행합니다.
프로젝트 검색은 정규식 입력을 열고, 이름 변경은 기존 LSP 입력·검토 절차를 따릅니다.
작업을 사용할 수 없는 경우에는 항목 옆에 이유가 표시됩니다.

검색어가 비어 있으면 현재 줄의 오류·경고와 현재 파일의 Git 변경사항에 맞는 작업이 `추천`으로 먼저 나옵니다.
그 아래에는 이번 Vim 세션에서 팔레트로 실행한 작업을 `최근`으로 최대 3개 표시합니다.
`최근 파일 열기`는 파일 이력을, `파일 내 심볼`은 함수·클래스 아웃라인을 엽니다.
`현재 파일 변경사항`과 `프로젝트 변경사항`은 비교할 Git diff 범위를 선택할 때 사용합니다.

```vim
:WplusKeys              " 전체 키맵
:WplusKeys lsp          " 필터를 미리 적용해서 열기
:WplusActions 파일 열기 " 작업 화면으로 검색해 열기
:WplusCommands          " 명령 화면으로 바로 열기
:WplusModules           " 모듈 화면으로 바로 열기
```

키맵·명령 참조 목록은 해당 화면을 열 때 `maplist()`와 `:command`에서 만들며 현재 설정을 반영합니다.

- 비활성화한 모듈(`g:wplus_<module>_enabled = 0`)
- opt-in 키맵(`g:wplus_vscode_keymaps`, `g:wplus_lsp_native_keymaps`)
- 사용자가 덮어쓴 매핑

### 팝업 조작

| 키 | 동작 |
| ---- | ------ |
| `Tab` | Actions → Keys → Commands → Modules 순으로 전환 |
| `←` / `→` | 그룹 필터 전환 (전체 · 탐색 · 편집 · Git · LSP · 실행 · 버퍼·UI · AI · 도구) |
| `Enter` | Actions에서 작업 실행, Keys·Commands에서 명령줄 채우기, Modules에서 도움말 열기 |
| `C-n` / `C-p` (`C-j`/`C-k`, `↑`/`↓`) | 다음 / 이전 항목 |
| 타이핑 | Actions에서 퍼지 검색, 참조 화면에서 대소문자 무시 부분 문자열 검색 |
| `Esc` | 닫기 (`q`는 Actions에서 검색 문자, 참조 화면에서 닫기) |

Keys·Commands 화면에서 명령줄에 채워진 Ex 명령을 검토한 뒤 `Enter`를 눌러 실행할 수 있습니다.

### 화면별 표시 내용

| 화면 | 한 줄 형식 |
| ---- | ---------- |
| Actions | `파일 열기       <leader>ff` |
| Keys | `모드  <leader>ld  :WlspDefinition  [lsp]` |
| Commands | `:WlspHover  <leader>lh  [lsp]` — 어떤 키가 이 명령을 부르는지(역인덱스) |
| Modules | `[on] lsp  12 keys  22 cmds  n` — 활성 상태와 키맵/명령 개수 |

`+popupwin`이 없는 Vim에서는 `__WplusKeys__` 버퍼에서 작업명, 한글 설명, 실행할 Ex 명령을 확인할 수 있습니다.

---

## 2. 오프라인 문서 — `:help wplus-keymaps`

`:help wplus-keymaps` 또는 `:help wplus-<module>`(예: `:help wplus-lsp`)로
모듈별 키맵·명령·설정을 볼 수 있습니다. `test/test_keys.vim`은 기본 설정에서 등록되는 `<leader>` 매핑이 도움말에 포함되어 있는지 확인합니다.

---

## 3. 기본값이 없는 매핑

`<leader>ar/ae/af/am`(AI 리뷰·설명·리팩토링·커밋 메시지)처럼 **사용자가 직접
바인딩해야 하는** 키는 `.vimrc.example`에 예시로 들어 있습니다. 플러그인 기본
제공 여부는 `:WplusKeys`에서 바로 확인할 수 있습니다.

```vim
" 직접 바인딩 예시
vnoremap <leader>ar :WaiReview<CR>
vnoremap <leader>ae :WaiExplain<CR>
vnoremap <leader>af :WaiRefactor<CR>
nnoremap <leader>am :WaiCommitMsg<CR>
```

> 플러그인은 일반 Vim 기본 키(`. `, `<C-a>`, `<C-x>`, `<C-n>` 등)를 덮어쓰지 않습니다.
> 단, Insert 모드의 `<Tab>`은 Ghost Text 자동완성을 위해 기본적으로 `<Plug>WaiSmartTab`(제안 수락 → 완성 메뉴 → 일반 `<Tab>`)에 연결됩니다(`let g:wplus_ai_tab_complete = 0`으로 비활성화 가능).

VS Code 단축키 정렬은 `let g:wplus_vscode_keymaps = 1`로 opt-in합니다(기본 `0`).
켠 상태의 키 목록은 `:WplusKeys`에서 바로 확인하세요.

---

## 4. VS Code 단축키 정렬 (opt-in)

`let g:wplus_vscode_keymaps = 1`로 켜면 아래의 VS Code 호환 단축키를 사용할 수 있습니다. 기본값은 `0`입니다.

| VS Code | 동작 |
| --------- | ------ |
| `F1` / `Ctrl+Shift+P` | 명령 팔레트 (`:WplusActions`) |
| `F12` | 정의 이동 |
| `Shift+F12` | 참조 찾기 |
| `Alt+F12` | Peek Definition (팝업) |
| `F2` | 심볼 이름 변경 |
| `Ctrl+.` | Quick Fix (Code Action) |
| `Ctrl+Shift+F` | 커서 아래 단어 또는 Visual 선택 영역 검색 (Quickfix) |
| `Ctrl+Shift+O` | 파일 아웃라인 토글 |
| `Ctrl+T` | 워크스페이스 심볼 |
| `Ctrl+Shift+E` | 탐색기 토글 |
| `Ctrl+Shift+M` | Problems (진단 목록) |
| `Ctrl+Shift+H` | 호출 계층 (누가 호출) |
| `Ctrl+Space` | 완성 트리거 |
| `Ctrl+Shift+Space` | 시그니처 힌트 |
| `Ctrl+Shift+K` | 줄 삭제 |
| `Ctrl+Enter` / `Ctrl+Shift+Enter` | 아래/위에 줄 삽입 |
| `Alt+↑` / `Alt+↓` | 현재 줄 또는 Visual 선택 영역을 위/아래로 이동 |
| `Shift+Alt+↑` / `Shift+Alt+↓` | 현재 줄을 위/아래에 복제 (Normal 모드) |
| `Ctrl+/` (`Ctrl+_`) | 현재 줄 또는 Visual 선택 영역 주석 토글 |
| `Ctrl+D` | 다음 일치 항목을 멀티커서에 추가 (Normal 모드) |
| `Ctrl+Shift+[` / `Ctrl+Shift+]` | 현재 접기 토글 / 모두 펼치기 |
| `` Ctrl+` `` / `Ctrl+Shift+C` | 터미널 토글 |
| `Ctrl+P` | 파일 찾기 |
| `Ctrl+Tab` / `Ctrl+PageDown` | 다음 버퍼 |
| `Ctrl+Shift+Tab` / `Ctrl+PageUp` | 이전 버퍼 |

모두 접기는 `<leader>zc`, 모두 펼치기는 `<leader>za`로 실행할 수 있습니다.

> **터미널 주의**: 일부 터미널은 `Ctrl+Space`와 `Ctrl+Shift+Space`를 구분하지 못합니다.
> `Ctrl+Space`는 `Ctrl+@`(NUL)에도 함께 매핑되어 있습니다.

---

## 5. 창 이동 매핑 (직접 추가)

플러그인 기본값에 없는 항목입니다.

```vim
nnoremap <C-h> <C-w>h
nnoremap <C-j> <C-w>j
nnoremap <C-k> <C-w>k
nnoremap <C-l> <C-w>l
```

LSP의 기존 `K`, `gd`, `gy`, `gr`, `[d`/`]d`, Insert `<C-s>` 키맵은
`let g:wplus_lsp_native_keymaps = 1`로 opt-in할 수 있습니다. 기본값은 `0`입니다.

---

## 6. Markdown 브라우저 미리보기

| 키 / 명령 | 설명 |
|---|---|
| `<leader>mp` / `:WmdPreview` | 현재 Markdown 버퍼를 브라우저로 열기 (`!`로 일반 버퍼 강제) |
| `:WmdPreviewStop` | 라이브 서버 중지 및 임시 파일 정리 |
| `:WmdPreviewRefresh` | 미리보기 HTML 수동 갱신 |

`python3`를 사용할 수 있으면 기본적으로 로컬 서버에서 미리보기를 열고, 편집에 맞춰 페이지를 갱신합니다. 브라우저는 Vim 커서의 줄 위치를 문서 전체에 대한 비율로 환산해 스크롤합니다. 커서 추적을 끄려면 `let g:wplus_markdown_scroll_sync = 0`을 설정하세요. `python3`가 없거나 `g:wplus_markdown_live = 0`이면 정적 HTML을 엽니다. 저장 후에는 브라우저에서 새로고침해 갱신 내용을 확인할 수 있습니다.

---

## 7. 생산성 확장 키 (AI 채팅 · 검색 치환 · 단일 테스트 · 탐색기 · Sticky Scroll)

| 키 / 명령 | 동작 |
|---|---|
| `<leader>at` / `:WaiChat` · `:WaiChatToggle` | 우측 멀티턴 AI 채팅 패널 (`@file`, `@selection`, `@diag`, `@diff` 지원, 패널 내 `i`/`a`/`y`/`c`) |
| `<leader>xR` / `:WgrepReplace` | 실시간 Diff 미리보기 프로젝트 검색·치환 (`<Space>`/`a` 토글, `r` 일괄 적용) |
| `<leader>rT` / `:WtestNearest` | 커서 위치 테스트 함수만 실행하고 줄 옆에 `✓ PASS` / `✗ FAIL` 표시 (`:WtestNearestClear`) |
| `:WstickyScrollToggle` | 창 상단 현재 함수·클래스 스코프 고정 표시 전환 |
| Explorer 내 `/` / `<Esc>` | 사이드바 파일 트리 이름 필터링 및 해제 (Git 상태·LSP 진단 배지 자동 표시) |
