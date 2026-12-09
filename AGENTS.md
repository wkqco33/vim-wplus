# AGENTS.md — vim-wplus 개발 가이드라인

이 문서는 **vim-wplus** 프로젝트를 개발, 수정, 유지보수하는 개발자와 AI 에이전트를 위한 가이드라인입니다.
이 프로젝트의 모든 기능 추가 및 버그 수정은 **TDD(Test-Driven Development, 테스트 주도 개발)** 방식을 따릅니다.

---

## 1. 프로젝트 철학과 핵심 원칙

1. **Zero External Dependencies (의존성 없는 순수 Vim)**
   - 플러그인의 로드, 공통 UI, 테스트 러너는 **Vim 9.1+ 내장 기능**으로 동작해야 합니다. Git, LSP 서버, 포매터 등 일부 작업에 필요한 외부 도구와 설치 방법은 `SETUP.md`에 문서화합니다.
2. **Keymap Hygiene (키맵 위생과 비간섭성)**
   - **네이티브 키 탈취 금지**: Vim의 기본 키(`.`, `<C-a>`, `<C-x>`, `<Tab>` 등)를 전역에서 덮어쓰지 않습니다.
   - **접두 그림자(Prefix Shadow) 금지**: 짧은 매핑이 더 긴 매핑의 접두어가 되어 `timeoutlen` 지연을 유발해서는 안 됩니다. (예: `<leader>ff`, `<leader>fb` 등 2글자 이상 네임스페이스 접두어 사용).
   - 모든 키맵 변경은 `autoload/wplus/health.vim`의 검사를 통과해야 합니다.
3. **Fail-Closed Security & Privacy (보안 및 민감 정보 보호)**
   - AI 전송 시 `.env`, `private key`, 실제 비밀값 리터럴(`api_key = '...'`)은 자동 차단되어야 합니다.
   - 단, `$ENV_VAR`, `cfg.key`, 빈 따옴표(`''`), 플레이스홀더 등 안전한 참조는 오탐(False-Positive) 없이 통과해야 합니다.

---

## 2. TDD 개발 사이클 (Red-Green-Refactor)

새로운 기능을 추가하거나 버그를 수정할 때 **반드시 아래 순서를 준수**합니다.

```
[1. 실패하는 테스트 작성 (RED)] ──> [2. 최소 구현 (GREEN)] ──> [3. 전체 검증 및 리팩토링 (REFACTOR)]
```

### 단계 1: 실패하는 테스트 작성 (RED)
* `test/test_<feature>.vim` 파일에 요구사항 또는 버그 재현 테스트를 작성합니다.
* 특정 테스트만 격리 실행하여 의도대로 **실패(RED)**하는지 확인합니다:
  ```bash
  ./test/run.sh <feature_name>
  # 예: ./test/run.sh ai_providers
  ```

### 단계 2: 최소 코드 구현 (GREEN)
* `autoload/wplus/<module>.vim` 및 관련 모듈에 기능을 구현합니다.
* 테스트가 **통과(GREEN)**하는지 확인합니다:
  ```bash
  ./test/run.sh <feature_name>
  ```

### 단계 3: 전체 회귀 테스트 및 Health 검증 (REFACTOR)
* 전체 테스트 스위트를 실행하여 기존 기능이 깨지지 않았는지 확인합니다:
  ```bash
  ./test/run.sh
  ```
* 키맵 충돌과 미등록 옵션의 자동 판정에는 `./test/run.sh keymaps health`를 사용합니다. `:WplusHealth`는 진단 보고서를 표시하므로 개별 경고는 보고서 본문에서 확인합니다.
  ```bash
  vim -Nu test/vimrc -i NONE -n -c 'WplusHealth'
  ```

---

## 3. 테스트 작성 규칙 및 패턴

`test/run.sh`는 테스트 파일마다 별도 Vim 프로세스를 시작해 `test/vimrc`를 로드하고, 인자가 없는 전역 `Test_*` 함수를 호출합니다. Vim 내장 `assert_*`가 남긴 `v:errors`를 검사합니다.

### 1) 기본 테스트 템플릿
```vim
function! Test_my_feature_behavior() abort
    " 1. 모듈 초기화
    call wplus#my_module#setup()

    " 2. 버퍼 격리 (필요한 경우)
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile

    " 3. 실행 및 단정 (Assertion)
    call setline(1, ['line 1', 'line 2'])
    call assert_equal('expected', wplus#my_module#do_something())
    call assert_true(wplus#my_module#is_valid())
    call assert_false(wplus#my_module#has_error())

    " 4. 정리 (Teardown)
    bwipeout!
endfunction
```

