" wplus/statusline.vim — custom statusline (replaces vim-airline)
" Shows: mode | git branch | filename flags | lsp diagnostics | filetype | pos

if exists('g:autoloaded_wplus_statusline') | finish | endif
let g:autoloaded_wplus_statusline = 1

let g:wplus_statusline_breadcrumbs = get(g:, 'wplus_statusline_breadcrumbs', 1)

" ── mode labels ───────────────────────────────────────────────────────────
let s:mode_map = {
    \ 'n':  'NORMAL',  'no': 'N·OP',   'nov': 'N·OP',
    \ 'v':  'VISUAL',  'V':  'V·LINE', "\<C-v>": 'V·BLOCK',
    \ 's':  'SELECT',  'S':  'S·LINE', "\<C-s>": 'S·BLOCK',
    \ 'i':  'INSERT',  'ic': 'INSERT', 'ix': 'INSERT',
    \ 'R':  'REPLACE', 'Rv': 'V·REPLACE',
    \ 'c':  'COMMAND', 'cv': 'EX',
    \ 't':  'TERMINAL',
    \ }


" ── helpers ───────────────────────────────────────────────────────────────

function! s:mode_hl() abort
    let m = mode()
    if     m ==# 'i' || m ==# 'ic' || m ==# 'ix' | return 'WplusSlInsert'
    elseif m =~# "\\m^[vV\<C-v>]"                    | return 'WplusSlVisual'
    elseif m =~# '\m^[rR]'                           | return 'WplusSlReplace'
    elseif m ==# 'c'                               | return 'WplusSlCommand'
    endif
    return 'WplusSlNormal'
endfunction

function! s:mode_label() abort
    return get(s:mode_map, mode(), mode())
endfunction

function! s:git_branch() abort
    if &buftype !=# '' || empty(expand('%:p'))
        return ''
    endif
    " Uses b:wplus_git_branch cached by gitgutter (or direct HEAD read cached in b:wplus_sl_branch)
    if exists('b:wplus_git_branch') && !empty(b:wplus_git_branch)
        return ' ' . substitute(b:wplus_git_branch, '\m%', '%%', 'g')
    endif
    if has_key(b:, 'wplus_git_root') && has_key(b:, 'wplus_sl_branch')
        return empty(b:wplus_sl_branch) ? '' : ' ' . substitute(b:wplus_sl_branch, '\m%', '%%', 'g')
    endif
    " Fast fallback: read .git/HEAD once and cache on buffer
    if !has_key(b:, 'wplus_git_root')
        let b:wplus_git_root = wplus#util#find_git_root(expand('%:p:h'))
    endif
    let l:root = b:wplus_git_root
    if empty(l:root)
        let b:wplus_sl_branch = ''
        return ''
    endif
    let l:marker = l:root . '/.git'
    if isdirectory(l:marker)
        let l:head = l:marker . '/HEAD'
    elseif filereadable(l:marker)
        let l:gitdir = matchstr(get(readfile(l:marker, '', 1), 0, ''), '\m^gitdir:\s*\zs.*')
        if empty(l:gitdir)
            let b:wplus_sl_branch = ''
            return ''
        endif
        if l:gitdir !~# '\m^\%(/\|[A-Za-z]:[\\/]\)'
            let l:gitdir = l:root . '/' . l:gitdir
        endif
        let l:head = l:gitdir . '/HEAD'
    else
        let b:wplus_sl_branch = ''
        return ''
    endif
    if !filereadable(l:head)
        let b:wplus_sl_branch = ''
        return ''
    endif
    let l:lines = readfile(l:head)
    if empty(l:lines)
        let b:wplus_sl_branch = ''
        return ''
    endif
    let l:line = l:lines[0]
    let l:branch = l:line =~# '\m^ref: ' ? substitute(l:line, '\mref: refs/heads/', '', '') : l:line[:6]
    let b:wplus_sl_branch = l:branch
    return ' ' . substitute(l:branch, '\m%', '%%', 'g')
endfunction

function! s:diagnostics() abort
    let info = get(b:, 'wplus_lsp_diag_counts', {})
    if !empty(info)
        let errs  = get(info, 'error', 0)
        let warns = get(info, 'warning', 0)
        let out = ''
        if errs  > 0 | let out .= '%#WplusSlErr# E:' . errs . ' %#WplusSlMid#' | endif
        if warns > 0 | let out .= '%#WplusSlWarn# W:' . warns . ' %#WplusSlMid#' | endif
        return out
    endif
    " Try coc.nvim diagnostic counts
    if exists('*coc#status')
        let info = get(b:, 'coc_diagnostic_info', {})
        let errs  = get(info, 'error',   0)
        let warns = get(info, 'warning', 0)
        let out = ''
        if errs  > 0 | let out .= '%#WplusSlErr# ✗' . errs . ' %#WplusSlMid#' | endif
        if warns > 0 | let out .= '%#WplusSlWarn# ⚠' . warns . ' %#WplusSlMid#' | endif
        return out
    endif
    return ''
