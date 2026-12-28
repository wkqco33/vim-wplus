# 코드 도구 모듈

> [← README](../../README.md) · [전체 단축키](../keymaps.md) · [설정 레퍼런스](../config.md)

---

## lsp — 경량 LSP 클라이언트

복잡한 설정 없이 `gopls` 등 언어 서버의 핵심 기능을 활용합니다.

| 키 | 동작 |
| ---- | ------ |
| `<leader>ld` | 정의 이동 (Go to Definition) |
| `<leader>lt` | 타입 정의 이동 (Type Definition) |
| `<leader>gi` | 구현 이동 (Implementation) |
| `<leader>lf` | 참조 찾기 (References) |
| `<leader>ls` / `:WlspDocSymbols` | 현재 문서의 심볼 검색 및 이동 |
| `<leader>lh` / `:WlspHover` | 심볼 정보 표시 또는 열린 팝업에 포커스 |
| `<leader>rn` | 심볼 이름 변경 (Rename, 미리보기 포함) |
| `<leader>ca` | Code Action |
| `<leader>ci` | Organize Imports |
| `<leader>gl` | 커서 위치 Document Link 열기 |
| `<leader>ln` / `<leader>lp` | 다음/이전 진단 |
| `<leader>le` | 현재 줄 진단 팝업 |
| `:WlspSymbols {query}` | 워크스페이스 심볼 검색 (Quickfix) |
| `:WlspPeekDefinition` | 정의 소스 팝업 (이동 없이) |
| `:WlspProblems` | 모든 버퍼 진단을 Quickfix로 |
| `:WlspCompletion` | 완성 트리거 |
| `:WlspCallHierarchy` | 호출 계층 (누가 호출) |
| `:WlspCallHierarchyOutgoing` | 호출 계층 (무엇을 호출) |
| `:WlspInfo` / `:WlspRestart` | 서버 상태 확인 / 현재 프로젝트의 서버 재시작 |
| `:WlspVirtualDiag` | 줄 끝 진단 가상 텍스트 토글 |

Vim 기본 키에 LSP 동작을 연결하려면 `g:wplus_lsp_native_keymaps = 1`을 설정합니다. `K`, `gd`, `gy`, `gr`, `[d`/`]d`, Insert 모드의 `<C-s>`에 적용됩니다.

