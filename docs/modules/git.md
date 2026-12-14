# Git 연동 모듈

> [← README](../../README.md) · [전체 단축키](../keymaps.md) · [설정 레퍼런스](../config.md)

---

## gitgutter — Sign 컬럼 diff

git 변경사항을 sign 컬럼에 실시간 표시 (비동기).

| 기호 | 의미 |
| ------ | ------ |
| `┃` (녹색) | 추가된 줄 |
| `┃` (노란색) | 수정된 줄 |
| `▁` (빨간색) | 삭제된 줄 |

파일을 읽거나 저장할 때, 삽입 모드를 종료할 때 비동기로 갱신됩니다.

| 키 / 명령 | 동작 |
| ----------- | ------ |
| `]h` / `[h` | 다음/이전 hunk 이동 |
| `<leader>hp` | 커서 위치 hunk 미리보기 |
| `<leader>hs` | 커서 위치 hunk 스테이징 |
| `<leader>hr` / `:WplusGitRevertHunk` | 커서 위치 hunk 원복 |

스테이징과 원복은 파일에 저장된 변경 중 현재 인덱스와 차이가 있는 구간에 적용되며, 이미 스테이징한 내용은 유지됩니다.

```vim
let g:wplus_gitgutter_sign_add    = '┃'
let g:wplus_gitgutter_sign_change = '┃'
let g:wplus_gitgutter_sign_delete = '▁'
```

---

## blame — 인라인 Git Blame

커서가 있는 줄 끝에 커밋 정보를 흐린 색으로 표시합니다 (text-property 기반, 비동기).

| 키 / 명령 | 동작 |
|-----------|------|
| `:BlamerToggle` | blame 표시 켜기/끄기 |

```vim
let g:wplus_blame_delay       = 500                      " 표시까지 지연 (ms)
let g:wplus_blame_prefix      = '   '                    " 줄 끝 앞 여백
let g:wplus_blame_template    = '<author>, <date> • <summary>'
let g:wplus_blame_date_format = '%y/%m/%d'
```

템플릿 변수: `<author>`, `<date>`, `<summary>`, `<hash>`

---

## diffview — Git Diff 뷰어

현재 파일 또는 저장소 전체의 Git 변경사항을 확인합니다. 첫 커밋 전에는 빈 트리와 비교해 Git이 추적하는 변경을 보여줍니다. Git 명령이 실패하면 뷰어에 오류가 표시됩니다.

| 키 / 명령 | 동작 |
| ----------- | ------ |
| `<leader>gd` | 현재 파일의 Git Diff 열기 |
| `<leader>gD` | 저장소 전체의 Git Diff 열기 |
| `:WdiffviewStaged` | 현재 파일에서 스테이징한 변경사항 열기 |
| `q` | Diff 뷰어 닫기 |

> `]h` / `[h` hunk 이동은 gitgutter 모듈이 담당합니다 (diffview는 순수 뷰어).

---

## gitstatus — 변경사항, 브랜치, 커밋 로그

| 명령 | 동작 |
| --- | --- |
| `:WgitStatus` | 저장소의 변경 파일과 스테이징 상태 표시 |
| `:WgitBranch` | 로컬 브랜치를 선택해 전환. `+ Create new branch...`로 브랜치를 만들어 이동 |
| `:WgitLog [개수]` | 최근 커밋 목록 열기 (기본 50개). 커밋을 선택하면 diff 표시 |

`:WgitStatus`에서 `j`/`k` 또는 위/아래 화살표로 파일을 선택합니다.

| 키 | 동작 |
| --- | --- |
| `p` | diff 미리보기 켜기/끄기. 스테이징된 항목에는 인덱스의 diff, 추적되지 않는 파일에는 파일 내용 표시 |
| `s` 또는 `Space` | 선택 파일 스테이징 또는 해제 |
| `d` | 선택 파일의 전체 diff 뷰어 열기 |
| `Enter` | 선택 파일 열기 |
| `X` | 확인 후 변경 폐기. 추적 파일은 스테이징한 변경까지 되돌리고, 추적되지 않는 파일은 삭제 |
| `c` | 스테이징한 변경으로 AI 커밋 메시지 요청 (`:WaiCommitMsg`) |
| `r` | 상태 갱신 |
| `q` 또는 `Esc` | 닫기 |

---

## conflict — Git 충돌 해결

Git merge 충돌(`<<<<<<<`, `=======`, `>>>>>>>`)을 시각적으로 감지하고 해결합니다.

| 명령 | 동작 |
| ------ | ------ |
| `:WconflictNext` | 다음 충돌로 이동 |
| `:WconflictPrev` | 이전 충돌로 이동 |
| `:WconflictOurs` | ours(HEAD) 버전 선택 |
| `:WconflictTheirs` | theirs(incoming) 버전 선택 |
| `:WconflictBoth` | 둘 다 선택 (ours + theirs) |

```vim
let g:wplus_conflict_auto_highlight = 1   " 충돌 영역 자동 강조
```

**키 매핑 예시:**

```vim
nnoremap <leader>cn :WconflictNext<CR>
nnoremap <leader>co :WconflictOurs<CR>
nnoremap <leader>ct :WconflictTheirs<CR>
nnoremap <leader>cb :WconflictBoth<CR>
```
