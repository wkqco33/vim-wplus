# 변경 이력 (CHANGE LOG)

## [Unreleased]

### 추가

- **Ghost Text 저장소 인덱스 컨텍스트**: 프로젝트 루트별 파일·심볼·로컬 import 인덱스를 타이머 기반 백그라운드로 구축(디스크 캐시, `g:wplus_ai_suggest_repo_index`, `g:wplus_ai_suggest_index_max_files`, `g:wplus_ai_suggest_index_ttl`, `g:wplus_ai_suggest_index_cache`)하고, 커서 식별자·import 인접성(전이·역참조)·git 변경 파일·최근 편집 이력을 IDF 가중으로 랭킹해 prefix/suffix와 중복되지 않는 심볼 주변 코드와 `<PROJECT_MAP>`을 예산 안에서 주입합니다. insert-mode 요청 경로에서는 인덱스를 동기 구축하지 않습니다.
- **Ghost Text 프로젝트·교차파일 컨텍스트 및 `<Tab>` 기본 활성화**: 파일 상단 import/타입 헤더, 프로젝트 상대 경로, 근처 LSP 진단, Jaccard 유사도 기반 최근 버퍼 청크, 짝 파일/로컬 import 시그니처, 최근 편집 이력을 예산(`g:wplus_ai_suggest_context_chars`) 내에서 Chat 및 Ollama FIM 프롬프트에 주입하고 `g:wplus_ai_tab_complete` 기본값을 `1`로 활성화했습니다.
- **Sticky Scroll (`:WstickyScrollToggle`)**: 창 상단 위로 스크롤된 현재 클래스·함수 헤더를 `popupwin`으로 고정 표시합니다(`g:wplus_stickyscroll_max_lines`).
- **Explorer Git 상태 · LSP 진단 배지 및 트리 필터**: 비동기 `git status` 및 버퍼 진단 집계를 상위 디렉터리까지 롤업 배지로 표시하고 `/`로 트리 필터링을 지원합니다.
- **Diff 미리보기 프로젝트 검색·치환 (`:WgrepReplace`, `<leader>xR`)**: 변경 전/후 줄 단위 Diff를 미리보고 항목별 선택 토글 후 일괄 치환합니다.
- **커서 위치 단일 테스트 실행 (`:WtestNearest`, `<leader>rT`)**: Go, Python, Rust, JS/TS, Vimscript에서 가장 가까운 테스트 하나만 실행하고 줄 옆에 `✓ PASS` / `✗ FAIL` 마커를 표시합니다.
- C# 파일에 `csharp-ls`, `omnisharp`, `OmniSharp` 후보를 등록하고 `.sln`, `.slnx`, `.csproj`로 .NET 프로젝트 루트를 탐지합니다.
- `g:wplus_lsp_hover_translate`를 켜면 설정한 AI 제공자가 자동·수동 호버의 설명을 한국어로 번역합니다. 코드와 진단은 원문을 유지하며 Bash 내장 명령의 도움말도 번역합니다.

### 제거

- **AI 채팅 사이드 패널 제거**: 사용 빈도가 낮고 별도 패널 UI 의존성이 컸던 `:WaiChat`, `:WaiChatToggle`, `:WaiChatClear`, `<leader>at` 매핑, 채팅 전용 `http#send_chat_request`/`provider#build_chat_payload`, 문서·테스트를 삭제했습니다. Ghost Text와 인라인 AI 명령은 그대로 유지합니다.

### 수정

- AI 파일명 민감정보 차단이 `tokenizer.py`, `secrets.py`, `credentials.py`처럼 이름에 `token`·`secret`·`credential`이 들어간 일반 소스 파일까지 막던 과도한 차단을 개선했습니다. 이제 모든 AI 요청이 비밀 파일 이름 패턴(`.env`, `*.pem`, `*.key`, `id_rsa*` 등)과 본문의 자격 증명 패턴을 기준으로 검사하며, `*token*`처럼 앞뒤가 `*`인 부분 문자열 패턴은 파일명 차단에서 제외합니다.

- 호버 번역이 reasoning 모델에서 `finish_reason=length`로 빈 응답을 받아 "No content returned from AI"만 표시하던 문제를 고쳤습니다. 호버 요청은 기본적으로 `reasoning_effort = none`(`g:wplus_ai_hover_reasoning_effort`)으로 보내고, 이 필드를 거부하는 제공자는 필드를 빼고 한 번 재시도합니다. 응답이 JSON 코드 펜스나 앞선 문장으로 감싸여 와도 배열을 추출해 적용하며, 절단 시 경고에 `finish_reason`·`reasoning_tokens`를 표시합니다.
- 호버 번역이 `tokenizer.py`, `secrets.py`처럼 이름에 `token`·`secret`이 들어간 소스 파일에서 조용히 꺼지던 문제를 고쳤습니다. 이제 요청 본문과 비밀 파일 이름(`.env`, `*.pem`, `*.key`, `id_rsa*`)만 검사하고, 번역을 건너뛴 사유는 `g:wplus_lsp_log_enabled`/`g:wplus_lsp_debug`가 켜졌을 때 `lsp.log`의 `HOVER_SKIP` 줄에 남깁니다.
- 사용자 LSP 설정을 기본 서버 목록에 파일타입 단위로 병합해 설정하지 않은 언어의 기본값을 유지합니다.
- AI 요청용 curl 설정 파일에 `0600` 권한을 적용한 결과를 올바르게 판정해 요청 전송을 복구했습니다.
- 들여쓰기 가이드를 처음 켤 때 `v:errmsg`에 `E28: No such highlight group name: WplusIndentLead`가 남던 문제를 고쳤습니다.