### 2) 테스트 작성 시 주의사항
* **네트워크 I/O 절대 금지**: AI 모듈 등 외부 통신이 필요한 기능은 실제 HTTP 요청을 보내지 않고, 생성된 payload 딕셔너리/JSON 구조를 `json_decode()`로 검증합니다.
* **내부 함수 테스트 패턴**: `s:` 스크립트 로컬 함수를 직접 테스트해야 하는 경우, 모듈 하단에 `wplus#<module>#_test_<func>()` 형태의 테스트용 공개 브릿지를 제공합니다.
* **상태 정리 필수**: 테스트에서 만든 버퍼는 `bwipeout!`으로 지우고, 열린 팝업을 닫습니다. 변경한 옵션과 매핑은 테스트를 마칠 때 복원합니다.

---

## 4. 새 모듈 / 옵션 / 키맵 추가 시 체크리스트

1. **설정 변수(`g:wplus_*`) 추가 시**:
   - `autoload/wplus/health.vim`의 `s:known_options` 리스트에 반드시 등록해야 합니다. (미등록 시 `:WplusHealth`에서 경고 발생)
   - `.vimrc.example` 및 `docs/config.md`에 기본값과 설명을 동기화합니다.
2. **키 매핑 추가·변경 시**:
   - 접두 그림자가 발생하는지 확인 (`wplus#health#shadowed_maps()` 검사).
   - `doc/wplus.txt`의 단축키 도움말과 관련 사용 예시(`.vimrc.example`, `docs/keymaps.md`)를 갱신합니다. 현재 등록된 키는 `:WplusKeys`에서 확인할 수 있게 합니다.
3. **모듈 등록**:
   - `plugin/wplus.vim`의 `s:modules` 로드 순서 배열에 새 모듈을 등록합니다.

---

## 5. 작업 검색 및 팝업 UI

- 작업 이름과 별칭으로 검색할 수 있게 하고, 단축키 표시는 현재 창과 모드에서 실제로 유효한 매핑을 사용합니다. 검색할 원본 데이터는 팝업을 열 때 준비하고, 타이핑 중에는 검색 결과를 갱신합니다.
- 팝업이 포커스를 가진 동안에만 입력을 처리합니다. 검색 문자와 조작 키가 겹치지 않게 하고, 키보드로 검색·선택·취소할 수 있게 합니다. `Esc`로 취소하면 원래 편집 위치로 돌아갑니다.
- 실행 항목은 프로젝트가 명시한 기존 명령이나 함수에 연결합니다. 검색어와 사용자 매핑의 문자열은 실행 대상으로 사용하지 않습니다. 실행 직전에 대상 창·버퍼와 작업 가능 상태를 확인하고, 기존 입력·미리보기·확인 절차를 따릅니다.
- 키맵·명령 참조 화면은 기존의 명령줄 채우기 동작을 유지합니다. 작업을 실행하는 화면에는 `Enter`의 동작을 안내합니다. 현재 사용할 수 없는 작업을 표시할 때는 그 이유를 텍스트로 보여줍니다.
- 자동 테스트에는 검색, 실행 대상, 취소, 작업 불가 상태를 포함하고 외부 호출은 테스트 대역으로 검증합니다. 팝업 조작을 바꿀 때는 터미널 Vim에서 좁은 창과 키보드 흐름도 확인합니다.

---

## 6. Vimscript 코딩 컨벤션

* 모든 함수는 예외 발생 시 즉시 중단되도록 **`abort` 속성을 필수**로 붙입니다:
  ```vim
  function! s:my_function(arg1, arg2) abort
  ```
* 변수 스코프를 명확하게 접두어로 표기합니다:
  - `l:` — 함수 로컬 변수
  - `a:` — 함수 인자
  - `s:` — 스크립트 파일 로컬 변수/함수
  - `g:` — 전역 변수
  - `b:` — 버퍼 로컬 변수
* 정규식 사용 시 검색 모드(`\v`, `\m`, `\c`, `\C`)를 명시하여 사용자의 `&magic`, `&ignorecase` 설정에 영향을 받지 않도록 합니다.
