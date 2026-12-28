# AI 어시스턴트 가이드

> [← README](../README.md) · [전체 단축키](keymaps.md) · [설정 레퍼런스](config.md)

vim-wplus의 `ai` 모듈은 OpenAI, Claude, Azure OpenAI, Gemini, Ollama(로컬)를 지원합니다.

---

## 빠른 시작

```vim
" ~/.vimrc
let g:wplus_ai_provider = 'openai'
let g:wplus_ai_api_key  = 'sk-...'
let g:wplus_ai_model    = 'gpt-4o'
```

```vim
" 사용자 키 매핑 예시
vnoremap <leader>ar :WaiReview<CR>
vnoremap <leader>ae :WaiExplain<CR>
vnoremap <leader>af :WaiRefactor<CR>
nnoremap <leader>am :WaiCommitMsg<CR>
" Insert <Tab>은 기본적으로 <Plug>WaiSmartTab에 연결됩니다. 끄려면:
" let g:wplus_ai_tab_complete = 0
```

---

## 명령어 목록

| 명령 | 모드 | 동작 |
| ------ | ------ | ------ |
| `:WaiComment` (또는 `:'<,'>WaiComment`) | Normal / Visual / Range | 현재 코드(또는 지정 범위)에 주석 생성 |
| `:WaiComplete [줄 수]` | Normal | 현재 줄까지의 문맥으로 이어질 코드 제안 (기본 문맥 5줄) |
| `:'<,'>WaiEdit [지시]` | Normal / Visual / Range | 지시에 따라 범위 편집 제안. 범위를 생략하면 현재 줄 사용 |
| `:'<,'>WaiRefactor` (또는 `:WaiRefactor`) | Visual / Range | 선택 범위(또는 지정 범위) 리팩토링 제안 |
| `:'<,'>WaiReview` (또는 `:WaiReview`) | Visual / Range | 선택 코드 리뷰 (버그·보안·개선점) |
| `:'<,'>WaiExplain` (또는 `:WaiExplain`) | Visual / Range | 선택 코드 단계별 설명 |
| `:WaiCommitMsg` | Normal | 스테이징된 변경으로 커밋 메시지 생성 |
| `:WaiFixDiag` | Normal | 현재 줄 LSP 진단 자동 수정 |
| `:WaiToggleSuggest` | Normal | Ghost Text 자동완성 토글 |
| `:WaiAcceptLine` | Insert 매핑 | Ghost Text에서 첫 줄만 수락 |
| `:WaiChat [질문]` (또는 `:WaiChatToggle`) | Normal / Visual / Range | 우측 AI 채팅 패널 열기·질문 (`<leader>at`). `@file`, `@selection`, `@diag`, `@diff` 멘션 지원 |
| `:WaiChatClear` | Normal | AI 채팅 대화 기록 초기화 |
| `:WaiCancel` | Normal | 진행 중인 AI 요청과 AI 커밋 메시지용 Git 작업 취소 (`<leader>ac`) |

`:WaiComplete`와 Ghost Text는 `g:wplus_ai_completion_model`을 사용하고, 리뷰·리팩토링·커밋 같은 명령은 `g:wplus_ai_model`을 사용합니다.

---

## AI 채팅 사이드 패널

우측 분할창(`WplusAIChat`)에서 멀티턴 대화를 이어가며 코드에 대한 질문·수정 제안을 받을 수 있습니다.

| 키 / 명령 | 동작 |
|---|---|
| `<leader>at` / `:WaiChatToggle` | AI 채팅 패널 열기/닫기 |
| `:'<,'>WaiChat [질문]` | 선택한 범위 컨텍스트를 포함해 채팅 패널에서 질문 |
| `:WaiChatClear` | 대화 기록 초기화 |

**채팅 패널 내 키:**