## [1.3.3] - 2026-12-11

### ✨ IDE 기능 확장
- **Finder & Live Grep 2-Pane 미리보기**: 넓은 터미널(`&columns >= 90`)에서 파일/심볼/검색 결과 좌측 리스트와 우측 구문 강조 미리보기 창을 동시 표시(`<C-o>` 토글, `<C-d>`/`<C-u>` 스크롤, 좁은 창 자동 1-Pane 축소), 실시간 미리보기 Grep `:WgrepLive` 추가.
- **LSP 생산성 기능 강화**:
  - **Fuzzy 심볼 점프**: `:WlspDocSymbols`(`<leader>ls`) 및 `:WlspSymbols` 결과를 2-Pane 미리보기 팝업으로 탐색·점프.
  - **인라인 EOL 가상 진단 & `:WlspVirtualDiag`**: 각 줄 끝 최고 심각도 진단 가상 텍스트 표시(`g:wplus_lsp_virtual_diag`).
  - **Hover 진단 병합 & 스크롤 포커스**: 현재 줄 진단을 Hover 상단에 함께 표시하며, 수동 `:WlspHover` 2회 호출 시 팝업 내부 스크롤(`j`/`k`/`<C-d>`/`<C-u>`/`q`) 전환.
  - **자동 호버**: Normal 모드에서 커서가 심볼 위에 잠시 머무르면 정보를 표시하고, 명령 팔레트가 열리면 호버를 닫습니다.
  - **`:WlspInfo` / `:WlspRestart`**: 현재 버퍼의 LSP 설정·실행 서버 상태 확인 및 크래시 백오프 초기화 후 즉시 재시작.
  - **상태바 Breadcrumbs**: 캐시된 `documentSymbol` 기반으로 상태바에 현재 함수·클래스 경로 표시(`g:wplus_statusline_breadcrumbs`).
- **Git 워크플로우 확장**: `:WgitStatus` 내 인라인 Diff 미리보기(`p` 토글) 및 변경 취소(`X` 확인), 브랜치 전환/생성 피커 `:WgitBranch`, 커밋 로그·Diff 뷰어 연계 `:WgitLog` 추가.
- **AI 인라인 코드 편집 & 1줄 수락**: 범위 지정 자연어 편집 `:WaiEdit`(`changedtick` 검증 포함) 및 멀티라인 Ghost Text 1줄 단위 수락 `:WaiAcceptLine` / `<Plug>WaiAcceptLine` 추가.
- **내장 `.editorconfig` & 프로젝트 태스크 피커**: 외부 플러그인 없이 계층형 `.editorconfig`(`root = true`, 글롭, 들여쓰기·개행·말미 공백 제거)를 적용하는 `editorconfig` 모듈과 `Taskfile.yml`/`Makefile`/`package.json` 태스크 선택 실행 `:WrunTask` 추가.
- **Markdown 스크롤 동기화·다중 터미널·VS Code 키맵**: 라이브 미리보기 커서 비율 스크롤 동기화(`g:wplus_markdown_scroll_sync`), 다중 터미널 슬롯 관리(`:WterminalToggle [N]`, `:WterminalNext`, `:WterminalList`), VS Code 단축키 레이어 확장(`<F1>`, `<C-S-P>`, `<A-Up/Down>`, `<S-A-Up/Down>`, `<C-/>`, `<C-d>`).

### 🛡️ 전체 모듈 안정화·보안·호환성 개선
- **LSP 프레이밍·UTF-16·비동기 안전성**: UTF-8 `Content-Length` 바이트 슬라이싱 오류 수정, UTF-16 ↔ UTF-8 컬럼 변환 일원화(`compute_change_range`/진단/하이라이트/인레이 힌트/링크/참조/자동완성), 전체 문서 편집 시 빈 줄 유령 추가 방지, 비동기 콜백의 버퍼·URI·모드 검증 및 서버 크래시 백오프(60초 내 3회 재시작 제한) 추가. `:WplusHealth`에서 활성 LSP 서버 상태 요약을 확인 가능.
- **AI Fail-Closed 보안 & 스트림 보호**: `.env`/개인키/리터럴 비밀(JSON·YAML·TOML·JWT·Stripe 등) 탐지·차단 강화, 심볼릭 링크 해결 및 대소문자 무관 민감 파일 검사, 비 FIM 제안의 `prefix+suffix` 통합 검사, `0600` 임시 설정 사전 보호 및 `v:null`/non-Dict JSON 응답 방어.
- **코드 실행(`run`) & 포매터(`format`)·아웃라인(`outline`)·폴드(`fold`)·대용량(`largefile`)**: `%o` 임시 바이너리 정리 및 종료 코드 보존, `\&~` 치환 이스케이프 보정, `BufWritePre` 동기 포매팅 전용 경로, `b:wplus_largefile` 일괄 보호 및 중첩 폴드 종료 경계 수정.
- **Markdown 라이브 미리보기**: Python 로컬 서버 `mimetypes` 누락 수정, `~~~` 펜스 정규식 및 URL 제어문자 정제 수정, 버퍼 정리(`BufUnload`/`BufWipeout`)·오류 콜백·공백 포함 브라우저 경로 처리 개선.
- **탐색·Git·검색·편집 데이터 안전성**: 멀티바이트(한글) 경로·팝업 너비 처리 및 `-c core.quotePath=false` 적용(`explorer`, `gitstatus`, `diffview`, `keys`), 덮어쓰기·비어있지 않은 숨김파일 디렉터리 삭제 보호, strict 충돌 마커 앵커, `:grep`/파인더/하푼 레이스·창 복원 가드, `surround` 멀티바이트/입력 취소 및 `multicursor` 버퍼 안전성 개선.
- **진단·세션·터미널·UI·설치**: `:WplusHealth` 복합 모드/opt-in 키맵·`misowned` 리포트·수정 버퍼 보호, `session` 멀티탭 사이드바 정리 및 수동 `:WsessionLoad` 분리, 종료된 터미널 재사용 방지, `:Bdelete` 멀티탭·Quickfix·실행 중 터미널 보호, 상태바 `.git/HEAD` 버퍼 캐시 및 탭라인 활성 버퍼 윈도잉, `indent` 특수 버퍼 스킵·`cchar` 검증, `install.sh` worktree·심볼릭 링크 `.vimrc` 백업 안전화.

