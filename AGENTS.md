# AGENTS.md — vim-wplus

공통 작업 방식은 에이전트의 전역 지침을 따릅니다. 이 문서는 Vim 호환성, 사용자 동작, 저장소 검증에 적용할 규칙을 정합니다.

## 런타임과 Vimscript

- Vim 9.1+의 내장 기능(`+job +channel +popupwin +signs +textprop`)으로 플러그인 로드와 공용 UI를 지원합니다. 테스트 러너는 Bash와 Vim 내장 테스트 기능을 사용합니다. Git, LSP 서버, 포매터 등 개별 기능의 선택 의존성은 [SETUP.md](SETUP.md)에 기록합니다.
- 기존 Vimscript 모듈 구조와 `g:wplus_*` 사용자 설정 인터페이스를 유지합니다. 새 모듈은 `plugin/wplus.vim`의 `s:modules`에 의존 순서를 고려해 등록합니다.
- 함수에는 `abort`를 붙이고 변수의 스코프를 명시합니다. 정규식의 매직 모드(`\m`, `\v` 등)와 대소문자 구분(`\C`, `\c` 또는 `=~#`, `=~?`)을 지정해 사용자 옵션의 영향을 피합니다.

## 옵션과 키맵

- 새 `g:wplus_*` 옵션은 `autoload/wplus/health.vim`의 `s:known_options`에 등록합니다. 숫자 옵션의 타입과 범위는 `plugin/wplus.vim`의 `s:validate_config()`에서 검증합니다. 기본값과 설명은 [.vimrc.example](.vimrc.example)과 [docs/config.md](docs/config.md)에 반영합니다.
- 기본 전역 키맵은 Vim 내장 키(`.`, `<C-a>`, `<C-x>`, `<Tab>` 등)를 보존합니다. 기존 VS Code·LSP 호환 키맵은 사용자 선택 옵션으로만 활성화합니다.
- 완결된 키맵이 같은 모드의 다른 키맵 접두사가 되면 `timeoutlen` 지연이 생깁니다. `<leader>ff`, `<leader>fb`처럼 리더 뒤 두 글자 이상으로 구성하고 `wplus#health#shadowed_maps()`를 포함한 키맵 검사를 실행합니다.
- 키맵 변경은 `:WplusKeys`에서 확인하고 관련 항목을 [doc/wplus.txt](doc/wplus.txt), [.vimrc.example](.vimrc.example), [docs/keymaps.md](docs/keymaps.md)에 반영합니다.

## 작업 검색과 팝업

- 팝업을 열 때 작업 목록을 수집합니다. 입력할 때 이름과 별칭으로 필터링하고, 현재 창과 모드에 적용되는 키맵을 표시합니다.
- 팝업에 포커스가 있을 때만 입력을 처리합니다. 검색 문자와 이동 키를 구분하고, 키보드로 검색·선택·취소할 수 있게 합니다. `Esc`는 원래 창과 커서 위치를 복원합니다.
- 등록된 프로젝트 명령과 함수만 실행 대상으로 사용합니다. 실행 직전에 창·버퍼·작업의 유효성을 다시 확인하고 기존 입력·미리보기·확인 절차를 따릅니다.
- 키맵·명령 참조 화면은 명령줄 채우기 동작을 유지합니다. 작업 실행 화면은 `Enter` 안내와 실행 불가 사유를 표시합니다.

## AI 요청의 민감 정보

- 전송 전에 `.env` 계열 파일, 개인 키, 하드코딩된 자격 증명을 차단합니다. 환경 변수 참조(`$ENV_VAR`), 설정 참조(`cfg.key`), 빈 값, 예시용 값은 통과시킵니다.

## 테스트와 검증

기능 추가와 버그 수정은 TDD로 진행합니다. 관찰 가능한 동작을 단정하는 테스트를 추가하고 `./test/run.sh <name>`으로 의도한 실패를 확인한 뒤 구현하고 같은 테스트를 다시 실행합니다.

- `test/test_<name>.vim`의 테스트는 파일 최상위에 들여쓰기 없이 `function! Test_example() abort` 형식으로 선언합니다. 함수 이름에는 영문자·숫자·밑줄을 사용합니다. 러너는 파일마다 `test/vimrc`를 사용하는 별도 Vim 프로세스를 실행합니다.
- 외부 호출은 대역으로 바꾸거나 로컬 픽스처를 사용합니다. AI 요청은 실제 HTTP 없이 페이로드나 전송 차단 여부를 검증합니다. 내부 함수에 직접 접근해야 할 때만 모듈 끝에 `wplus#<module>#_test_<name>()` 테스트 진입점을 둡니다.
- 테스트가 생성한 버퍼와 팝업을 닫고 변경한 옵션과 키맵을 복원합니다. 예시는 [test/README.md](test/README.md)를 참고합니다.

작은 변경은 관련 검증만 실행합니다. 전체 스위트에는 키맵·헬스 테스트가 포함됩니다.

| 변경 범위 | 검증 |
| --- | --- |
| 문서 | `git diff --check`, 변경한 경로·명령·설명과 실제 동작 대조 |
| 기능 추가·버그 수정 | `./test/run.sh <name>`으로 관련 테스트 실행. 공용 로직이나 여러 모듈에 영향이 있으면 `./test/run.sh` 실행 |
| `autoload/`, `plugin/` | `vint --style autoload plugin` |
| 모듈 추가·로드 순서·초기화 변경 | 모듈 로드·`setup()` 점검 |
| 옵션·키맵 | `./test/run.sh keymaps health` |
| 헬스 보고서 UI | `vim -Nu test/vimrc -i NONE -n -c 'WplusHealth'`로 화면 확인 |
| `test/run.sh` | `bash test/test_harness.sh` |
| `install.sh`, `.vimrc.example` | `bash test/test_install.sh` |
| 작업 검색·팝업 동작 | 검색, 실행 대상, 취소, 실행 불가 상태를 테스트하고 좁은 터미널에서 키보드 흐름을 확인 |

모듈 로드 점검은 `vim -Nu NONE -i NONE -n -es -S test/load_check.vim -c 'qa!'`를 실행합니다. Vim이 정상 종료하고 이번 실행에서 생성된 `load_errors.txt`가 비어 있어야 통과입니다. 자동 검증 절차는 [.github/workflows/lint.yml](.github/workflows/lint.yml)을 참고합니다.