| 키 | 동작 |
|---|---|
| `i` / `<CR>` | 질문 입력 (`@file`, `@selection`, `@diag`, `@diff` 멘션 지원) |
| `a` | 커서 위치 또는 최신 AI 응답의 코드 블록을 미리보기 후 버퍼에 적용 |
| `y` | 코드 블록을 레지스터 `"`(`+clipboard` 시 `+` 포함)에 복사 |
| `c` | 대화 기록 초기화 |
| `q` | 패널 닫기 |

> `@file`, `@selection`, `@diag`, `@diff`로 첨부되는 모든 컨텍스트는 전송 전에 민감 파일명과 비밀 패턴 검사를 거쳐, 민감 정보가 감지되면 요청이 차단됩니다.

---

## 응답 미리보기 팝업

코드 삽입·편집과 커밋 메시지 명령은 응답을 중앙 팝업에서 먼저 보여줍니다. 리뷰와 설명은 읽기 전용 하단 분할창에서 확인합니다.

| 키 | 동작 |
|----|------|
| `<CR>` 또는 `a` | 수락 — 버퍼에 적용 |
| `<Esc>` · `q` · 기타 | 취소 — 버퍼 변경 없음 |

- **Comment / Complete** → 커서 아래에 삽입
- **Edit / Refactor / FixDiag** → 대상 범위를 결과로 교체
- **CommitMsg** → 레지스터 `"`에 복사 (`+clipboard`가 있으면 `+`에도 복사). `gitcommit` 버퍼에서는 맨 앞에 삽입
- **Review / Explain** → 하단 분할창에 markdown으로 표시 (`q` 닫기)

예를 들어 변경할 줄을 Visual 모드에서 선택하고 `:'<,'>WaiEdit 오류 처리 추가`를 실행하세요. 지시를 생략하면 입력창이 열립니다. 요청한 뒤 버퍼가 바뀌면 미리보기에서 수락해도 기존 내용을 덮어쓰지 않습니다.

> **커밋 메시지 길이 자동 조절**: 변경 규모에 따라 프롬프트가 달라집니다. 변경이 적으면
> 한 줄 요약을 선호하고, 변경이 많으면(파일 5개 이상 또는 변경량 200줄 이상) 본문에
> 영역/모듈별 불릿으로 전체 범위를 반영하도록 요청합니다. diff가
> `g:wplus_ai_commit_diff_max_bytes`(기본 32KB)를 넘으면 파일 경계에서 잘라
> 중간에 잘린 파일이 생기지 않도록 합니다.

---

## 프로바이더 설정

### OpenAI

```vim
let g:wplus_ai_provider    = 'openai'
let g:wplus_ai_api_key     = 'sk-...'
let g:wplus_ai_model       = 'gpt-4o'        " 또는 'gpt-3.5-turbo'
let g:wplus_ai_temperature = 0.7
let g:wplus_ai_max_tokens  = 2000
```

### Claude (Anthropic)

```vim
let g:wplus_ai_provider = 'claude'
let g:wplus_ai_api_key  = 'sk-ant-...'
let g:wplus_ai_model    = 'claude-3-5-sonnet-20241022'
```

### Azure OpenAI

```vim
let g:wplus_ai_provider            = 'azure'
let g:wplus_ai_api_key             = 'your-azure-key'
let g:wplus_ai_model               = 'gpt-4'
let g:wplus_ai_azure_resource      = 'your-resource'       " 리소스 이름
let g:wplus_ai_azure_deployment    = 'gpt-4-deployment'    " 배포명
let g:wplus_ai_azure_api_version   = '2024-02-15-preview'
```

### Gemini (Google)

```vim
let g:wplus_ai_provider = 'gemini'
let g:wplus_ai_api_key  = $GEMINI_API_KEY
let g:wplus_ai_model    = 'gemini-2.0-flash'
" 선택: 커스텀 Gemini 호환 endpoint
" let g:wplus_ai_gemini_endpoint = 'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent'
```

