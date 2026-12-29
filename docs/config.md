# 전체 설정 레퍼런스

> [← README](../README.md) · [단축키](keymaps.md) · [AI 가이드](ai.md)

모든 설정 변수는 `plugin/wplus.vim` 로드 **전**에 선언해야 합니다.

---

## 모듈 활성화/비활성화

```vim
" 패턴: g:wplus_<모듈명>_enabled = 0 (기본값 1)
let g:wplus_blame_enabled         = 0
let g:wplus_indent_enabled        = 0
let g:wplus_yankhighlight_enabled = 0
let g:wplus_fold_enabled          = 0
```

---

## 레퍼런스(`keys`)

```vim
let g:wplus_keys_enabled = 1    " 0은 명령 팔레트와 키맵·명령·모듈 참조 비활성화
```

`<leader>?`로 열면 작업 화면부터 표시됩니다. `Tab`으로 화면을 전환합니다.

| 명령 | 화면 |
|------|------|
| `:WplusActions [검색어]` | Actions (`Enter`로 선택한 작업 실행) |
| `:WplusKeys [filter]` | Keys |
| `:WplusCommands [filter]` | Commands |
| `:WplusModules [filter]` | Modules |

키맵·명령 화면에서 `Enter`를 누르면 Ex 명령을 입력란에 채웁니다. 모듈 화면에서는 도움말을 엽니다. [화면별 조작법](keymaps.md)

---

## 편집 모듈

```vim
" ── yankhighlight ────────────────────────────────────────────────────────
let g:wplus_yank_duration = 250            " 복사 강조 지속 시간 (ms)
```

---

## 탐색 모듈

```vim
" ── finder ───────────────────────────────────────────────────────────────
let g:wplus_finder_width_ratio  = 0.7     " 팝업 너비 비율 (0.0–1.0)
let g:wplus_finder_height_ratio = 0.4     " 팝업 높이 비율 (0.0–1.0)
let g:wplus_finder_fuzzy_limit  = 10000   " matchfuzzy 최대 항목 수
let g:wplus_finder_preview      = 1       " 파일·버퍼·최근 파일 미리보기 (90열 이상)

" ── grep ─────────────────────────────────────────────────────────────────
let g:wplus_grep_backend     = ''        " 자동 선택 또는 'rg' | 'git' | 'grep' | 'findstr'
let g:wplus_grep_max_results = 5000      " 검색 결과 최대 개수
let g:wplus_grep_ignore_vcs  = 1         " rg에서 .gitignore 등의 VCS 제외 규칙 적용

" ── explorer ─────────────────────────────────────────────────────────────
let g:wplus_explorer_max_entries = 1000   " 최대 표시 항목 수
let g:wplus_explorer_max_depth   = 8      " 최대 재귀 깊이

" ── harpoon ──────────────────────────────────────────────────────────────
let g:wplus_harpoon_max_slots = 4         " 파일 슬롯 수

" ── history ──────────────────────────────────────────────────────────────
let g:wplus_history_max          = 50     " 표시할 최대 파일 수
let g:wplus_history_project_only = 0      " 1이면 기본으로 프로젝트 내 파일만
```

---

## Git 모듈

```vim
" ── gitgutter ────────────────────────────────────────────────────────────
let g:wplus_gitgutter_sign_add    = '┃'
let g:wplus_gitgutter_sign_change = '┃'
let g:wplus_gitgutter_sign_delete = '▁'

" ── blame ────────────────────────────────────────────────────────────────
let g:wplus_blame_delay       = 500       " 표시 지연 (ms)
let g:wplus_blame_prefix      = '   '
let g:wplus_blame_template    = '<author>, <date> • <summary>'
let g:wplus_blame_date_format = '%y/%m/%d'

" ── conflict ─────────────────────────────────────────────────────────────
let g:wplus_conflict_auto_highlight = 1
```

---

## UI 모듈