## [1.3.2] - 2026-12-10

### 추가 및 변경

- `:WplusActions`에서 검색한 작업을 실행할 수 있습니다. 현재 진단·Git 변경과 최근 실행 작업을 보여 주고, 좌우 방향키로 작업 그룹을 전환합니다.
- `:WmdPreview`에서 Markdown을 브라우저로 미리 봅니다. 내장 변환기와 정적 HTML을 사용할 수 있으며 `python3`가 있으면 라이브 새로고침을 지원합니다.
- 설치 스크립트에 팩 설치, 선택형 외부 도구·LSP 설치 및 Marksman 지원을 추가했습니다. `:WplusUpdate`로 Vim에서 플러그인을 갱신할 수 있습니다.
- Python 가상환경을 자동 감지해 LSP에 적용하고, 파일타입별로 언어 서버 후보를 여러 개 지정할 수 있습니다.
- 내장 테마 선택 팝업, 실행 취소 트리, Git 상태 팝업, 대용량 파일 경량 모드를 추가했습니다. 세션 자동 복원의 기본값을 끄고 상태바에 LSP 연결 상태를 표시합니다.

### 🤖 Ghost Text 자동완성 개선

- OpenAI 요청과 Ghost Text 요청의 추론 강도를 각각 설정할 수 있고, 삽입 모드에서 커서를 옮기면 남아 있는 제안을 지웁니다.
- **커서 마커 위치 수정**: chat 프롬프트가 `<CURSOR>`를 별도 줄에 넣어 모델이 줄 중간 커서를 새 줄 시작으로 받던 문제 수정. 마커를 prefix·suffix 사이에 줄바꿈 없이 넣고 닫는 태그 불일치(`<PREFIX>…</PREFIX>`)도 정리.
- **멀티바이트 줄의 커서 위치 수정**: `get_prefix()`/`get_suffix()`가 바이트 열(`col('.')`)을 문자 수로 잘라, 한글이 있는 줄에서 커서 뒤 텍스트가 prefix에 섞이던 문제 수정.
- **LSP 팝업 중 요청 누락 수정**: 자동완성 팝업이 열려 있으면 `TextChangedI` 대신 `TextChangedP`가 발생해 제안 요청이 아예 예약되지 않던 문제 수정. 사용자가 팝업 항목을 선택했으면 팝업을 우선.
- **type-through**: 제안과 같은 글자를 입력하면 제안을 버리지 않고 남은 부분만 표시. 요청 중 계속 입력한 경우에도 응답이 입력과 맞으면 사용.
- **수락 시 들여쓰기 중복 수정**: 수락이 텍스트를 `<CR>` 키로 재생해 autoindent가 모델 들여쓰기 위에 겹치던 문제 수정. `<Cmd>`로 직접 삽입하고 커서는 삽입 텍스트 끝(기존 suffix 앞)에 둔다. 빠른 입력으로 직전 글자가 아직 반영되지 않은 경우도 실행 시점에 재동기화.
- **suffix 중복 제거**: 한 줄 제안이 커서 뒤 닫는 문자(`)`, `]);` 등)로 끝나면 제거. 괄호 균형이 맞는 제안(`str(|)` → `len(users)`)은 유지.
- **단어 중간 요청 생략**, 연속 입력 후 지연 2배 증가 제거, 블로킹 `taglist('.*')` 스캔 제거, prefix의 함수 경계 절단 제거.
- **기본값 변경**: `g:wplus_ai_suggest_context_lines` 50 → 100, `g:wplus_ai_suggest_suffix_lines` 20 → 30.

## [1.3.1] - 2026-11-20

### 🐛 버그 수정
- **`sid`가 없는 매핑이 `:WplusKeys` 생성을 중단시키던 문제 수정**: `maplist()`는 스크립트에서 정의되지 않은 매핑에 `'sid'`를 넣지 않고, `getscriptinfo({'sid': 0})`은 모든 Vim 빌드에서 `E475`를 던진다. brew Vim(macOS)에 그런 매핑이 있어 참조 생성 전체가 실패했고, `-es` 모드가 에러 메시지를 감춰 원인 없이 `test_keys`가 실패했다. `s:module_of_sid()`가 `sid <= 0`을 스크립트 조회 없이 처리하도록 수정하고 회귀 테스트를 추가.

### 🧪 테스트 하네스
- **숨은 Vim 에러를 원인과 함께 보고**: `test/run.sh`가 `source`와 각 `Test_*` 호출을 `try/catch`로 감싸 `v:exception`/`v:throwpoint`를 실패 목록에 남기고, 종료 코드가 0이 아니면 `verbose=1`로 1회 재실행해 `E####`/`Error detected` 라인을 수집한다. 그동안 런타임 에러는 `vim exited 1 before reporting`만 남아 진단이 불가능했다.

## [1.3.0] - 2026-11-20