### Ollama (로컬)

```vim
let g:wplus_ai_provider          = 'ollama'
let g:wplus_ai_model             = 'qwen2.5-coder:7b'  " 또는 codellama 등
let g:wplus_ai_ollama_host       = 'http://localhost:11434'
let g:wplus_ai_ollama_keep_alive = '30m'   " 모델을 메모리에 유지 (재로딩 방지)
let g:wplus_ai_ollama_fim        = 1       " FIM(Fill-In-Middle) 활성화 (코드 완성 품질 향상)
let g:wplus_ai_ollama_think      = 0       " 추론 모델 사용 여부 (기본 off)
```

> **Ollama 팁**: `keep_alive = '30m'`이면 코드를 읽다가 돌아와도 모델이 내려가지 않아 첫 응답 지연을 방지합니다. 무한 유지는 `'-1'`, 즉시 해제는 `'0'`.

---

## Ghost Text 자동완성

InsertMode에서 타이핑을 멈추면 AI가 다음 코드를 회색 ghost text로 제안합니다.

### 동작 방식

1. 타이핑 후 `suggest_delay` ms 경과 → API 요청 (LSP 자동완성 팝업이 열린 상태의 입력도 포함)
2. 응답 도착 → 커서 뒤에 회색 ghost text 표시. 요청 중에 계속 입력했더라도 입력이 제안의 앞부분과 같으면 남은 부분을 표시
3. 제안과 같은 글자를 계속 입력하면 제안이 유지되며 남은 부분만 표시 (type-through, 재요청 없음)
4. 설정한 수락 키(기본값 없음) → 전체, 한 단어 또는 한 줄 수락. 일부만 수락하면 나머지 제안이 남습니다.
5. 제안과 다른 입력, 삽입 모드에서 커서 이동, `<Esc>` → 제안 취소

커서 바로 뒤가 식별자 문자(단어 중간)이거나 주석 안이면 요청하지 않습니다. 한 줄 제안이 커서 뒤에 이미 있는 닫는 문자(`)`, `;` 등)로 끝나면 중복을 제거합니다.

### 수락 키 설정

Insert 모드의 `<Tab>`은 기본적으로 `<Plug>WaiSmartTab`(Ghost Text 수락 → 자동완성 메뉴 선택 → 일반 탭)에 연결됩니다(`g:wplus_ai_tab_complete = 1`). 기본 `<Tab>` 동작을 유지하려면 `let g:wplus_ai_tab_complete = 0`으로 비활성화하세요. 부분 수락이나 명시적 취소 키는 필요할 때 직접 매핑합니다:

```vim
" <Tab> 자동 매핑 끄기 (필요 시)
" let g:wplus_ai_tab_complete = 0

" 단어 또는 한 줄 수락
imap <C-Right> <Plug>WaiAcceptWord
imap <C-Down> <Plug>WaiAcceptLine

" 명시적 취소
inoremap <C-e> <Cmd>WaiDismissSuggest<CR>
```

### Ghost Text 설정

```vim
let g:wplus_ai_suggest_enabled       = 1     " 활성화
let g:wplus_ai_suggest_delay         = 500   " 제안 지연 (ms)
let g:wplus_ai_suggest_context_lines = 100   " 커서 앞 컨텍스트 줄 수
let g:wplus_ai_suggest_suffix_lines  = 30    " 커서 뒤 컨텍스트 줄 수
let g:wplus_ai_suggest_max_tokens      = 256   " 제안 최대 토큰
let g:wplus_ai_suggest_max_lines       = 5     " 제안 최대 줄 수
let g:wplus_ai_suggest_temperature     = 0.2   " 코드 완성 온도 (낮을수록 정확)
let g:wplus_ai_suggest_timeout         = 10    " 자동완성 타임아웃 (초)
let g:wplus_ai_suggest_project_context = 1     " 프로젝트·교차파일·편집이력 컨텍스트 포함
let g:wplus_ai_suggest_context_chars   = 3000  " 추가 프로젝트 컨텍스트 최대 문자 예산
let g:wplus_ai_suggest_debug           = 0     " 디버그 로그
```