```vim
" ── indent ───────────────────────────────────────────────────────────────
let g:wplus_indent_char       = '▏'
let g:wplus_indent_ft_exclude = ['help', 'nerdtree', 'undotree', 'tagbar']

" ── illuminate ───────────────────────────────────────────────────────────
let g:wplus_illuminate_delay    = 200     " 하이라이트 지연 (ms)
let g:wplus_illuminate_ft_block = ['help', 'nerdtree']

" ── theme / colorscheme ──────────────────────────────────────────────────
let g:wplus_statusline_breadcrumbs = 1         " 상태바 현재 심볼 경로(Breadcrumbs) 표시
let g:wplus_theme                   = 'default'  " 'default' | 'github-dark' | 'gruvbox' | 'tokyonight' | 'catppuccin' | 'nord' | 'github-light' | 'gruvbox-light'
let g:wplus_theme_auto              = 1          " ColorScheme 변경 시 Wplus* 하이라이트 자동 동기화
let g:wplus_colorscheme_auto_detect = 1          " (레거시 별칭) 배경 자동 감지 및 통합 색상 적용
```

---

## 코드 도구 모듈

```vim
" ── lsp ──────────────────────────────────────────────────────────────────
let g:wplus_lsp_log_enabled  = 0          " 레거시: lsp 모듈 debug 로그 활성화
let g:wplus_lsp_signcolumn   = 'yes'      " signcolumn 기본값
let g:wplus_lsp_cache_ttl    = 300        " definition/reference 캐시 TTL (초)
let g:wplus_lsp_request_timeout = 10      " LSP 요청 타임아웃 (초)
let g:wplus_lsp_definition_split = 0      " 정의 열기 (0=현재 창, 1=가로 분할, 2=세로 분할, 3=탭)
let g:wplus_lsp_sig_delay    = 100        " 시그니처 힌트 지연 (ms)
let g:wplus_lsp_change_delay = 800        " 텍스트 변경 → didChange 지연 (ms)
let g:wplus_lsp_diag_delay   = 300        " 진단 갱신 지연 (ms)
let g:wplus_lsp_auto_complete = 1         " 타이핑 중 자동완성 트리거
let g:wplus_lsp_auto_hover = 1            " 커서 정지 시 심볼 정보 자동 표시
let g:wplus_lsp_hover_delay = 1000        " 자동 Hover 지연 (ms)
let g:wplus_lsp_hover_translate = 0      " AI 제공자로 Hover 설명을 한국어로 번역 (선택)
let g:wplus_lsp_inlay_hints = 1            " 타입·매개변수 힌트 표시
let g:wplus_lsp_virtual_diag = 1          " 줄 끝 인라인 진단 가상 텍스트 표시
let g:wplus_lsp_complete_delay = 300      " 자동완성 트리거 지연 (ms)
let g:wplus_lsp_complete_min_chars = 2    " 식별자 자동완성 최소 길이
let g:wplus_lsp_native_keymaps = 0        " K/gd/gr 등 Vim 기본 키 재매핑 (opt-in)
let g:wplus_python_venv        = ''       " Python 가상환경 경로 수동 지정 (빈 값이면 자동 탐지)

" ── vscode ────────────────────────────────────────────────────────────────
" VS Code 단축키 정렬 레이어 (opt-in). 1로 설정하면 F2/F12/Ctrl+Shift+F 등
" VS Code 단축키가 wplus 기능에 매핑됩니다.
let g:wplus_vscode_keymaps = 0

" ── fold ─────────────────────────────────────────────────────────────────
let g:wplus_fold_method     = 'indent'    " 'indent' | 'lsp' | 'syntax'
let g:wplus_fold_level      = 99          " 초기 foldlevel
let g:wplus_fold_min_lines  = 1
let g:wplus_fold_column     = 0           " foldcolumn 너비 (0=숨김)
let g:wplus_fold_ft_exclude = ['help', 'quickfix', 'qf', 'undotree']

" ── run ──────────────────────────────────────────────────────────────────
" %s = 파일 경로, %r = 확장자 없는 파일명
let g:wplus_run_commands     = {}         " 파일타입별 실행 명령 오버라이드
let g:wplus_build_commands   = {}         " 빌드 마커별 명령 오버라이드
let g:wplus_test_commands    = {}         " 테스트 마커별 명령 오버라이드
let g:wplus_run_use_terminal = 1          " 1=터미널, 0=quickfix

" ── terminal ─────────────────────────────────────────────────────────────
let g:wplus_terminal_position = 'bottom'  " 'bottom' | 'top' | 'left' | 'right'
let g:wplus_terminal_height   = 15        " 위·아래에서는 높이(줄), 좌·우에서는 너비(열)

" ── session ──────────────────────────────────────────────────────────────
let g:wplus_session_autoload  = 0          " 1=Vim 시작 시 프로젝트 세션 자동 복원 (opt-in)
let g:wplus_session_autosave  = 1
let g:wplus_session_max_files = 50
let g:wplus_session_dir       = '~/.vim/sessions'   " 세션 파일 저장 위치

" ── project ──────────────────────────────────────────────────────────────
let g:wplus_project_config    = '.wplus.vim'
let g:wplus_project_verbose   = 0
let g:wplus_project_trust_all = 0            " 1이면 보안 프롬프트 건너뛰고 모든 .wplus.vim 신뢰

" ── scratch ──────────────────────────────────────────────────────────────
let g:wplus_scratch_file   = expand('~/.vim/scratch.txt')
let g:wplus_scratch_height = 15            " 수평 분할 높이
let g:wplus_scratch_ft     = 'markdown'    " 스크래치 파일타입

" ── marks ────────────────────────────────────────────────────────────────
let g:wplus_marks_sign_prefix = ''         " Sign 텍스트 앞 접두어

" ── todo ─────────────────────────────────────────────────────────────────
let g:wplus_todo_keywords = ['TODO', 'FIXME', 'HACK', 'BUG', 'XXX']

" ── update ───────────────────────────────────────────────────────────────
let g:wplus_update_enabled        = 1      " 자체 업데이트 모듈 활성화 (:WplusUpdate, :WplusUpdateCheck)
let g:wplus_update_auto_check     = 0      " 1=Vim 시작 시 백그라운드로 업데이트 여부 확인 (opt-in)
let g:wplus_update_check_interval = 86400  " 자동 업데이트 확인 최소 간격(초, 기본 24시간)

" ── largefile / undotree / gitstatus / editorconfig ────────────────────────
let g:wplus_largefile_enabled     = 1      " 대용량 파일 자동 경량 모드
let g:wplus_editorconfig_enabled  = 1      " 내장 .editorconfig 자동 적용 (:WeditorconfigReload)
let g:wplus_gitstatus_enabled     = 1      " Git 상태/브랜치/로그 팝업 (:WgitStatus, :WgitBranch, :WgitLog)
let g:wplus_largefile_size        = 1048576 " 경량 모드 임계 크기(바이트, 기본 1MB)
let g:wplus_undotree_enabled      = 1      " 내장 실행 취소 히스토리 팝업 (:WundoTree)

" ── markdown ─────────────────────────────────────────────────────────────
let g:wplus_markdown_enabled      = 1      " Markdown 브라우저 미리보기 (:WmdPreview)
let g:wplus_markdown_backend      = 'auto' " 'auto' | 'vim' | 'pandoc' | 'cmark'
let g:wplus_markdown_live         = 1      " 1=python3 로컬 HTTP 서버 자동 새로고침, 0=정적 HTML
let g:wplus_markdown_theme        = 'auto' " 'auto' | 'light' | 'dark'
let g:wplus_markdown_browser      = ''     " 커스텀 브라우저 명령 (미지정 시 OS 기본값)
let g:wplus_markdown_auto_refresh = 1      " 라이브 모드에서 편집 시 자동 갱신 (저장 시 항상 갱신)
let g:wplus_markdown_scroll_sync  = 1      " 라이브 서버에서 커서 위치 기반 스크롤 동기화

" ── stickyscroll / replace ────────────────────────────────────────────────
let g:wplus_stickyscroll_enabled   = 1     " 창 상단 현재 함수·클래스 스코프 고정 (:WstickyScrollToggle)
let g:wplus_stickyscroll_max_lines = 3     " Sticky Scroll 최대 표시 줄 수 (1~10)
let g:wplus_replace_enabled        = 1     " Diff 미리보기 프로젝트 검색·치환 (:WgrepReplace)
```