### 🔎 키맵 레퍼런스 (`keys` 모듈)
- **`:WplusKeys` / `<leader>?` 추가**: Vim 안에서 현재 설정에 실제 등록된 키맵·명령·모듈을 훑어보는 통합 팝업. `maplist()`·`:command`·`getscriptinfo()`를 매번 다시 읽어 만들어 비활성 모듈, opt-in 키맵(`g:wplus_vscode_keymaps`, `g:wplus_lsp_native_keymaps`), 사용자 오버라이드까지 그대로 반영한다. `Tab`으로 Keys → Commands → Modules 전환, 타이핑 필터, `<CR>`은 매핑을 실행하지 않고 뒤에 있는 `:명령`을 커맨드라인에 채운다(모듈 화면은 `:help wplus-<module>`). `+popupwin`이 없으면 `__WplusKeys__` 버퍼로 폴백.
- **`:WplusCommands` / `:WplusModules` 추가**: 명령·모듈 화면을 바로 열고, 명령 화면은 어떤 키가 그 명령을 부르는지 역인덱스를 함께 보여준다.
- **`:help wplus-keymaps` 신설**: 키맵·명령·모듈 레퍼런스를 단일 정본으로 문서화하고 목차에 연결. `docs/keymaps.md`는 중복 표를 제거하고 확인 방법 안내로 전환(과거 `<leader>ar/ae/af/am`은 기본값이 아니었고 `<leader>i`, `<leader>bl`, `<leader>h2~h4`는 문서에 누락되어 있었다).
- **문서 드리프트 차단**: `test/test_keys.vim`이 런타임 `<leader>` 매핑 전체가 `doc/wplus.txt`에 존재하는지 검사하므로 키맵 추가 시 문서 누락이 테스트에서 실패한다.

### 🧩 세션 복원 안정화
- **세션 파일이 플러그인 경로를 덮어쓰던 문제 수정**: `:mksession`이 기록한 `set runtimepath=`/`set packpath=`를 복원 시 그대로 적용해 vim-plug 플러그인 경로가 사라지고, 세션 파일 끝의 `doautoall SessionLoadPost`에서 `E117: Unknown function: tagbar#RestoreSession`으로 복원이 중단되던 문제. 복원 시 두 옵션을 제거한 사본을 source하고, 저장 시에도 다시 기록하지 않는다.
- **테스트 격리**: 테스트 스위트가 `~/.vim/sessions`에 실제 세션을 남기던 문제를 수정(`g:wplus_session_dir`로 임시 디렉터리 지정, autoload/autosave 비활성). 남겨진 세션 파일이 다음 실제 Vim 시작에 복원되며 위 E117을 유발했다.
- **`g:wplus_session_dir` 옵션 추가** 및 `test/test_session.vim` 신규(복원 시 경로 보존, 오류 보고, 저장 파일 정규화 검증).

### 키맵 비간섭성
- **Vim 기본 키 보존**: multicursor, register, surround, commentary, LSP 기본 매핑을 leader 키로 이동하고 기존 LSP native 키맵은 `g:wplus_lsp_native_keymaps` opt-in으로 유지.
- **키맵 Health 검사 확장**: Normal/Insert/Visual 등 전역 매핑의 네이티브 키 탈취와 접두 그림자를 검사하고, commentary/surround 전체 줄 매핑의 접두 충돌 제거.
- **회귀 테스트 및 문서 갱신**: 모드별 충돌 탐지, 새 기본 매핑, LSP 호환 설정을 테스트하고 키맵 가이드 동기화.

### 🛡️ 안정성 강화 및 버그 수정 (P0/P1)
- **`todo` 모듈 정규식 이스케이프 버그 수정**: 큰따옴표 내 `\b`가 ASCII 8(Backspace)로 왜곡되던 문제를 해결하고 리스트 명령어 인자 및 `g:wplus_todo_keywords` 설정 지원.
- **`run` 모듈 Quickfix 에러 점프 복구**: `valid: 0` 고정 대신 `setqflist(..., {'lines': [line]})`를 적용하여 `&errorformat` 기반의 파일/줄번호 자동 구조화 및 `<CR>` 에러 라인 즉시 점프 지원. 커스텀 테스트 설정을 위한 `g:wplus_test_commands` 추가.
- **`conflict` 모듈 `diff3` / `zdiff3` 지원 & 커서 블록 타깃팅**: `|||||||` (base) 마커를 인식하여 3-way 병합 충돌을 안전하게 해결하도록 개선하고, 현재 커서가 속한 충돌 블록을 우선 타깃팅하도록 개선.
- **`multicursor` & `quickfix` 안내 문구 정정**: multicursor 상태바 안내 문구를 `<leader>vx=skip`으로 바로잡고, quickfix 프로젝트 치환 빈 목록 경고를 `:Wgrep`으로 일원화.

### ⚡ 성능 및 구조 최적화
- **`fold` 모듈 LSP 중첩 폴드 & $O(1)$ 라인 조회 캐싱**: 함수/조건문/반복문 등의 중첩 폴드 깊이(`>1`, `>2`...)를 계산하도록 알고리즘을 개선하고, 라인별 룩업 사전 캐시(`b:wplus_fold_index`)를 도입하여 $O(N \times M)$ 병목 제거.
- **`grep` 모듈 비동기 배치 버퍼링**: `out_cb`에서 매 라인마다 발생하던 UI 부하를 50라인 단위 배치 `caddexpr` 버퍼링으로 완화하고 `g:wplus_grep_max_results` 제한 적용.

