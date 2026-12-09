# UI·시각화 모듈

> [← README](../../README.md) · [전체 단축키](../keymaps.md) · [설정 레퍼런스](../config.md)

---

## statusline — 상태바

```
 NORMAL  main  src/main.go  [+]      E:1 W:2   go  UTF-8   42:10  85%
```

표시 항목: 모드 · git 브랜치 · 파일명 · 수정/RO 플래그 · LSP 진단 수 · filetype · 인코딩 · 커서 위치 · 스크롤 %

별도 설정 없이 자동으로 활성화됩니다.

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

외부 플러그인 없이 바로 쓸 수 있는 내장 컬러스킴 5종(`github-dark`, `gruvbox`, `tokyonight`, `catppuccin`, `nord`)을 제공합니다.
선택한 테마 팔레트에 맞춰 Vim UI·구문 강조와 모든 `Wplus*` 전용 하이라이트(상태바, 탭라인, GitGutter, 진단, AI 제안 등)가 일관되게 조율됩니다.

```vim
" 내장 테마 선택: 'default' | 'github-dark' | 'gruvbox' | 'tokyonight' | 'catppuccin' | 'nord'
let g:wplus_theme      = 'github-dark'
let g:wplus_theme_auto = 1
```

런타임에서 바로 전환할 수도 있습니다:

```vim
:WplusTheme github-dark     " 또는 :colorscheme wplus-github-dark
:WplusTheme gruvbox
:WplusTheme tokyonight
:WplusTheme catppuccin
:WplusTheme nord
:WplusTheme                 " 현재 테마 및 사용 가능한 테마 목록 표시
```