---

### LSP 서버 설정

`.vimrc`에서 `g:wplus_lsp_servers`에 바꿀 파일타입만 지정합니다. 플러그인을 로드할 때 같은 파일타입의 기본 항목은 사용자 값으로 교체되고 나머지 파일타입은 기본 설정을 사용합니다. 값을 `[]`로 지정하면 해당 파일타입의 자동 시작을 끌 수 있습니다.

```vim
let g:wplus_lsp_servers = {
    \ 'python': ['pylsp'],
    \ 'markdown': [],
    \ }
```

파일타입별 값은 명령과 인수의 리스트, `cmd`와 선택적인 `root`가 있는 딕셔너리, 또는 이 딕셔너리의 후보 리스트를 사용할 수 있습니다. 후보 리스트는 현재 루트와 일치하거나 `root`가 비어 있는 항목 중 실행 가능한 첫 명령을 선택합니다. [기본 서버 목록과 프로젝트별 설정 예시](modules/code.md#lsp--경량-lsp-클라이언트)

Python은 유효한 인터프리터가 있는 가상환경을 `g:wplus_python_venv`, `$VIRTUAL_ENV`, `$CONDA_PREFIX`, 프로젝트의 `.venv`, `venv`, `.env`, `env` 순서로 찾습니다. 가상환경은 서버 프로세스에 전달되며, 서버 실행 파일은 Vim 환경에서 찾을 수 있어야 합니다.

### 호버 설명 번역

`.vimrc`에서 `let g:wplus_lsp_hover_translate = 1`을 설정하고 Vim을 다시 시작하세요. AI 모듈을 활성화하고 제공자와 모델, 필요한 API 키를 설정하면 자동 호버와 `:WlspHover`에 모두 적용됩니다. [AI 설정](#ai-모듈)

팝업은 원문을 먼저 열고, 커서가 같은 위치에 머무르는 동안 번역이 도착하면 설명 부분을 갱신합니다. 제목과 목록의 설명, 링크 앞뒤의 문장도 번역하며 코드 블록, 인라인 코드, 링크, 진단 메시지는 그대로 표시합니다. 코드와 설명의 경계가 모호한 평문, 지원하지 않는 Markdown 구조, 번역 실패 시에는 원문을 표시합니다.

HTML·CSS·JSON·YAML 기본 언어 서버의 문서 설명과 Marksman의 링크 미리보기는 코드 블록이 없어도 번역합니다. Bash 언어 서버의 함수·변수 주석과 셸 내장 도움말의 설명 및 종료 상태 문장도 번역합니다. Bash 심볼 이름, 선언 위치, 사용 구문, 옵션과 예제는 원문으로 표시합니다.

호버 번역은 기본적으로 `reasoning_effort = none`으로 요청해, reasoning 모델이 번역 대신 추론에 토큰 예산을 모두 쓰고 빈 응답을 돌려주는 문제를 막습니다(`g:wplus_ai_hover_reasoning_effort`). 이 필드를 지원하지 않는 제공자는 같은 요청을 필드 없이 한 번 재시도하고, 거부된 값은 세션 동안 다시 보내지 않습니다. 응답이 절단되면 경고에 `finish_reason`과 `reasoning_tokens`가 함께 표시됩니다.

AI 요청은 호버 설명뿐 아니라 Ghost Text·인라인 AI 명령 컨텍스트에도 파일명과 본문 검사를 적용합니다. 파일명 검사에는 `.env`, `*.pem`, `*.key`, `id_rsa*` 같은 비밀 파일 이름 패턴을 사용하므로 `tokenizer.py`, `secrets.py`처럼 이름에 `token`, `secret`이 들어간 일반 소스 파일은 허용되며, 본문에 자격 증명 형태의 문장이 있으면 계속 차단합니다. `g:wplus_ai_sensitive_files`에 추가한 확장자·이름 패턴도 적용되지만, `*token*`처럼 앞뒤가 `*`인 부분 문자열 패턴은 소스 파일 오탐을 막기 위해 파일명 차단에서 제외합니다. 호버 번역을 건너뛴 사유는 `g:wplus_log_level = 4`(또는 레거시 `g:wplus_lsp_log_enabled = 1` / `g:wplus_lsp_debug = 1`)일 때 로그 파일의 `HOVER_SKIP` 항목에 기록됩니다. 로그 경로와 회전 설정은 아래 로깅 섹션을 참고하세요.

이 옵션을 켜면 번역할 설명만 설정한 AI 제공자로 전송됩니다. 호버 내용과 요청에 민감정보 검사를 적용하고, 민감정보를 감지하면 원문을 표시합니다. 기본값은 `0`입니다.

## AI 모듈

> 상세 내용 → **[docs/ai.md](ai.md)**

```vim
" ── 공통 ─────────────────────────────────────────────────────────────────
let g:wplus_ai_provider    = 'openai'     " 'openai' | 'claude' | 'azure' | 'ollama' | 'gemini'
let g:wplus_ai_api_key     = ''           " API 키 (환경변수 권장: $OPENAI_API_KEY, $GEMINI_API_KEY)
let g:wplus_ai_endpoint    = ''           " OpenAI-Compatible 커스텀 엔드포인트 URL (DeepSeek/Groq/vLLM 등)
let g:wplus_ai_gemini_endpoint = ''       " 선택: Gemini 호환 endpoint override
let g:wplus_ai_model       = ''           " 모델명 (필수, 커맨드용)
let g:wplus_ai_completion_model = ''      " 코드 완성 전용 모델 (미설정 시 wplus_ai_model 폴백)
let g:wplus_ai_temperature = 0.7
let g:wplus_ai_max_tokens  = 2000
let g:wplus_ai_commit_diff_max_bytes = 32768  " 커밋 메시지 diff 최대 바이트 (32KB)
let g:wplus_ai_commit_max_tokens = 2048       " 커밋 메시지 최대 토큰 수
let g:wplus_ai_commit_prompt = ''             " 커스텀 커밋 프롬프트 ({stat}, {diff} 치환)
let g:wplus_ai_tab_complete  = 1            " Insert <Tab> Ghost Text 수락 기본 활성화 (0=비활성화)
let g:wplus_ai_timeout     = 30           " 명령어 타임아웃 (초)

" ── Azure ────────────────────────────────────────────────────────────────
let g:wplus_ai_azure_resource    = ''
let g:wplus_ai_azure_deployment  = ''
let g:wplus_ai_azure_api_version = '2024-02-15-preview'

" ── Ollama ───────────────────────────────────────────────────────────────
let g:wplus_ai_ollama_host       = 'http://localhost:11434'
let g:wplus_ai_ollama_keep_alive = '30m'
let g:wplus_ai_ollama_fim        = 0      " FIM 활성화
let g:wplus_ai_ollama_think      = 0      " 추론 모델 think 활성화 (Ghost Text에도 적용)
let g:wplus_ai_ollama_options    = {}     " 샘플링 옵션 오버라이드

" ── Ghost Text ───────────────────────────────────────────────────────────
let g:wplus_ai_suggest_enabled       = 1
let g:wplus_ai_suggest_delay         = 500
let g:wplus_ai_suggest_context_lines = 100
let g:wplus_ai_suggest_suffix_lines  = 30
let g:wplus_ai_suggest_max_tokens      = 256    " Ghost Text 제안 최대 토큰 수
let g:wplus_ai_suggest_max_lines       = 5
let g:wplus_ai_suggest_temperature     = 0.2
let g:wplus_ai_suggest_timeout         = 10
let g:wplus_ai_suggest_project_context = 1      " 프로젝트·교차파일·편집이력 컨텍스트 포함
let g:wplus_ai_suggest_context_chars   = 3000   " 추가 프로젝트 컨텍스트 최대 문자 예산
let g:wplus_ai_suggest_repo_index      = 1      " 저장소 심볼 인덱스 기반 컨텍스트 사용
let g:wplus_ai_suggest_index_max_files = 2000   " 인덱싱할 최대 파일 수
let g:wplus_ai_suggest_index_ttl       = 60     " 인덱스 백그라운드 갱신 주기(초)
let g:wplus_ai_suggest_index_cache     = 1      " 인덱스를 디스크 캐시에 저장
let g:wplus_ai_suggest_debug           = 0
let g:wplus_ai_openai_reasoning_effort  = ''    " OpenAI/LiteLLM reasoning 모델용 ('none'|'low'|'medium'|'high')
let g:wplus_ai_suggest_reasoning_effort = ''    " Ghost Text 전용 추론 강도 ('none' 권장 for reasoning 모델)
let g:wplus_ai_hover_reasoning_effort   = 'none'  " 호버 번역 추론 강도 (reasoning 모델이 예산을 모두 쓰지 않도록)
                                                " 미지원 제공자는 reasoning_effort를 빼고 한 번 재시도
let g:wplus_ai_response_max_bytes    = 1048576  " AI 응답 최대 크기
let g:wplus_ai_request_max_bytes     = 262144   " AI 요청 최대 크기 (pipe 정체 방지)
let g:wplus_ai_block_sensitive_context = 1      " 민감 파일/비밀 패턴 전송 차단
let g:wplus_ai_sensitive_files       = ['.env', '.env.*', '*.pem', '*.key', '*.p12', '*.pfx', '*credential*', '*secret*', '*password*', '*token*']
" 정말 필요한 경우에만 일시적으로 사용. cloud provider로 비밀이 전송될 수 있음.
let g:wplus_ai_allow_sensitive_context = 0
```

---

## 로깅

```vim
let g:wplus_log_level     = 0          " 0=off, 1=error, 2=warn, 3=info, 4=debug
let g:wplus_log_file      = ''         " 비어 있으면 $XDG_STATE_HOME/wplus/wplus.log
let g:wplus_log_max_bytes = 1048576    " 초과 시 <파일>.1 로 회전
let g:wplus_log_payload   = 0          " 1이면 LSP SEND/RECV 본문 기록 (마스킹·잘라내기 적용)
```

- 오류·경고 메시지는 `[wplus-<module>]` 접두어를 사용하며 `v:errmsg`에도 기록됩니다.
- 최근 오류/경고는 세션당 50개까지 보관되고 `:WplusHealth` 8번 섹션과 `:WplusLog [줄 수]`에서 확인할 수 있습니다.
- 로그 파일은 프로젝트 루트가 아니라 사용자 상태 디렉터리에 생성되며(기본 0600 권한), API 키·Bearer 토큰·비밀번호 형태의 값은 기록 전에 `[REDACTED]`로 치환됩니다.
- `g:wplus_log_payload = 0`(기본값)이면 LSP `SEND`/`RECV`는 메서드와 바이트 수만 남기고 버퍼 본문을 기록하지 않습니다.
- `g:wplus_lsp_log_enabled`와 `g:wplus_lsp_debug`는 레거시 옵션으로 계속 동작하며 lsp 모듈만 debug 레벨로 기록합니다.
- 예외 처리 규약: 사용자에게 보이는 실패는 `wplus#util#error_msg/warn_msg`로 알리고, 기대한 best-effort 정리 작업(`timer_stop`, `prop_remove`, `job_stop` 등)은 조용히 넘기되 예상 밖 예외는 debug 로그에 남깁니다.