### 🚀 도구 간 시너지 & UX 확장
- **`outline` ↔ LSP `documentSymbol` 하이브리드 연동**: 외부 `ctags` 바이너리 없이도 LSP 버퍼의 계층형 심볼을 1순위로 파싱하여 아웃라인을 렌더링하고, LSP 부재 시 `ctags`로 안전 폴백.
- **`explorer` 열기 키맵 확장 & 현재 파일 추적 (`reveal`)**: 버퍼 내 `s`(split), `v`(vsplit), `t`(tabedit) 열기 키맵 추가 및 `:WexplorerFind`(`wplus#explorer#reveal()`)로 현재 파일 위치 자동 전개 및 커서 포커스 지원.
- **`diffview` diff 소스 라인 점프 & Staged Diff**: diff 버퍼에서 `<CR>` 누를 시 실제 소스 파일의 변경 라인으로 즉시 점프하는 내비게이션 추가, 커밋 대상 변경사항만 검토하는 `:WdiffviewStaged` 추가.
- **`marks` 대문자 글로벌 마크(`A-Z`) 지원**: 파일 간 빠른 이동을 위해 글로벌 마크(`A-Z`)를 사인 컬럼 및 `:WmarksList` 검색 팝업에 완전 통합.
- **`statusline` AI 작업 인디케이터**: 비동기 AI 요청 실행 중 상태표시줄에 `[AI ⟳]` 시각 피드백 추가 및 완료 시 자동 갱신.
- **테스트 확충**: 신규 테스트 6개 추가 (`test_conflict`, `test_grep`, `test_marks`, `test_outline`, `test_run`, `test_todo`), 전체 34개 테스트 스위트 100% 통과.

## [1.2.1] - 2026-08-31

### 🛡️ 안정화 및 핵심 결함 개선 (P0/P1)

**LSP 자동완성 UX 및 격리**
- **`completeopt` 임시 격리 및 보호**: 자동완성 팝업 실행 시 `&l:completeopt`에 `menuone,noinsert,noselect`를 임시 적용하고 `CompleteDone`/`InsertLeave` 시 사용자의 원래 설정으로 자동 복원하여 타이핑 중 첫 번째 항목이 원치 않게 즉시 선택/삽입되는 문제 해결.
- **후보 목록 정렬 & 중복 제거**: 서버 응답의 `sortText` 우선 정렬 및 동일 라벨/텍스트 중복 항목을 제거하여 팝업 품질 개선.

**AI 모듈 안정성 & 보안(Fail-Closed)**
- **단어 단위 수락 Facade 복구**: `wplus#ai#accept_word_suggestion` 및 `wplus#ai#accept_suggestion_insert_word`의 중복 정의 제거 및 유효한 내부 함수 연결, 제안 부재 시 불필요한 공백 삽입 버그 수정.
- **Ex Range 단일 소스 일원화**: `:WaiComment`, `:WaiRefactor`, `:WaiReview`, `:WaiExplain` 실행 시 이전 visual selection 마크 오염을 방지하고 Ex 명령 범위(`<line1>,<line2>`)를 엄격히 적용.
- **Git Job 취소 추적 & Staged 민감 파일 자동 차단**: `WaiCommitMsg` 실행 시 비동기 `git diff` 작업을 취소 목록에 등록하여 `WaiCancel` 시 즉시 종료되도록 개선. Staged 파일 중 `.env`, `*.key`, `*.pem` 등 민감 파일이 포함된 경우 AI 전송을 원천 차단.

**LSP Folds & 터미널 연동 복구**
- **LSP Fold 이벤트 연동**: `fold` 모듈에 `User WplusLspFoldsUpdate` 리스너를 연결하고 LSP 표준 `startLine/endLine` 파싱 지원.
- **터미널 명령어 별칭**: `terminal` 모듈에 `:WterminalToggle` alias를 추가하여 `vscode` 모듈 단축키 오동작 해소.
- **테스트 확충**: `test_fold.vim` 신규 작성 및 전체 28개 테스트 스위트 100% 통과.

## [1.2.0] - 2026-08-26

### 🚀 기능 개선 및 안정화

**LSP & 포매터 개선**
- **요청 전 Flush 동기화**: `definition`, `references`, `rename`, `hover`, `completion`, `codeAction` 등 주요 LSP 요청 직전 대기 중인 `didChange` 버퍼 변경 사항을 즉시 동기화(Flush)하여 Stale State 제거.
- **LSP 기본 서버 프리셋 확장**: `typescript`, `javascript`, `typescriptreact`, `javascriptreact`, `html`, `css`, `json`, `yaml`, `sh`, `bash`, `lua` 기본 매핑 추가.
- **포매터 통합**: `autoload/wplus/format.vim`에서 내장 LSP(`wplus#lsp#format`)를 1순위로 자동 시도하도록 개선.

**AI 어시스턴트 확장**
- **Google Gemini 프로바이더 추가**: `g:wplus_ai_provider = 'gemini'` 지원 (`gemini-2.0-flash` 기본).
- **OpenAI-Compatible 커스텀 엔드포인트**: `g:wplus_ai_endpoint` 지원으로 DeepSeek, Groq, OpenRouter 등 다양한 모델 및 엔드포인트 연동 간소화.

**파일 탐색 & 네비게이션**
- **Explorer 창 분할 안정화**: 파일 오픈 시 이전 일반 편집 버퍼 창을 안전하게 탐색하고 없는 경우 `rightbelow vsplit` 생성.
- **Finder 키맵 편의성**: `<C-j>`, `<C-k>`를 통한 목록 상하 이동 지원.

**테스트 커버리지 확충**
- 신규 단위 테스트 추가: `test_explorer.vim`, `test_finder.vim`, `test_multicursor.vim`, `test_format.vim`, `test_diffview.vim` (총 27개 테스트 스위트 100% 통과).

## [1.1.0] - 2026-08-21

### ✨ LSP — IDE 수준 기능 확장

