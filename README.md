# vim-wplus

<!--toc:start-->
- [vim-wplus](#vim-wplus)
  - [설치](#설치)
  - [문서](#문서)
  - [모듈 목록](#모듈-목록)
    - [✏️ 편집 강화](#️-편집-강화)
    - [🧭 탐색](#-탐색)
    - [🔀 Git](#-git)
    - [🎨 UI](#-ui)
    - [🛠 코드 도구](#-코드-도구)
    - [🔎 레퍼런스](#-레퍼런스)
    - [🤖 AI](#-ai)
  - [모듈 비활성화](#모듈-비활성화)
  - [대체 플러그인](#대체-플러그인)
  - [라이선스](#라이선스)
<!--toc:end-->

Vim 내장 기능을 기반으로 편집·탐색·Git·코드 도구를 제공하는 모듈형 플러그인입니다. LSP 서버와 포매터 등 기능별 외부 도구는 [설치 가이드](SETUP.md#외부-도구)에서 확인할 수 있습니다.

**요구사항**: Vim 9.1+ (`+job +channel +popupwin +signs +textprop`)

---

## 설치

**새 PC 원커맨드 설치 (권장, 플러그인 매니저 불필요)**:

```bash
# 플러그인 + 기본 설정(.vimrc) + 권장 도구/LSP까지 한 번에 설치 (대화형 확인)
curl -fsSL https://raw.githubusercontent.com/wkqco33/vim-wplus/master/install.sh | bash -s -- --with-rc

# 확인 없이 플러그인 + .vimrc + 외부 도구(ripgrep/ctags) + LSP 서버 일괄 설치
curl -fsSL https://raw.githubusercontent.com/wkqco33/vim-wplus/master/install.sh | bash -s -- --all --yes

# 기존 .vimrc를 유지하고 플러그인만 설치 (외부 도구/LSP 질문 생략: --no-deps)
curl -fsSL https://raw.githubusercontent.com/wkqco33/vim-wplus/master/install.sh | bash -s -- --no-deps
```

> ⚠ `curl | bash` 는 원격 스크립트를 즉시 실행합니다. 내용 검토는 `curl -fsSL … | less` 로 확인 후 실행하세요.
>
> 공식 지원 런타임은 Vim 9.1+입니다. Vim 내장 패키지 경로(`~/.vim/pack/user/start/vim-wplus`)에 설치되므로 `vim-plug` 같은 플러그인 매니저나 별도 `runtimepath` 설정 없이 자동 로드됩니다. (NeoVim 경로 지정은 `--nvim` 옵션을 사용하지만, Vim 전용 팝업/텍스트 속성 기능 때문에 Neovim은 완전 지원되지 않습니다.)

```bash
# pack 직접 설치 (수동)
git clone https://github.com/wkqco33/vim-wplus.git ~/.vim/pack/user/start/vim-wplus
cp ~/.vim/pack/user/start/vim-wplus/.vimrc.example ~/.vimrc
```

```vim
" vim-plug를 이미 사용 중인 경우 (선택)
Plug 'wkqco33/vim-wplus'
```

**빠른 시작**: `.vimrc.example`은 플러그인 매니저 없이 단독으로 동작하며, `~/.vimrc`로 복사하면 기본 옵션과 키 매핑이 바로 적용됩니다.

**명령 팔레트**. `<leader>?` 또는 `:WplusActions`로 열고, `파일 열기`나 `테스트 실행`처럼 작업 이름을 입력한 뒤 `Enter`를 누릅니다. `Tab`으로 키맵·명령·모듈 화면을 둘러보거나 `:WplusKeys`로 현재 키맵을 바로 확인할 수 있습니다.

> 설치 상세 · 문제 해결 → **[SETUP.md](SETUP.md)**

---

## 문서

Vim 안에서는 `:help wplus`로 전체 목차를, `:help wplus-keymaps`로 기본 키와 명령을 확인할 수 있습니다.

| 문서 | 내용 |
|------|------|
| [SETUP.md](SETUP.md) | 설치, 외부 도구, 문제 해결 |
| [docs/modules/editing.md](docs/modules/editing.md) | 편집 강화 모듈 (commentary, surround, pairs …) |
| [docs/modules/navigation.md](docs/modules/navigation.md) | 탐색·파인더 모듈 (finder, explorer, harpoon …) |
| [docs/modules/git.md](docs/modules/git.md) | Git 연동 모듈 (gitgutter, blame, diffview …) |
| [docs/modules/ui.md](docs/modules/ui.md) | UI·시각화 모듈 (statusline, tabline, indent …) |
| [docs/modules/code.md](docs/modules/code.md) | 코드 도구 모듈 (lsp, run, fold, format …) |
| [docs/ai.md](docs/ai.md) | AI 어시스턴트 심화 가이드 |
| [docs/config.md](docs/config.md) | 전체 설정 레퍼런스 |
| [docs/keymaps.md](docs/keymaps.md) | 명령 팔레트와 단축키 확인 |
| [CHANGE_LOG.md](CHANGE_LOG.md) | 변경 이력 |

---

## 모듈 목록

### ✏️ 편집 강화

| 모듈 | 기능 | 핵심 키 |
|------|------|---------|
| `commentary` | 주석 토글 | `<leader>cc`, `gc{motion}` |
| `surround` | 괄호·따옴표 조작 | `ys`, `<leader>ys`, `<leader>vs`, `cs`, `ds` |
| `pairs` | 자동 괄호 완성 | 입력 시 자동 |
| `textobj` | 들여쓰기/인자 텍스트 오브젝트 | `ii`, `ia`, `aa` |
| `multicursor` | 다중 커서 | `<leader>vn` |
| `register` | 레지스터 미리보기 | `<leader>rp`, `<leader>rP` |
| `yankhighlight` | 복사 시각 피드백 | 자동 |
| `editorconfig` | 내장 `.editorconfig` 자동 적용 | 자동 (`:WeditorconfigReload`) |

### 🧭 탐색

| 모듈 | 기능 | 핵심 키 |
|------|------|---------|
| `finder` | 2-Pane 실시간 미리보기·퍼지 파일/버퍼 파인더 | `<leader>ff`, `<leader>fb` |
| `explorer` | 사이드바 파일 탐색기 (Git/진단 배지 · 트리 필터) | `<leader>e`, `/` |
| `harpoon` | 파일 북마크 (최대 4슬롯) | `<leader>ha`, `<leader>h1~4` |
| `history` | 최근 파일 브라우저 | `<leader>fh` |
| `altfile` | 헤더↔소스 전환 | `:A`, `:AV` |
| `bufdelete` | 창 유지 버퍼 삭제 | `<leader>bd` |
| `quickfix` | Quickfix 강화 | `<leader>xq`, `]q` |
| `replace` | 실시간 Diff 미리보기 프로젝트 검색·치환 | `<leader>xR`, `:WgrepReplace` |

### 🔀 Git

| 모듈 | 기능 | 핵심 키 |
|------|------|---------|
| `gitgutter` | Sign 컬럼 diff | 자동 |
| `blame` | 인라인 Git Blame | `:BlamerToggle` |
| `diffview` | Git Diff 뷰어 | `<leader>gd` |
| `gitstatus` | Git 상태·스테이징·미리보기·브랜치·로그 | `:WgitStatus`, `:WgitBranch`, `:WgitLog` |
| `conflict` | Git 충돌 해결 | `:WconflictOurs`, `:WconflictTheirs` |

### 🎨 UI

| 모듈 | 기능 | 핵심 키 |
|------|------|---------|
| `statusline` | 상태바 | 자동 |
| `tabline` | 버퍼 탭라인 | 자동 |
| `indent` | 들여쓰기 가이드 | 자동 |
| `stickyscroll` | 창 상단 스코프 고정 헤더 | 자동 (`:WstickyScrollToggle`) |
| `illuminate` | 심볼 하이라이트 | 자동 |
| `theme` | 내장 테마 7종(다크 5 + 라이트 2) 실시간 미리보기 | `:WplusTheme` |

### 🛠 코드 도구

| 모듈 | 기능 | 핵심 키 |
|------|------|---------|
| `lsp` | C# 등 언어 서버 연동, 심볼 탐색, 인라인 진단, 자동 호버 및 선택형 한국어 번역 | `<leader>ld/lf/ls/lh` |
| `format` | 스마트 포매터 | `<M-F>` |
| `outline` | 코드 아웃라인 | `<leader>o` |
| `fold` | 스마트 폴드 | `<leader>zz` |
| `run` | 코드 실행/빌드/테스트/단일 테스트/태스크 피커 | `<leader>rr/rb/rt/rT`, `:WtestNearest`, `:WrunTask` |
| `terminal` | 다중 터미널 슬롯 전환·목록·토글 | `<leader>tt`, `:WterminalNext`, `:WterminalList` |
| `root` | 프로젝트 루트 감지 | 자동 |
| `session` | 세션 자동 저장 및 수동 복원 | `:WsessionSave`, `:WsessionLoad` |
| `project` | 프로젝트별 설정 | `<leader>pe` |
| `scratch` | 스크래치 버퍼 | `<leader>sc` |
| `marks` | 마크 시각화 | `<leader>ml` |
| `todo` | TODO 관리 | `<leader>ft` |
| `grep` | 프로젝트 검색 및 결과 미리보기 | `<leader>fg`, `:WgrepLive` |
| `health` | 플러그인·환경 진단 보고서 | `:WplusHealth` |
| `largefile` | 대용량 파일 자동 경량 모드 | 자동 |
| `markdown` | Markdown 미리보기 (라이브 서버·스크롤 동기화) | `:WmdPreview`, `:WmdPreviewStop` |
| `undotree` | 내장 실행 취소 히스토리 팝업 | `:WundoTree` |
| `update` | 플러그인 자체 업데이트·확인 | `:WplusUpdate`, `:WplusUpdateCheck` |

### 🔎 레퍼런스

| 모듈 | 기능 | 핵심 키 |
|------|------|---------|
| `keys` | 작업 검색·실행, 런타임 키맵·명령·모듈 레퍼런스 | `<leader>?` |

### 🤖 AI

| 모듈 | 기능 | 핵심 키 |
|------|------|---------|
| `ai` | Ghost Text · AI 채팅 · 인라인 편집 · 커밋 메시지 | `<leader>at`, `:WaiChat`, `:WaiEdit`, `<leader>ac` |

> AI 상세 설정 → **[docs/ai.md](docs/ai.md)**

---

## 모듈 비활성화

```vim
" plugin/wplus.vim 로드 전에 선언
let g:wplus_blame_enabled   = 0
let g:wplus_indent_enabled  = 0
let g:wplus_ai_enabled      = 0
" 패턴: g:wplus_<모듈명>_enabled = 0
```

---

## 대체 플러그인

| 모듈 | 대체 플러그인 |
|------|--------------|
| `commentary` | tpope/vim-commentary |
| `surround` | tpope/vim-surround |
| `pairs` | jiangmiao/auto-pairs |
| `gitgutter` | airblade/vim-gitgutter |
| `blame` | APZelos/blamer.nvim |
| `statusline` | vim-airline / lightline |
| `finder` | junegunn/fzf.vim |
| `explorer` | preservim/nerdtree |
| `lsp` | yegappan/lsp |
| `multicursor` | mg979/vim-visual-multi |
| `outline` | preservim/tagbar |
| `diffview` | sindrets/diffview.nvim |
| `session` | tpope/vim-obsession |
| `harpoon` | ThePrimeagen/harpoon |
| `marks` | chentoast/marks.nvim |
| `run` | skywind3000/asyncrun.vim |
| `fold` | kevinhwang91/nvim-ufo |

---

## 라이선스

[MIT License](LICENSE) © 2026 wkqco33