### 완성 전용 모델 분리

코드 완성(ghost text)은 커맨드(commit/comment/refactor 등)와 모델을 따로 지정할 수 있습니다.
`g:wplus_ai_completion_model`을 설정하면 완성만 해당 모델로, 그 외 명령은 `g:wplus_ai_model`로 실행됩니다.
미설정 시 `g:wplus_ai_model`을 그대로 사용하므로 단일 모델 구성은 변경 없이 동작합니다.

```vim
let g:wplus_ai_model             = 'deepseek-v4-flash'  " 커맨드(commit/comment/refactor/review)용
let g:wplus_ai_completion_model  = 'kimi-k2.7-code:cloud'   " 코드 완성(ghost text)용
```

클라우드 chat 완성 모델(예: `kimi-k2.7-code:cloud`)은 추론을 비활성화하고 FIM을 끄는 것이 안정적입니다:

```vim
let g:wplus_ai_ollama_think = 0   " 완성 속도 극대화
let g:wplus_ai_ollama_fim = 0     " chat 방식 (클라우드/chat 완성 모델)
```

로컬 FIM 지원 모델(예: `qwen2.5-coder`)을 완성 전용으로 쓰면:

- 완성 요청이 로컬에서 저지연 처리되고, 커맨드는 큰 클라우드 모델로 품질을 유지합니다.
- `g:wplus_ai_completion_model`이 FIM을 지원하면 `g:wplus_ai_ollama_fim = 1`일 때 자동으로 FIM 방식이 적용됩니다.

### Delay

요청은 마지막 입력 후 `suggest_delay` ms가 지나면 한 번만 보냅니다(debounce). 연속 입력 뒤 지연을 늘리지 않습니다. 늘리면 사용자가 멈춘 바로 그 순간의 제안만 늦어집니다. `g:wplus_ai_suggest_debug = 1`이면 응답 시간(ms)을 메시지로 보여줍니다.

### FIM (Fill-In-Middle) — Ollama 전용

코드 전용 모델(`qwen2.5-coder` 등)에서 커서 앞뒤 컨텍스트를 모두 활용하여 중간을 채웁니다.  
일반 chat 방식보다 코드 완성 품질이 크게 향상됩니다.

```vim
let g:wplus_ai_ollama_fim = 1
```

모델이 FIM을 지원하지 않으면 첫 오류 응답을 기준으로 해당 모델만 capability를 기억하고 chat 방식으로 폴백합니다. 설정한 FIM 옵션 자체는 유지되므로 다른 모델로 바꾸면 다시 FIM을 시도합니다. Ollama 모델 이름만으로 FIM 지원 여부를 확정할 수 없기 때문에 실제 `/api/generate` 응답을 사용합니다.

---

## 타임아웃 설정

```vim
let g:wplus_ai_timeout          = 30  " 명령어 타임아웃 (초)
let g:wplus_ai_suggest_timeout  = 10  " 자동완성 타임아웃 (초)
```

---

## 컨텍스트 추출 (`ai/context.vim`, `ai/project_context.vim`)

Ghost Text와 명령어는 다음 컨텍스트를 자동으로 수집합니다:

- **prefix / suffix** — 커서 앞 `suggest_context_lines` 줄(함수 경계에서 자르지 않음)과 커서 뒤 `suggest_suffix_lines` 줄
- **상대 경로 & 상단 헤더** — 프로젝트 루트 기준 상대 경로와, 긴 파일에서 잘린 상단 `import`/`#include`/주요 타입 선언(`<FILE_HEADER>`)
- **scope & symbols** — 현재 함수/클래스 선언부와 주변 심볼 (tags 파일 전체 스캔은 입력을 막을 수 있어 사용하지 않음)
- **근처 LSP 진단** — 커서 주변(`±5`줄)의 `b:wplus_lsp_diags` 오류·경고 요약
- **교차 파일 시그니처 & Jaccard 관련 청크** — 짝 파일(`altfile`), 로컬 `import`/`#include` 파일의 선언 시그니처(64KB 이하·mtime 캐시)와 최근 열린 동일 언어 버퍼 중 커서 코드와 토큰 유사도(Jaccard)가 높은 상위 코드 청크(`<RELATED_CONTEXT>`)
- **최근 편집 이력** — 직전 `InsertLeave`/`BufWritePost`에서 바뀐 비인접 스니펫(`<RECENT_EDITS>`)

`g:wplus_ai_suggest_project_context = 1`일 때 위 추가 컨텍스트는 `g:wplus_ai_suggest_context_chars`(기본 `3000`) 문자 예산 안에서 우선순위별로 채워집니다. Ollama FIM(`g:wplus_ai_ollama_fim = 1`)을 사용할 때도 추가 컨텍스트가 있으면 언어별 주석으로 `prefix` 앞단에 주입됩니다. chat 방식 프롬프트는 prefix와 suffix 사이에 `<CURSOR>` 마커를 줄바꿈 없이 넣어, 줄 중간 완성(`if user.|`)을 새 줄 완성으로 오해하지 않게 합니다.

외부 버퍼·짝 파일·로컬 import 파일·LSP 진단 등 모든 컨텍스트 소스는 파일명(`is_sensitive_file`: `.env`, `*.pem`, `*.key`, `id_rsa*` 등 확장자·이름 패턴)과 내용(`is_sensitive_content`: 자격 증명 형태의 문자열)을 개별 검사해 민감 정보가 감지되면 제외됩니다. `tokenizer.py`, `secrets.py`처럼 이름에 `token`·`secret`이 들어간 일반 소스 파일은 이름만으로 차단하지 않습니다.

지원 언어: Go, Python, TypeScript, JavaScript, Rust, Java, Kotlin, Ruby, Lua, C/C++

---

## 주의사항

- `WaiFixDiag`는 `lsp.vim`이 해당 파일타입에 대해 LSP 서버가 실행 중이어야 합니다.
- `WaiCommitMsg`는 git 저장소 안에서 실행해야 하며 스테이징된 변경이 있어야 합니다 (`git add` 먼저).
- `.env`, 인증서, 키/비밀 파일(`.env`, `*.key`, `*.pem` 등) 및 credential-like 패턴이 포함된 컨텍스트는 기본적으로 AI 전송이 차단됩니다. 특히 `WaiCommitMsg` 실행 시 스테이징된 파일 목록에 민감 파일(`.env`, `*.key`, `*.pem` 등)이 포함되어 있으면 diff 전송이 원천 차단됩니다.
- `WaiCancel`(`<leader>ac`) 실행 시 진행 중인 HTTP 요청뿐만 아니라 백그라운드 Git diff 수집 작업까지 즉시 종료됩니다.
- `ollama` provider라도 `*-cloud` 모델은 원격 서비스로 코드가 전송될 수 있습니다. 민감한 프로젝트에서는 로컬 모델을 사용하거나 자동 제안을 끄십시오.
- 응답에는 제어문자를 허용하지 않으며, 최대 응답 크기(`g:wplus_ai_response_max_bytes`)를 초과하면 요청을 중단합니다.
- Vim 팝업 미리보기를 사용할 수 없는 환경에서는 AI가 만든 변경을 자동 적용하지 않고 폐기합니다. 공식 지원 환경은 Vim 9.1+입니다.
- API 키는 `.vimrc`에 직접 쓰지 않고 환경 변수를 읽어오는 방식을 권장합니다:

```vim
let g:wplus_ai_api_key = $OPENAI_API_KEY
```