외부 의존성 없이 Vim 9.1 내장 기능만으로 LSP 클라이언트를 대폭 확장했다.

**동기화 & 완성**
- **Incremental sync**: `didChange`가 전체 파일 대신 변경 범위만 전송 (대용량 파일 성능 개선)
- **자동완성 트리거**: `TextChangedI` + debounce로 타이핑 중 자동 완성 (`g:wplus_lsp_auto_complete`)
- **스니펫 지원**: `snippetSupport` 활성화, `$N`/`${N:placeholder}`/`$0` 파싱, `<Tab>`/`<S-Tab>` 탭스톱 이동

**탐색 & 리팩토링**
- **rename 미리보기**: `prepareRename` 검증 + 적용 전 미리보기 팝업
- **typeDefinition / implementation** 이동 (`gy`, `<leader>gi`)
- **call hierarchy**: `:WlspCallHierarchy`(incoming) / `:WlspCallHierarchyOutgoing`
- **workspace symbol 검색**: `:WlspSymbols {query}` → Quickfix

**코드 품질 & 시각화**
- **organize imports**: `:WlspOrganizeImports` (`source.organizeImports` 코드액션)
- **document link**: 열기/저장 시 수집, `<leader>gl`로 커서 링크 열기
- **semantic tokens**: delta 디코딩 + textprop 하이라이트
- **problems 패널**: `:WlspProblems`로 모든 버퍼 진단을 Quickfix에

**설정**
- **프로젝트별 서버 설정**: `g:wplus_lsp_servers` 값에 `root` 스코핑 지원
- 새 옵션: `g:wplus_lsp_auto_complete`, `g:wplus_lsp_complete_delay`

### ⌨️ VS Code 단축키 정렬 레이어 (opt-in)

`let g:wplus_vscode_keymaps = 1`로 켜는 새 모듈 `vscode`. VS Code 단축키를 그대로 매핑한다.

| VS Code | 동작 |
|---|---|
| `F2` / `F12` / `Shift+F12` / `Alt+F12` | rename / 정의 / 참조 / peek |
| `Ctrl+.` / `Ctrl+Shift+F` / `Ctrl+Shift+O` / `Ctrl+T` | Quick Fix / grep / outline / 심볼 |
| `Ctrl+Shift+E` / `Ctrl+Shift+M` / `Ctrl+Shift+H` | 탐색기 / Problems / 호출 계층 |
| `Ctrl+Space` / `Ctrl+Shift+Space` | 완성 / 시그니처 |
| `Ctrl+Shift+K` / `Ctrl+Enter` / `Ctrl+Shift+Enter` | 줄 삭제 / 아래·위 삽입 |
| `Ctrl+Shift+[` / `]` / `` Ctrl+` `` / `Ctrl+P` | 접기·펼치기 / 터미널 / 파일 찾기 |

> `Ctrl+K Ctrl+0/J`(모두 접기)는 `<C-k>` 창 이동과 충돌하므로 매핑하지 않았다. `<leader>za`/`<leader>zc` 사용.

### 🐛 버그 수정
- `gitgutter` diff 파서가 `+++ b/x` 파일 헤더를 가짜 Add(lnum 0)로 오인하던 문제 수정
- `s:handle_request_result`에서 `a:req`(정의되지 않음)를 `l:req`로 수정 (vint CI가 발견)

### 🧪 테스트
- 신규 테스트 13개: `lsp_sync`, `lsp_autocomplete`, `lsp_snippet`, `lsp_workspace_symbols`, `lsp_semantic_tokens`, `lsp_project_config`, `lsp_rename`, `lsp_navigation`, `lsp_organize_imports`, `lsp_document_links`, `lsp_call_hierarchy`, `gitgutter`, `vscode`

---

## [Unreleased] - 2026-07-30

### ⚠️ 파괴적 변경: 모듈 7개 제거

전체 감사 결과, 아래 모듈들은 네이티브 Vim 기능을 훼손하거나 헤드라인 기능이
동작하지 않는 상태였다. 수정보다 제거가 옳다고 판단했다.

| 제거 | 이유 |
|---|---|
| `repeat` | `.` 를 전역 재정의하면서 저장된 시퀀스를 초기화하지 않았다. `gcc` 한 번 이후 그 세션의 모든 `.` 이 주석 토글을 반복했다. **파일은 남아 있으나** `wplus#repeat#set()` 만 제공하는 shim 이 되었고, tpope/vim-repeat 가 설치되어 있으면 그쪽으로 전달한다 |
| `whichkey` | `<leader>` 자체를 완전 매핑으로 만들어, 모든 `<leader>x` 입력이 매번 `timeoutlen` 만큼 지연됐다 (실측 46개 매핑 영향) |
| `scrollbar` | 화면 행을 버퍼 줄 번호로 환산해 사인 컬럼에 배치하는 구조여서, 스크롤바가 아니라 임의 줄에 흩어진 사인이 됐다. git/진단 사인과 같은 컬럼을 다퉜다 |
| `snippet` | `${1:default}` 마커를 버퍼에서 제거하지 않아 확장 결과에 그대로 남았다. 트리거 줄 전체를 삭제해 `x = def` 가 `x = ` 를 잃었다. 기본 키맵도 없었다 |
| `undotree` | 읽기 전용 트리 덤프였다. `<CR>` 핸들러도 `:undo N` 도 없어 정작 시간 이동이 불가능했다. 문서 4곳이 광고한 `<leader>u` 매핑은 존재하지 않았다 |
| `completion` | 매 트리거마다 모든 버퍼의 모든 줄을 Vimscript 로 스캔했다. 네이티브 `<C-n>` 이 `'complete'` 로 같은 일을 C 로 한다 |