서버가 호버를 지원하면 Normal 모드에서 커서를 기본 1000ms 동안 멈췄을 때 심볼 정보가 표시됩니다. 팝업이 열려 있을 때 `<leader>lh`를 누르면 `j`/`k`로 스크롤하고 `q` 또는 `Esc`로 닫을 수 있습니다. `g:wplus_lsp_auto_hover = 0`을 설정하면 수동으로 열 수 있습니다. `:WplusActions`로 작업 검색을 열면 호버 팝업이 닫힙니다. [호버 설명의 한국어 번역](../config.md#호버-설명-번역)

진단은 sign 컬럼의 `E`, `W`, `I`, `H`, 상태바의 `E:n W:n`, 해당 줄 끝의 가상 텍스트로 확인할 수 있습니다.

**자동완성 & 스니펫:** 한 글자 식별자에서는 팝업을 열지 않고, 짧은 식별자(기본 2글자)나 서버 트리거 문자(예: `.`) 뒤에는 LSP 완성을 자동으로 표시합니다. 자동완성 팝업 실행 시 `completeopt`에 `menuone,noinsert,noselect`를 임시 적용하여 첫 항목이 자동 선택/삽입되는 것을 방지하며, 완성 완료(`CompleteDone`) 또는 Insert 모드 탈출(`InsertLeave`) 시 원래 설정으로 자동 복원됩니다. 후보 목록은 서버의 `sortText`를 기준으로 정렬되고 중복 항목은 자동 제거됩니다. 선택하지 않고 대기하면 팝업을 닫고 AI Ghost Text 제안으로 넘깁니다. 서버가 `textEdit` 또는 스니펫(`insertTextFormat: 2`)을 제공하면 해당 삽입 텍스트와 탭스톱을 사용합니다. 수동 완성은 `:WlspCompletion`으로 실행할 수 있습니다.

```vim
let g:wplus_lsp_auto_complete  = 1    " 타이핑 중 자동완성 트리거
let g:wplus_lsp_complete_delay = 300  " 자동완성 트리거 지연 (ms)
let g:wplus_lsp_complete_min_chars = 2 " 식별자 자동완성 최소 길이
```

**시맨틱 토큰:** 서버가 `semanticTokens`를 지원하면 열기/저장 시 LSP 기반 하이라이트를 자동 적용합니다.

**프로젝트별 서버 설정**은 `g:wplus_lsp_servers`에서 파일타입별 기본 항목을 바꾸거나 사용자 항목을 추가하는 방식으로 구성합니다. `root`가 있는 후보를 사용하면 프로젝트별로 다른 서버를 선택할 수 있습니다. 같은 파일타입의 여러 프로젝트를 열어도 프로젝트 루트별로 서버 인스턴스를 유지합니다. [서버 설정 문법](../config.md#lsp-서버-설정)

```vim
let g:wplus_lsp_servers = {
    \ 'go': [
    \   {'root': '/path/to/projA', 'cmd': ['gopls']},
    \   {'cmd': ['gopls']},   " 그 외 프로젝트의 기본값
    \ ],
    \ }
```

**기본 서버 목록**의 주요 서버는 설치 가이드를 참고하세요. [LSP 언어 서버 설치](../../SETUP.md#lsp-언어-서버)

| 언어 | 기본 실행 명령 |
| ---- | ---- |
| Go | `gopls` |
| C / C++ | `clangd` |
| Python | `pyright-langserver --stdio` |
| Dart | `dart language-server --protocol=lsp` |
| Rust | `rust-analyzer` |
| TypeScript / JavaScript / JSX / TSX | `typescript-language-server --stdio` |
| HTML | `vscode-html-language-server --stdio` |
| CSS | `vscode-css-language-server --stdio` |
| JSON | `vscode-json-language-server --stdio` |
| YAML | `yaml-language-server --stdio` |
| Bash / Shell | `bash-language-server start` |
| Lua | `lua-language-server` |
| Markdown | `marksman server` |
| C# (`cs`) | `csharp-ls` → `omnisharp --languageserver` → `OmniSharp --languageserver` |

C#은 목록에서 실행 가능한 첫 서버를 사용합니다. 프로젝트 루트를 찾을 때 상위 디렉터리의 일반 루트 마커와 `*.sln`, `*.slnx`를 검사하며, 해당 마커가 없으면 가장 가까운 `*.csproj`가 있는 디렉터리를 사용합니다.

설정 예제는 Vimscript에 `vim-language-server --stdio`를 연결하고, Python 서버 후보를 Pyright, basedpyright, pylsp 순서로 지정합니다. [설정 예제](../../.vimrc.example)

**LSP Inlay Hints** (타입·파라미터 힌트):

```vim
:WlspInlayHints        " 타입·매개변수 힌트 토글 (:WplusLspInlayHints도 동일)
```

```vim
let g:wplus_lsp_log_enabled  = 0    " 레거시: lsp 모듈 debug 로그 활성화 (경로는 g:wplus_log_file)
let g:wplus_lsp_signcolumn   = 'yes'
let g:wplus_lsp_cache_ttl    = 300  " 캐시 유효시간 (초)
```

---

## format — 스마트 포매터

`<M-F>` (`Alt+Shift+F`)로 현재 파일을 언어에 맞는 포매터로 자동 정렬합니다.

**우선순위:** LSP formatter → 외부 도구 → ALE → `gg=G`

| 언어 | 도구 |
| ------ | ------ |
| Go | `goimports` (없으면 `gofmt`) |
| Rust | `rustfmt` |
| Python | `autopep8 -` |
| C / C++ | `clang-format` |
| JS / TS / JSON / YAML / HTML / CSS | `prettier --stdin-filepath` |
| Shell | `shfmt` |
| Lua | `stylua -` |

| 키 | 모드 | 동작 |
|----|------|------|
| `<M-F>` / `<leader>i` | Normal / Insert | 파일 전체 포맷 |
| `<M-F>` / `<leader>i` | Visual | 선택 범위 포맷 |

---

## outline — 코드 아웃라인

ctags를 사용하여 현재 파일 내 클래스·함수·구조체 등을 사이드바에 표시합니다.  
**ctags 설치 필요** (universal-ctags 권장).

| 키 / 명령 | 동작 |
| ----------- | ------ |
| `<leader>o` / `:WoutlineToggle` | 아웃라인 사이드바 토글 |
| `<CR>` | 선택된 심볼 위치로 이동 |
| `R` | 수동 새로고침 |
| `q` | 닫기 |

---

## fold — 스마트 폴드

들여쓰기 기반 또는 LSP `foldingRange` 기반의 자동 폴드를 제공합니다.  
`g:wplus_fold_method = 'lsp'` 설정 시 LSP 서버의 `textDocument/foldingRange` 응답(`WplusLspFoldsUpdate` 이벤트)을 받아 `startLine`/`endLine` 범위로 `foldmethod=expr` 폴드를 자동 갱신합니다.

| 키 / 명령 | 동작 |
| ----------- | ------ |
| `<leader>zz` / `:WfoldToggle` | 커서 위치 폴드 토글 |
| `<leader>za` / `:WfoldOpenAll` | 모든 폴드 펼치기 |
| `<leader>zc` / `:WfoldCloseAll` | 모든 폴드 닫기 |
| `<leader>zo` / `:WfoldCloseOthers` | 현재 위치 제외 나머지 닫기 |

폴드 텍스트 형식: `▶ 첫 줄 내용  [N lines]`

```vim
let g:wplus_fold_method   = 'indent'  " 'indent' | 'lsp' | 'syntax'
let g:wplus_fold_level    = 99        " 초기 foldlevel (99 = 모두 열기)
let g:wplus_fold_column   = 0         " foldcolumn 너비
```

---

## run — 코드 실행 및 빌드

파일타입별 실행 명령과 프로젝트 빌드 시스템을 자동 감지합니다.

| 키 / 명령 | 동작 |
| ----------- | ------ |
| `<leader>rr` / `:Wrun` | 현재 파일 실행 |
| `<leader>rb` / `:Wbuild` | 프로젝트 빌드 |
| `<leader>rt` / `:Wtest` | 프로젝트 테스트 |
| `<leader>rT` / `:WtestNearest` | 커서가 속한 단일 테스트만 실행하고 줄 옆에 `✓ PASS` / `✗ FAIL` 표시 |
| `:WtestNearestClear` | 현재 버퍼의 단일 테스트 인라인 마커 제거 |
| `:WrunTask` | 프로젝트 작업을 검색해 실행 |

`:WrunTask`는 프로젝트 루트 또는 현재 작업 디렉터리에서 `Taskfile.yml`/`Taskfile.yaml`의 작업, `Makefile`의 대상, `package.json`의 `scripts`를 읽습니다. Finder 팝업에서 고른 항목을 해당 디렉터리에서 `task`, `make` 또는 `npm run`으로 실행합니다. 실행 결과는 `g:wplus_run_use_terminal`에 따라 터미널 또는 Quickfix에 표시합니다.

**기본 지원 파일타입:** python, go, javascript, typescript, lua, sh, bash, ruby, rust, c, cpp

**커스터마이즈:**

```vim
" %s = 파일 경로, %r = 확장자 없는 파일명
let g:wplus_run_commands = {
    \ 'python': 'python3 -u %s',
    \ 'go':     'go run ./cmd/main.go',
    \ }
let g:wplus_build_commands = {'Makefile': 'make release'}
let g:wplus_run_use_terminal = 1   " 1=터미널, 0=quickfix
```

---

## terminal — 다중 터미널

하나의 분할창에서 번호를 붙인 터미널을 전환합니다. 창을 숨겨도 실행 중인 셸은 유지됩니다.

| 키 / 명령 | 동작 |
|-----------|------|
| `<leader>tt` / `:WplusTerminalToggle` (`:WterminalToggle`) | 현재 슬롯 토글 (처음에는 1번) |
| `:WterminalToggle 2` | 2번 슬롯을 만들거나 토글 (`:WplusTerminalToggle 2`도 가능) |
| `:WterminalNext` | 실행 중인 슬롯 순환. 슬롯이 한 개면 새 슬롯을 만들고, 없으면 1번을 엶 |
| `:WterminalList` | 실행 중인 슬롯을 선택하거나 `+ New terminal`로 새 슬롯 생성 |
| `<Esc><Esc>` | 터미널 모드 탈출 (Normal 모드로) |

기본 위치는 하단입니다. `g:wplus_terminal_position`에 `top`, `left`, `right`를 지정할 수 있습니다. `g:wplus_terminal_height`는 위·아래에서는 높이(줄), 왼쪽·오른쪽에서는 너비(열)를 지정합니다(기본 15).

---

## root — 프로젝트 루트 자동 인식

파일을 열 때 `.git`, `go.mod`, `Makefile` 등을 찾아 자동으로 작업 디렉토리(`lcd`)를 변경합니다.  
별도 설정 없이 자동으로 동작하며, `run`, `grep`, `session` 등 다른 모듈의 기반이 됩니다.

---

## session — 세션 관리

프로젝트 루트 단위로 편집 세션을 저장하고 관리합니다. (`g:wplus_session_autoload = 1` 설정 시 Vim 시작 시 자동 복원)

| 명령 | 동작 |
| ------ | ------ |
| `:WsessionSave` | 현재 세션 수동 저장 |
| `:WsessionLoad` | 현재 세션 수동 로드 |
| `:WsessionDelete` | 현재 프로젝트의 세션 파일 삭제 |

```vim
let g:wplus_session_autoload  = 0
let g:wplus_session_autosave  = 1
let g:wplus_session_max_files = 50
```

---

## project — 프로젝트별 설정

프로젝트 루트에 `.wplus.vim` 파일을 두면 해당 프로젝트 진입 시 자동 소스됩니다.

| 명령 | 동작 |
|------|------|
| `<leader>pe` / `:WprojectEdit` | 프로젝트 설정 파일 편집 (없으면 생성) |
| `<leader>pr` / `:WprojectReload` | 설정 파일 재로드 |

**`.wplus.vim` 예시:**

```vim
set tabstop=2 shiftwidth=2
let g:wplus_run_commands = {'go': 'go run ./cmd/server.go'}
```

```vim
let g:wplus_project_config  = '.wplus.vim'
let g:wplus_project_verbose = 0           " 1이면 로드 시 메시지 출력
```

---

## scratch — 스크래치 버퍼

`~/.vim/scratch.txt`에 저장되는 영구 스크래치 버퍼입니다.  
창을 닫아도 내용이 자동 저장됩니다.

| 키 / 명령 | 동작 |
|-----------|------|
| `<leader>sc` / `:WscratchToggle` | 하단 스플릿으로 토글 |
| `<leader>sv` / `:WscratchVertical` | 수직 분할로 열기 |

```vim
let g:wplus_scratch_file   = expand('~/.vim/scratch.txt')
let g:wplus_scratch_height = 15
let g:wplus_scratch_ft     = 'markdown'
```

---

## marks — 마크 시각화

Vim 내장 마크(a–z)를 Sign 컬럼에 노란 알파벳으로 표시합니다.

| 키 / 명령 | 동작 |
| ----------- | ------ |
| `<leader>ml` / `:WmarksList` | 설정된 마크 목록 팝업 |
| `<leader>md` / `:WmarksDelete` | 커서 줄의 마크 삭제 |
| `:WmarksRefresh` | Sign 컬럼 마크 수동 새로고침 |

```vim
let g:wplus_marks_sign_prefix = ''   " Sign 텍스트 앞 접두어
```

---

## todo — TODO 관리

코드 내 TODO/FIXME/HACK 주석을 자동으로 수집합니다.

| 명령 | 동작 |
|------|------|
| `<leader>ft` / `:WtodoFind` | TODO 목록을 finder 팝업으로 |
| `<leader>tq` / `:WtodoQuickfix` | TODO 목록을 Quickfix에 표시 |

```vim
let g:wplus_todo_keywords = ['TODO', 'FIXME', 'HACK', 'BUG', 'XXX']
```

---

## grep — 고속 검색

`ripgrep`(`rg`), `git grep` 또는 시스템 검색 도구로 프로젝트를 검색합니다.

| 키 / 명령 | 모드 | 동작 |
| ----------- | ------ | ------ |
| `:Wgrep {pattern}` | Normal | 패턴 검색 후 Quickfix 오픈 |
| `:WgrepLive [패턴]` | Normal | 결과를 Finder 팝업에 표시. 패턴을 생략하면 입력창 열기 |
| `<leader>fg` | Normal | 커서 아래 단어로 검색 |
| `<leader>fg` | Visual | 선택 영역으로 검색 |
| `<leader>fG` | Normal | 정규식으로 검색 |

`:WgrepLive`는 검색이 끝나면 결과 목록을 엽니다. 목록에서 검색 결과를 필터링하고, 90열 이상에서는 오른쪽 미리보기에서 일치 줄을 확인할 수 있습니다. `Enter`로 선택한 일치 위치로 이동하고, `<C-o>`로 미리보기를 토글하며, `<C-d>`/`<C-u>`로 스크롤합니다. Finder를 끈 경우 결과는 Quickfix에 표시됩니다.

---

## replace — Diff 미리보기 프로젝트 검색·치환

프로젝트 루트 범위에서 리터럴 문자열을 검색하고 변경 전/후(`-` / `+`) Diff를 미리 본 뒤 체크된 항목만 일괄 치환합니다(`rg` → `git grep` → `grep` 순 폴백, 루트 외부 경로 차단).

| 키 / 명령 | 동작 |
|---|---|
| `<leader>xR` / `:WgrepReplace [패턴]` | 검색·치환 Diff 미리보기 패널 열기 |
| `<Space>` / `x` (패널 내) | 현재 항목 포함 토글 (`[x]` / `[ ]`) |
| `a` (패널 내) | 전체 항목 일괄 토글 |
| `<CR>` (패널 내) | 해당 파일·줄로 이동 |
| `r` (패널 내) | 확인 후 선택 항목 치환 적용 |
| `e` / `/` (패널 내) | 검색어·치환어·글롭 필터 다시 입력 |

```vim
let g:wplus_replace_enabled = 1
```