endfunction

function! s:fileflags() abort
    let flags = ''
    if &modified              | let flags .= '[+]'    | endif
    if !&modifiable           | let flags .= '[-]'    | endif
    if &readonly              | let flags .= '[RO]'   | endif
    if &paste                 | let flags .= '[PASTE]' | endif
    return flags
endfunction

function! s:ai_indicator() abort
    if exists('*wplus#ai#http#is_busy') && wplus#ai#http#is_busy()
        return '%#WplusSlWarn# [AI ⟳] %#WplusSlMid#'
    endif
    return ''
endfunction

function! s:breadcrumbs() abort
    if !get(g:, 'wplus_statusline_breadcrumbs', 1) || &buftype !=# '' || &columns < 90
        return ''
    endif
    if !exists('*wplus#lsp#breadcrumb')
        return ''
    endif
    let l:bc = wplus#lsp#breadcrumb(bufnr('%'), line('.'))
    if empty(l:bc)
        return ''
    endif
    let l:bc = wplus#util#fit_display(l:bc, 32)
    return '› ' . substitute(l:bc, '\m%', '%%', 'g') . ' '
endfunction

function! s:lsp_status() abort
    if &buftype !=# ''
        return ''
    endif
    if !exists('*wplus#lsp#status')
        return ''
    endif
    let l:st = wplus#lsp#status()
    let l:state = get(l:st, 'state', 'inactive')
    let l:srv = substitute(get(l:st, 'server', ''), '\m%', '%%', 'g')
    if l:state ==# 'active'
        return '%#WplusSlLspOn# ● LSP:' . (empty(l:srv) ? 'on' : l:srv) . ' %#WplusSlMid#'
    elseif l:state ==# 'starting'
        return '%#WplusSlWarn# ◌ LSP:' . (empty(l:srv) ? 'init' : l:srv) . '… %#WplusSlMid#'
    endif
    return '%#WplusSlRight# ○ LSP:off %#WplusSlMid#'
endfunction

" ── build functions (called via %{} in statusline) ────────────────────────

function! wplus#statusline#active() abort
    let hl  = s:mode_hl()
    let sl  = ''
    let sl .= '%#' . hl . '# ' . s:mode_label() . ' '
    let sl .= '%#WplusSlMid# '
    let branch = s:git_branch()
    if !empty(branch) | let sl .= branch . '  ' | endif
    let sl .= '%f '   " filename relative to cwd
    let sl .= s:breadcrumbs()
    let sl .= s:fileflags()
    let sl .= s:ai_indicator()
    let sl .= '%='    " right-align from here
    if get(g:, 'wplus_keys_enabled', 1) && exists(':WplusActions') == 2
        let l:key = get(g:, 'mapleader', '\') . '?'
        let l:hint = maparg(l:key, 'n') ==# ':WplusActions<CR>' ? keytrans(l:key) : ':WplusActions'
        let sl .= ' ' . substitute(l:hint, '\V%', '%%', 'g') . ' Actions  '
    endif
    let sl .= s:diagnostics()
    let sl .= s:lsp_status()
    let sl .= '%#WplusSlRight# '
    let sl .= '%{&filetype!=""?&filetype:"no ft"}  '
    let sl .= '%{&fileencoding!=""?&fileencoding:&encoding}  '
    let sl .= '%l:%c  %p%% '
    return sl
endfunction

function! wplus#statusline#inactive() abort
    return '%#WplusSlNC# %f %='
endfunction

" ── setup ─────────────────────────────────────────────────────────────────

function! wplus#statusline#setup() abort
    set laststatus=2
    set statusline=%!wplus#statusline#active()
    augroup wplus_statusline
        autocmd!
        autocmd WinEnter,BufEnter * setlocal statusline=%!wplus#statusline#active()
        autocmd WinLeave           * setlocal statusline=%!wplus#statusline#inactive()
        autocmd BufEnter,FocusGained,DirChanged,ShellCmdPost * unlet! b:wplus_sl_branch
        autocmd User WplusGitGutterUpdate redrawstatus
    augroup END
endfunction

function! wplus#statusline#_test_git_branch() abort
    return s:git_branch()
endfunction