**마이그레이션**
- `undotree` 기능이 필요하면 `Plug 'mbbill/undotree'` 를 설치하라
- `.` 로 surround/commentary 를 반복하려면 `Plug 'tpope/vim-repeat'` 를 설치하라
- `<C-Space>` 자동완성 대신 네이티브 `<C-n>`/`<C-p>` 를 쓰라
- `g:wplus_{repeat,whichkey,scrollbar,snippet,undotree,completion}_*` 설정은 무시된다.
  제거해도 되고 남겨두어도 오류는 없다

### ⚠️ 파괴적 변경: 키맵 소유권 정리

**`]h` / `[h` — gitgutter 소유로 확정.** gitgutter 와 diffview 가 둘 다 정의했고
diffview 가 나중에 로드되어 조용히 이겼다. 그런데 diffview 쪽 구현은 gitgutter 의
*사인* 을 다시 읽는 방식이어서, 이기는 구현이 지는 모듈의 활성화에 의존했다.
diffview 는 순수 뷰어가 되고 `wplus#diffview#next_hunk`/`prev_hunk` 는 제거됐다.
대신 문서에만 있고 존재하지 않던 `:WdiffviewFile` / `:WdiffviewRepo` 를 추가했다.

**접두 그림자 해소.** 완전 매핑이 더 긴 매핑의 접두이면, 짧은 쪽을 누를 때마다
`timeoutlen` 을 기다린다.

| 이전 | 이후 | 충돌 상대 |
|---|---|---|
| `<leader>p` | `<leader>ff` | project `<leader>pe`/`pr` |
| `<leader>b` | `<leader>fb` | bufdelete `<leader>bd`/`bD`, blame `<leader>bl` |
| `<leader>m` | `<leader>fr` | marks `<leader>ml`/`md` |

`gc`/`gcc` 와 `ys`/`yss` 는 **의도적으로 유지했다.** 오퍼레이터 뒤에는 항상 모션이
따라오고 Vim 은 그 다음 키 입력에서 모호성을 즉시 해소하므로 실제 지연이 없다.
(`timeoutlen` 은 입력을 멈출 때만 적용되는데, 오퍼레이터 중간에 멈추는 것은
의미가 없다.) `health.vim` 의 `s:allowed_prefixes` 에 근거와 함께 명시해 두었다.
이는 당시 구현의 예외였으며, 이후 전체 줄 동작을 leader 매핑으로 이동해 제거했다.

**네이티브 키 반환.** multicursor 의 skip/select-all 이 Vim 의 숫자
감소/증가 명령인 `<C-x>`/`<C-a>` 를 전역으로 가져가고 있었다. 필요할 때만
활성화되는 모듈이 치를 대가가 아니므로 `<leader>vx`/`<leader>va` 로 옮기고
`:WmulticursorSkip`/`:WmulticursorSelectAll` 명령을 추가했다. `<C-n>` 은 유지.
이후 기본 완료 키 동작을 보존하기 위해 다음 일치 항목 매핑도 `<leader>vn` 으로 옮겼다.

**`:Wharoon*` → `:Wharpoon*`.** harpoon 명령 3개가 오타 상태였고 문서 3곳이
그 오타를 충실히 재현하고 있었다.

### 신규: 테스트 하네스

- `test/run.sh` + `test/test_*.vim` — Vim 내장 `assert_*` 와 `v:errors` 기반.
  외부 의존성 없음 (vim-themis 를 쓰지 않는 이유는 `test/README.md` 참고)
- `autoload/wplus/health.vim` — 키맵 충돌 탐지. 접두 그림자, 네이티브 키 탈취,
  소유권 위반을 검사한다. 테스트와 (추후) `:WplusHealth` 가 같은 구현을 공유한다
- CI: `2>&1 || true` 제거 (Vim 크래시를 삼켜 job 이 통과하고 있었다),
  버전 단정 추가, 모든 모듈의 `setup()` 실제 호출, 테스트 job 추가

## [0.9.0] - 2026-07-29

### 신규 모듈 추가 (8개)

1. **Harpoon — 파일 북마크 (`autoload/wplus/harpoon.vim`)**
   - 최대 4개의 슬롯에 파일을 등록하고 `<leader>h1~4`로 즉시 이동.
   - 슬롯 데이터는 프로젝트 루트별 `~/.vim/harpoon/*.json`에 저장.
   - `<leader>ha` 추가, `<leader>hd` 제거, `<leader>hl` 팝업 목록.

2. **Marks — 마크 시각화 (`autoload/wplus/marks.vim`)**
   - Vim 내장 마크(a–z)를 Sign 컬럼에 노란 알파벳으로 표시.
   - `<leader>ml` 팝업 목록, `<leader>md` 커서 줄 마크 삭제.
   - `CmdlineLeave`/`BufEnter` 이벤트로 150ms 디바운스 자동 갱신.

3. **Scratch — 스크래치 버퍼 (`autoload/wplus/scratch.vim`)**
   - `~/.vim/scratch.txt`에 지속 저장되는 임시 버퍼.
   - `<leader>sc` 하단 토글, `<leader>sv` 수직 분할.
   - `BufLeave`, `VimLeavePre`에 자동 저장.

4. **Run — 코드 실행/빌드 (`autoload/wplus/run.vim`)**
   - 파일타입별 실행 명령(`g:wplus_run_commands`)으로 `<leader>rr` 실행.
   - `Makefile`, `package.json`, `Cargo.toml`, `go.mod` 등 빌드 시스템 자동 감지 (`<leader>rb`).
   - `<leader>rt` 테스트 실행. 터미널 또는 quickfix 출력 선택 가능.

