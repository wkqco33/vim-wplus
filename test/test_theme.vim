" test/test_theme.vim — Test theme and highlight group definitions

let s:groups = [
    \ 'WplusAISuggest',
    \ 'WplusBlameText',
    \ 'WplusConflictMarker',
    \ 'WplusExplorerRoot',
    \ 'WplusExplorerDir',
    \ 'WplusExplorerDirOpen',
    \ 'WplusGGAdd',
    \ 'WplusGGChange',
    \ 'WplusGGDelete',
    \ 'WplusIlluminate',
    \ 'WplusIndentGuide',
    \ 'WplusDiagError',
    \ 'WplusDiagWarn',
    \ 'WplusDiagInfo',
    \ 'WplusDiagHint',
    \ 'WplusMarkSign',
    \ 'WplusMultiCursor',
    \ 'WplusOutlineHeader',
    \ 'WplusOutlineKind',
    \ 'WplusRegBorder',
    \ 'WplusSlNormal',
    \ 'WplusSlInsert',
    \ 'WplusSlVisual',
    \ 'WplusSlReplace',
    \ 'WplusSlCommand',
    \ 'WplusSlMid',
    \ 'WplusSlRight',
    \ 'WplusSlNC',
    \ 'WplusSlErr',
    \ 'WplusSlWarn',
    \ 'WplusTabSel',
    \ 'WplusTabNormal',
    \ 'WplusTabFill',
    \ 'WplusTabModSel',
    \ 'WplusTabModNorm',
    \ 'WplusTodo',
    \ 'WplusFixme',
    \ 'WplusNote',
    \ 'WplusYankHL',
    \ ]

function! Test_theme_groups_exist_after_colorscheme() abort
    call wplus#theme#setup()
    
    " Switch colorscheme to trigger ColorScheme event
    silent! colorscheme blue
    
    for l:g in s:groups
        call assert_true(hlexists(l:g), 'Group missing: ' . l:g)
        let l:id = hlID(l:g)
        let l:trans_id = synIDtrans(l:id)
        let l:fg = synIDattr(l:trans_id, 'fg')
        let l:bg = synIDattr(l:trans_id, 'bg')
        let l:link = synIDattr(l:id, 'linkto')
        let l:name = synIDattr(l:trans_id, 'name')
        call assert_true(l:fg !=# '' || l:bg !=# '' || l:link !=# '' || l:name !=# '',
            \ 'Group has no color or link attribute: ' . l:g)
    endfor
endfunction

function! Test_theme_user_override_preserved() abort
    set termguicolors
    call wplus#theme#setup()
    highlight WplusGGAdd guifg=#ff0000
    call wplus#theme#apply()
    let l:fg = synIDattr(synIDtrans(hlID('WplusGGAdd')), 'fg')
    call assert_equal('#ff0000', l:fg)
endfunction

function! Test_theme_list_contains_builtin_themes() abort
    let l:themes = wplus#theme#list()
    for l:name in ['default', 'github-dark', 'gruvbox', 'tokyonight', 'catppuccin', 'nord']
        call assert_true(index(l:themes, l:name) >= 0, 'Missing theme: ' . l:name)
    endfor
endfunction

function! Test_theme_use_applies_colorscheme_and_wplus_groups() abort
    set termguicolors
    call wplus#theme#setup()
    let l:expected_bg = {
        \ 'github-dark': '#0d1117',
        \ 'gruvbox': '#282828',
        \ 'tokyonight': '#1a1b26',
        \ 'catppuccin': '#1e1e2e',
        \ 'nord': '#2e3440',
        \ }
    for [l:name, l:bg] in items(l:expected_bg)
        call wplus#theme#use(l:name)
        call assert_equal('wplus-' . l:name, get(g:, 'colors_name', ''), 'colors_name mismatch for ' . l:name)
        call assert_equal(l:bg, tolower(synIDattr(synIDtrans(hlID('Normal')), 'bg#')), 'Normal bg mismatch for ' . l:name)
        for l:syn in ['Comment', 'Keyword', 'String', 'Function', 'Type', 'Pmenu', 'Visual', 'Search', 'Conceal']
            call assert_true(hlexists(l:syn), l:name . ' missing syntax group: ' . l:syn)
        endfor
        call assert_equal('', synIDattr(synIDtrans(hlID('Conceal')), 'bg#'),
            \ l:name . ' Conceal must have transparent background')
        for l:g in s:groups
            call assert_true(hlexists(l:g), l:name . ' missing wplus group: ' . l:g)
        endfor
    endfor
endfunction

function! Test_theme_command_and_completion() abort
    call wplus#theme#setup()
    call assert_equal(2, exists(':WplusTheme'))
    let l:cand = wplus#theme#complete('git', 'WplusTheme git', 14)
    call assert_equal(['github-dark', 'github-light'], l:cand)
endfunction

function! Test_theme_setup_respects_g_wplus_theme() abort
    set termguicolors
    let l:saved = get(g:, 'wplus_theme', 'default')
    try
        let g:wplus_theme = 'github-dark'
        call wplus#theme#setup()
        call assert_equal('wplus-github-dark', get(g:, 'colors_name', ''))
    finally
        let g:wplus_theme = l:saved
    endtry
endfunction

function! Test_theme_unknown_name_does_not_crash() abort
    set termguicolors
    call wplus#theme#use('github-dark')
    let l:before = get(g:, 'colors_name', '')
    call assert_false(wplus#theme#use('nonexistent-theme-xyz'))
    call assert_equal(l:before, get(g:, 'colors_name', ''))
endfunction

function! Test_theme_light_presets_set_light_background() abort
    set termguicolors
    call wplus#theme#setup()
    let l:expected = {
        \ 'github-light': '#ffffff',
        \ 'gruvbox-light': '#fbf1c7',
        \ }
    for [l:name, l:bg] in items(l:expected)
        call assert_true(index(wplus#theme#list(), l:name) >= 0, 'Missing light theme: ' . l:name)
        call wplus#theme#use(l:name)
        call assert_equal('light', &background, 'Expected light background for ' . l:name)
        call assert_equal('wplus-' . l:name, get(g:, 'colors_name', ''))
        call assert_equal(l:bg, tolower(synIDattr(synIDtrans(hlID('Normal')), 'bg#')))
        call assert_equal('', synIDattr(synIDtrans(hlID('Conceal')), 'bg#'))
    endfor
    call wplus#theme#use('github-dark')
endfunction

function! Test_theme_picker_live_preview_cancel_and_confirm() abort
    if !exists('*popup_create') | return | endif
    set termguicolors
    call wplus#theme#setup()
    call wplus#theme#use('github-dark')

    " Open picker, move down to preview next theme, then Esc to restore
    let l:winid = wplus#theme#pick()
    call assert_true(l:winid > 0)
    call wplus#theme#_filter(l:winid, 'j')
    call assert_notequal('wplus-github-dark', get(g:, 'colors_name', ''))
    call wplus#theme#_filter(l:winid, "\<Esc>")
    call assert_equal('wplus-github-dark', get(g:, 'colors_name', ''))

    " Open picker, move down, then Enter to confirm
    let l:winid2 = wplus#theme#pick()
    call wplus#theme#_filter(l:winid2, 'j')
    let l:previewed = get(g:, 'colors_name', '')
    call wplus#theme#_filter(l:winid2, "\<CR>")
    call assert_equal(l:previewed, get(g:, 'colors_name', ''))
    call wplus#theme#use('github-dark')
endfunction
