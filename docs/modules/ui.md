# UI·시각화 모듈

> [← README](../../README.md) · [전체 단축키](../keymaps.md) · [설정 레퍼런스](../config.md)

---

## statusline — 상태바

```
 NORMAL  main  src/main.go › main [+]      ● LSP:gopls E:1 W:2   go  UTF-8   42:10  85%
```

상태바에는 모드, Git 브랜치, 파일명, 수정·읽기 전용 표시, LSP 연결 상태와 진단 수, 파일타입, 인코딩, 커서 위치가 표시됩니다. 너비가 90열 이상이고 언어 서버가 문서 심볼을 제공하면 현재 함수·클래스 경로도 표시합니다.

심볼 경로 표시를 끄려면 `let g:wplus_statusline_breadcrumbs = 0`을 설정하세요.

---

## tabline — 버퍼 탭라인

열려 있는 버퍼를 상단 탭라인에 번호와 함께 표시합니다.

```
  1 init.vim   2 wplus.vim ● 3 README.md
```

`●` 표시: 저장되지 않은 버퍼

---

## indent — 들여쓰기 가이드

들여쓰기 레벨마다 세로선을 표시합니다 (conceal 기반).

```vim
let g:wplus_indent_char       = '▏'
let g:wplus_indent_ft_exclude = ['help', 'nerdtree', 'undotree', 'tagbar']
```

---

## illuminate — 심볼 하이라이트

커서 아래 단어와 동일한 심볼을 버퍼 내에서 자동으로 하이라이트합니다.

```vim
let g:wplus_illuminate_delay    = 200
let g:wplus_illuminate_ft_block = ['help', 'nerdtree']
```

---

## theme — 내장 전용 테마 및 통합 하이라이트 관리

내장 다크 테마는 `github-dark`, `gruvbox`, `tokyonight`, `catppuccin`, `nord`이며, 라이트 테마는 `github-light`, `gruvbox-light`입니다.
선택한 테마 팔레트에 맞춰 Vim UI·구문 강조와 모든 `Wplus*` 전용 하이라이트(상태바, 탭라인, GitGutter, 진단, AI 제안 등)가 일관되게 조율됩니다.

```vim
" Set the startup theme. Use 'default' to keep the current colorscheme.
let g:wplus_theme      = 'github-dark'
let g:wplus_theme_auto = 1
```

Vim에서 `:WplusTheme`을 실행하면 선택 팝업이 열립니다. 항목을 이동하며 미리 보고, `Enter`로 적용하거나 `Esc`로 이전 테마를 복원합니다.

```vim
:WplusTheme github-dark     " 또는 :colorscheme wplus-github-dark
:WplusTheme gruvbox
:WplusTheme tokyonight
:WplusTheme catppuccin
:WplusTheme nord
:WplusTheme github-light
:WplusTheme gruvbox-light
```

---

## stickyscroll — 상단 스코프 고정 (Sticky Scroll)

창 상단 위로 스크롤된 현재 클래스·함수 선언 헤더를 `popupwin` 오버레이로 고정 표시합니다. LSP `DocumentSymbol`이 있으면 우선 사용하고, 없으면 들여쓰기와 선언 패턴을 기반으로 추출합니다. 커서가 창 상단과 가까워 충돌할 위치에서는 자동으로 줄 수를 줄이거나 숨깁니다.

| 명령 | 동작 |
|---|---|
| `:WstickyScrollToggle` | Sticky Scroll 표시 토글 |

```vim
let g:wplus_stickyscroll_enabled   = 1   " 활성화 (기본 1)
let g:wplus_stickyscroll_max_lines = 3   " 상단 고정 최대 줄 수 (1~10)
```