5. **Project — 프로젝트별 설정 (`autoload/wplus/project.vim`)**
   - 프로젝트 루트의 `.wplus.vim` 자동 소스 (첫 진입 시 1회).
   - `<leader>pe` 설정 파일 편집, `<leader>pr` 재로드.
   - `.wplus.vim` 저장 시 자동 재로드.

6. **History — 최근 파일 브라우저 (`autoload/wplus/history.vim`)**
   - 세션 MRU + `v:oldfiles` 통합, finder 팝업으로 표시.
   - `<leader>fh` 전체, `<leader>fH` 프로젝트 내 파일만.

7. **Scrollbar — 미니맵 스크롤바 (`autoload/wplus/scrollbar.vim`)**
   - Sign 컬럼에 `▐`/`█` 트랙·썸 렌더링 (80ms 디바운스).
   - LSP 진단(에러/경고)을 `●`로 오버레이.
   - `<leader>sb` 토글, `WinScrolled`/`CursorMoved` 자동 갱신.

8. **Fold — 스마트 폴드 (`autoload/wplus/fold.vim`)**
   - 들여쓰기 기반 기본 폴드; `g:wplus_fold_method='lsp'`로 LSP foldingRange 연동.
   - `▶ 첫 줄 [N lines]` 형식의 커스텀 폴드 텍스트.
   - `<leader>zz/za/zc/zo` 단축키.

### AI 모듈 기능 추가 (`autoload/wplus/ai.vim`)

- **`:WaiReview`** — Visual 선택 코드를 리뷰 (버그·보안·개선점). 결과를 하단 분할창에 markdown으로 표시.
- **`:WaiExplain`** — Visual 선택 코드를 단계별로 설명.
- 리뷰/설명 결과창은 `q`로 닫히고 재호출 시 재사용됨.

---

## [Unreleased] - 2026-07-24

### 신규 기능 추가 (Features Added)
1. **LSP Inlay Hints 연동 (`autoload/wplus/lsp.vim`)**
   - `textDocument/inlayHint` capability 및 가상 텍스트(`WplusLspInlay` textprop) 렌더링 구현.
   - 변수 타입 및 파라미터 힌트를 에디터 라인 내에 실시간 표출 (`:WplusLspInlayHints` 및 자동 갱신).
2. **Ctags / Opened Buffer 기반 프로젝트 Sym-Cache 확장 (`autoload/wplus/ai/context.vim`)**
   - 열려 있는 동일 언어 버퍼들의 주요 클래스/함수 선언부 및 Ctags 파일 기반 심볼 추출 로직 구현.
   - AI 제안 컨텍스트 확장으로 코드 완료 품질 향상.
3. **Interactive Hunk Revert 기능 (`autoload/wplus/gitgutter.vim`)**
   - `:WplusGitRevertHunk` (`<leader>hr`) 명령 추가로 커서 위치의 Git diff 변경 조각을 즉시 원복 기능 제공.
4. **Async Streaming Grep 연동 (`autoload/wplus/grep.vim`)**
   - `wplus#grep#search_async` 구현으로 `rg`, `git grep` 등의 비동기 Job 실행 및 Quickfix 실시간 추가 지원.
5. **AI 추론 요청 Cancelation & Throttling 강화 (`autoload/wplus/ai.vim`)**
   - 연속 타이핑 시 진행 중이던 백그라운드 `curl` 스트리밍 잡을 `s:dismiss_suggestion` 호출 시 즉시 cancellation (`job_stop`) 처리하여 CPU/네트워크 자원 절약.

---

### 1단계: 핵심 오류 수정 및 안정성 강화
- **AI 모듈 (`autoload/wplus/ai.vim`)**
  - 스트리밍 수신 시 불완전한 JSON 청크 유실 문제 해결 (`out_mode: 'raw'` 설정 및 완성된 개행 단위 버퍼 파싱 적용).
  - `<expr>` 매핑 기반 수락 시 특수 키 입력 평가 재평가 위험 방지 (`feedkeys(..., 'n')` 대입 방식 적용).
  - 비동기 요청 오류 발생 시 `s:command_requests` 및 `s:command_channels` 메모리 해제 처리.
- **LSP 모듈 (`autoload/wplus/lsp.vim`)**
  - `s:apply_text_edits`의 라인 대체 알고리즘 수정 (단일 라인 범위 수정 시 라인 유실 방지).
- **GitGutter 모듈 (`autoload/wplus/gitgutter.vim`)**
  - `s:channel_key` 헬퍼 도입으로 채널 ID 기반 딕셔너리 조회를 통일하고 잡 데이터 누수 방지.

### 2단계: 성능 최우선 & UTF-8 바이트 처리 정비
- **LSP 모듈 (`autoload/wplus/lsp.vim`)**
  - RFC 3986 표준 기반 `s:url_encode` 및 `s:decode_uri_path` 작성 (한글/특수문자 파일 경로 URI 인코딩/디코딩 안정화).
  - `s:on_stdout` 패킷 분리 시 `strpart(..., ..., ..., 1)` 바이트 모드 적용 (LSP `Content-Length` 패킷 바이트 단위 정확 슬라이싱으로 `JSON_ERR` 차단).
- **AI 컨텍스트 모듈 (`autoload/wplus/ai/context.vim`)**
  - `get_prefix` 및 `get_suffix`의 커서 오프셋 슬라이싱 시 바이트 단위 `strpart` 적용 (다국어 문서 편집 중 제안 컨텍스트 추출 안정화).

### 3단계: 호환성 확대 및 예외 가드 정비
- **플러그인 진입점 (`plugin/wplus.vim`)**
  - `prop_type_get` 호출부 `has('textprop')` 예외 가드 추가.
