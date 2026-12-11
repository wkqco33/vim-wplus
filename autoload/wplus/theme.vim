" wplus/theme.vim — Unified theme and highlight management

if exists('g:autoloaded_wplus_theme') | finish | endif
let g:autoloaded_wplus_theme = 1

let g:wplus_theme_auto = get(g:, 'wplus_theme_auto', get(g:, 'wplus_colorscheme_auto', get(g:, 'wplus_colorscheme_auto_detect', 1)))

" Module-registered group definitions: { group_name: spec_dict_or_string }
let s:registered_groups = {}

function! s:hl(group, fg, bg, attr) abort
    let l:parts = ['highlight', a:group]
    if !empty(a:fg)
        call add(l:parts, 'guifg=' . a:fg[0])
        call add(l:parts, 'ctermfg=' . a:fg[1])
    else
        call add(l:parts, 'guifg=NONE ctermfg=NONE')
    endif
    if !empty(a:bg)
        call add(l:parts, 'guibg=' . a:bg[0])
        call add(l:parts, 'ctermbg=' . a:bg[1])
    else
        call add(l:parts, 'guibg=NONE ctermbg=NONE')
    endif
    if !empty(a:attr)
        call add(l:parts, 'gui=' . a:attr . ' cterm=' . a:attr)
    else
        call add(l:parts, 'gui=NONE cterm=NONE')
    endif
    execute join(l:parts, ' ')
endfunction

function! s:fg_spec(color) abort
    return 'guifg=' . a:color[0] . ' ctermfg=' . a:color[1]
endfunction

function! s:bg_spec(color) abort
    return 'guibg=' . a:color[0] . ' ctermbg=' . a:color[1]
endfunction

function! wplus#theme#list() abort
    return ['default'] + wplus#theme#palettes#names()
endfunction

function! wplus#theme#complete(arglead, cmdline, cursorpos) abort
    return filter(wplus#theme#list(), {_, v -> stridx(v, a:arglead) == 0})
endfunction

function! wplus#theme#load_colorscheme(name) abort
    let l:p = wplus#theme#palettes#get(a:name)
    if empty(l:p)
        call wplus#util#warn_msg('theme', 'Unknown built-in theme: ' . a:name)
        return 0
    endif

    highlight clear
    if exists('syntax_on')
        syntax reset
    endif
    execute 'set background=' . get(l:p, 'bg_mode', 'dark')
    let g:colors_name = 'wplus-' . a:name

    " ── Core UI ───────────────────────────────────────────────────────────
    call s:hl('Normal',        l:p.fg,        l:p.bg,        '')
    call s:hl('NormalNC',      l:p.fg,        l:p.bg,        '')
    call s:hl('EndOfBuffer',   l:p.bg_alt,    l:p.bg,        '')
    call s:hl('NonText',       l:p.fg_subtle, [],            '')
    call s:hl('SpecialKey',    l:p.fg_subtle, [],            '')
    call s:hl('Whitespace',    l:p.fg_subtle, [],            '')
    call s:hl('Conceal',       l:p.fg_subtle, [],            '')
    call s:hl('CursorLine',    [],            l:p.bg_alt,    '')
    call s:hl('CursorColumn',  [],            l:p.bg_alt,    '')
    call s:hl('ColorColumn',   [],            l:p.bg_alt,    '')
    call s:hl('LineNr',        l:p.fg_subtle, l:p.bg,        '')
    call s:hl('CursorLineNr',  l:p.yellow,    l:p.bg_alt,    'bold')
    call s:hl('SignColumn',    l:p.fg_muted,  l:p.bg,        '')
    call s:hl('FoldColumn',    l:p.fg_subtle, l:p.bg,        '')
    call s:hl('Folded',        l:p.fg_muted,  l:p.bg_alt,    'italic')
    call s:hl('VertSplit',     l:p.border,    l:p.bg,        '')
    call s:hl('Visual',        [],            l:p.bg_visual, '')
    call s:hl('VisualNOS',     [],            l:p.bg_visual, '')
    call s:hl('Search',        l:p.bg,        l:p.yellow,    '')
    call s:hl('IncSearch',     l:p.bg,        l:p.orange,    'bold')
    call s:hl('CurSearch',     l:p.bg,        l:p.orange,    'bold')
    call s:hl('MatchParen',    l:p.orange,    l:p.bg_sel,    'bold')
    call s:hl('Pmenu',         l:p.fg,        l:p.bg_float,  '')
    call s:hl('PmenuSel',      l:p.fg,        l:p.bg_visual, 'bold')
    call s:hl('PmenuSbar',     [],            l:p.bg_alt,    '')
    call s:hl('PmenuThumb',    [],            l:p.border,    '')
    call s:hl('StatusLine',    l:p.fg,        l:p.bg_alt,    '')
    call s:hl('StatusLineNC',  l:p.fg_muted,  l:p.bg_alt,    '')
    call s:hl('TabLine',       l:p.fg_muted,  l:p.bg_alt,    '')
    call s:hl('TabLineFill',   l:p.fg_muted,  l:p.bg_alt,    '')
    call s:hl('TabLineSel',    l:p.bg,        l:p.blue,      'bold')
    call s:hl('Title',         l:p.blue,      [],            'bold')
    call s:hl('Directory',     l:p.blue,      [],            '')
    call s:hl('ErrorMsg',      l:p.red,       [],            'bold')
    call s:hl('WarningMsg',    l:p.yellow,    [],            'bold')
    call s:hl('MoreMsg',       l:p.green,     [],            '')
    call s:hl('ModeMsg',       l:p.fg,        [],            'bold')
    call s:hl('Question',      l:p.cyan,      [],            '')
    call s:hl('QuickFixLine',  l:p.fg,        l:p.bg_sel,    'bold')
    call s:hl('WildMenu',      l:p.bg,        l:p.blue,      'bold')

    " ── Diff & Spell ──────────────────────────────────────────────────────
    call s:hl('DiffAdd',       [],            l:p.diff_add,    '')
    call s:hl('DiffChange',    [],            l:p.diff_change, '')
    call s:hl('DiffDelete',    l:p.red,       l:p.diff_delete, '')
    call s:hl('DiffText',      [],            l:p.diff_text,   'bold')
    call s:hl('SpellBad',      l:p.red,       [],              'underline')
    call s:hl('SpellCap',      l:p.yellow,    [],              'underline')
    call s:hl('SpellLocal',    l:p.cyan,      [],              'underline')
    call s:hl('SpellRare',     l:p.purple,    [],              'underline')

    " ── Syntax ────────────────────────────────────────────────────────────
    call s:hl('Comment',       l:p.fg_muted,  [],            'italic')
    call s:hl('Constant',      l:p.blue,      [],            '')
    call s:hl('String',        l:p.cyan,      [],            '')
    call s:hl('Character',     l:p.cyan,      [],            '')
    call s:hl('Number',        l:p.blue,      [],            '')
    call s:hl('Boolean',       l:p.blue,      [],            '')
    call s:hl('Float',         l:p.blue,      [],            '')
    call s:hl('Identifier',    l:p.fg,        [],            '')
    call s:hl('Function',      l:p.purple,    [],            '')
    call s:hl('Statement',     l:p.red,       [],            '')
    call s:hl('Conditional',   l:p.red,       [],            '')
    call s:hl('Repeat',        l:p.red,       [],            '')
    call s:hl('Label',         l:p.red,       [],            '')
    call s:hl('Operator',      l:p.red,       [],            '')
    call s:hl('Keyword',       l:p.red,       [],            '')
    call s:hl('Exception',     l:p.red,       [],            '')
    call s:hl('PreProc',       l:p.red,       [],            '')
    call s:hl('Include',       l:p.red,       [],            '')
    call s:hl('Define',        l:p.purple,    [],            '')
    call s:hl('Macro',         l:p.purple,    [],            '')
    call s:hl('Type',          l:p.orange,    [],            '')
    call s:hl('StorageClass',  l:p.red,       [],            '')
    call s:hl('Structure',     l:p.orange,    [],            '')
    call s:hl('Typedef',       l:p.orange,    [],            '')
    call s:hl('Special',       l:p.blue,      [],            '')
    call s:hl('SpecialChar',   l:p.orange,    [],            '')
    call s:hl('Tag',           l:p.green,     [],            '')
    call s:hl('Delimiter',     l:p.fg_muted,  [],            '')
    call s:hl('Underlined',    l:p.blue,      [],            'underline')
    call s:hl('Ignore',        l:p.fg_subtle, [],            '')
    call s:hl('Error',         l:p.red,       [],            'bold')
    call s:hl('Todo',          l:p.bg,        l:p.yellow,    'bold')

    call wplus#theme#apply()
    return 1
endfunction

let s:picker = {'winid': -1, 'items': [], 'idx': 0, 'orig_theme': '', 'orig_colors': '', 'orig_bg': ''}

function! s:picker_render() abort
    if s:picker.winid == -1 || empty(popup_getpos(s:picker.winid)) | return | endif
    let l:lines = [' Select Theme (j/k move, Enter apply, Esc cancel)']
    call add(l:lines, ' ' . repeat('─', 46))
    for l:i in range(len(s:picker.items))
        let l:prefix = l:i == s:picker.idx ? ' > ' : '   '
        let l:tag = s:picker.items[l:i] ==# s:picker.orig_theme ? ' (current)' : ''
        call add(l:lines, l:prefix . s:picker.items[l:i] . l:tag)
    endfor
    call popup_settext(s:picker.winid, l:lines)
    call win_execute(s:picker.winid, 'call cursor(' . (3 + s:picker.idx) . ', 1)')
endfunction

function! s:picker_close(restore) abort
    if s:picker.winid != -1 && !empty(popup_getpos(s:picker.winid))
        call popup_close(s:picker.winid)
    endif
    let s:picker.winid = -1
    if a:restore
        let g:wplus_theme = s:picker.orig_theme
        execute 'set background=' . s:picker.orig_bg
        if !empty(s:picker.orig_colors)
            silent! execute 'colorscheme ' . s:picker.orig_colors
        else
            silent! colorscheme default
        endif
        call wplus#theme#apply()
    endif
endfunction

function! wplus#theme#_filter(winid, key) abort
    if a:winid != s:picker.winid | return 0 | endif
    if a:key ==# "\<Esc>" || a:key ==# 'q' || a:key ==# "\<C-c>"
        call s:picker_close(1)
        return 1
    elseif a:key ==# "\<CR>"
        let l:chosen = s:picker.items[s:picker.idx]
        call s:picker_close(0)
        call wplus#theme#use(l:chosen)
        call wplus#util#info_msg('theme', 'Applied theme: ' . l:chosen)
        return 1
    elseif a:key ==# 'j' || a:key ==# "\<Down>" || a:key ==# "\<C-n>"
        let s:picker.idx = (s:picker.idx + 1) % len(s:picker.items)
        call wplus#theme#use(s:picker.items[s:picker.idx])
        call s:picker_render()
        return 1
    elseif a:key ==# 'k' || a:key ==# "\<Up>" || a:key ==# "\<C-p>"
        let s:picker.idx = (s:picker.idx - 1 + len(s:picker.items)) % len(s:picker.items)
        call wplus#theme#use(s:picker.items[s:picker.idx])
        call s:picker_render()
        return 1
    endif
    return 1
endfunction

function! wplus#theme#pick() abort
    if !exists('*popup_create')
        let l:cur = get(g:, 'wplus_theme', 'default')
        call wplus#util#info_msg('theme', 'Current: ' . l:cur . ' | Available: ' . join(wplus#theme#list(), ', '))
        return -1
    endif
    call s:picker_close(0)
    let l:items = wplus#theme#list()
    let l:cur = get(g:, 'wplus_theme', 'default')
    let l:idx = max([0, index(l:items, l:cur)])
    let s:picker = {
        \ 'winid': -1,
        \ 'items': l:items,
        \ 'idx': l:idx,
        \ 'orig_theme': l:cur,
        \ 'orig_colors': get(g:, 'colors_name', ''),
        \ 'orig_bg': &background,
        \ }
    let l:maxw = max([20, min([56, &columns - 4])])
    let l:minw = min([50, l:maxw])
    let l:maxh = max([4, min([len(l:items) + 2, &lines - 4])])
    let s:picker.winid = popup_create([], wplus#util#popup_options({
        \ 'title': ' wplus theme ',
        \ 'pos': 'center',
        \ 'minwidth': l:minw,
        \ 'maxwidth': l:maxw,
        \ 'minheight': l:maxh,
        \ 'maxheight': l:maxh,
        \ 'cursorline': 1,
        \ 'filter': 'wplus#theme#_filter',
        \ 'mapping': 0,
        \ }))
    call s:picker_render()
    return s:picker.winid
endfunction

function! wplus#theme#use(name) abort
    let l:name = trim(a:name)
    if empty(l:name)
        call wplus#theme#pick()
        return 1
    endif
    let l:normalized = substitute(l:name, '\m^wplus-', '', '')
    if l:normalized ==# 'default'
        let g:wplus_theme = 'default'
        silent! colorscheme default
        call wplus#theme#apply()
        return 1
    endif
    if empty(wplus#theme#palettes#get(l:normalized))
        call wplus#util#warn_msg('theme', 'Unknown theme: ' . l:name . ' (available: ' . join(wplus#theme#list(), ', ') . ')')
        return 0
    endif
    let g:wplus_theme = l:normalized
    execute 'colorscheme wplus-' . l:normalized
    return 1
endfunction

function! wplus#theme#setup() abort
    command! -nargs=? -complete=customlist,wplus#theme#complete WplusTheme call wplus#theme#use(<q-args>)

    let l:configured = get(g:, 'wplus_theme', 'default')
    let l:normalized = substitute(l:configured, '\m^wplus-', '', '')
    if !empty(l:normalized) && l:normalized !=# 'default'
        if !empty(wplus#theme#palettes#get(l:normalized))
            call wplus#theme#use(l:normalized)
        endif
    endif

    if !g:wplus_theme_auto | return | endif

    augroup WplusTheme
        autocmd!
        autocmd ColorScheme,VimEnter * call wplus#theme#apply()
    augroup END

    call wplus#theme#apply()
endfunction

function! wplus#theme#register(groups) abort
    call extend(s:registered_groups, a:groups)
    call wplus#theme#apply()
endfunction

function! s:is_dark() abort
    return &background !=# 'light'
endfunction

function! s:active_builtin_palette() abort
    let l:cs = get(g:, 'colors_name', '')
    if l:cs =~# '\m^wplus-'
        return wplus#theme#palettes#get(strpart(l:cs, 6))
    endif
    return {}
endfunction

function! wplus#theme#apply() abort
    let l:bp = s:active_builtin_palette()
    if !empty(l:bp)
        let l:p = {
            \ 'added':      s:fg_spec(l:bp.green),
            \ 'changed':    s:fg_spec(l:bp.yellow),
            \ 'removed':    s:fg_spec(l:bp.red),
            \ 'error':      s:fg_spec(l:bp.red),
            \ 'warn':       s:fg_spec(l:bp.yellow),
            \ 'info':       s:fg_spec(l:bp.blue),
            \ 'hint':       s:fg_spec(l:bp.fg_muted),
            \ 'subtle':     s:fg_spec(l:bp.fg_subtle),
            \ 'accent':     s:fg_spec(l:bp.yellow),
            \ 'magenta':    s:fg_spec(l:bp.purple),
            \ 'fg_normal':  s:fg_spec(l:bp.fg),
            \ 'fg_muted':   s:fg_spec(l:bp.fg_muted),
            \ 'bg_dark_fg': s:fg_spec(l:bp.bg),
            \ 'bg_mid':     s:bg_spec(l:bp.bg_alt),
            \ 'sel_bg':     s:bg_spec(l:bp.bg_sel),
            \ 'yank_bg':    s:bg_spec(l:bp.bg_visual),
            \ 'yank_fg':    s:fg_spec(l:bp.fg),
            \ 'sl_norm_bg': s:bg_spec(l:bp.blue),
            \ 'sl_ins_bg':  s:bg_spec(l:bp.green),
            \ 'sl_vis_bg':  s:bg_spec(l:bp.purple),
            \ 'sl_rep_bg':  s:bg_spec(l:bp.red),
            \ 'sl_cmd_bg':  s:bg_spec(l:bp.yellow),
            \ 'todo_bg':    s:bg_spec(l:bp.yellow),
            \ 'fixme_bg':   s:bg_spec(l:bp.red),
            \ 'note_bg':    s:bg_spec(l:bp.blue),
            \ 'mc_spec':    'cterm=reverse gui=reverse ' . s:fg_spec(l:bp.bg) . ' ' . s:bg_spec(l:bp.fg),
            \ }
    else
        let l:dark = s:is_dark()
        let l:p = l:dark ? {
            \ 'added':      'guifg=#a3be8c ctermfg=142',
            \ 'changed':    'guifg=#ebcb8b ctermfg=214',
            \ 'removed':    'guifg=#bf616a ctermfg=167',
            \ 'error':      'guifg=#fb4934 ctermfg=167',
            \ 'warn':       'guifg=#fabd2f ctermfg=214',
            \ 'info':       'guifg=#83a598 ctermfg=109',
            \ 'hint':       'guifg=#928374 ctermfg=243',
            \ 'subtle':     'guifg=#504945 ctermfg=238',
            \ 'accent':     'guifg=#fabd2f ctermfg=214',
            \ 'magenta':    'guifg=#d3869b ctermfg=175',
            \ 'fg_normal':  'guifg=#ebdbb2 ctermfg=223',
            \ 'fg_muted':   'guifg=#a89984 ctermfg=246',
            \ 'bg_dark_fg': 'guifg=#282828 ctermfg=0',
            \ 'bg_mid':     'guibg=#3c3836 ctermbg=237',
            \ 'sel_bg':     'guibg=#504945 ctermbg=238',
            \ 'yank_bg':    'guibg=#3a3a3a ctermbg=237',
            \ 'yank_fg':    'guifg=#ffffff ctermfg=15',
            \ 'sl_norm_bg': 'guibg=#fabd2f ctermbg=214',
            \ 'sl_ins_bg':  'guibg=#83a598 ctermbg=109',
            \ 'sl_vis_bg':  'guibg=#d3869b ctermbg=175',
            \ 'sl_rep_bg':  'guibg=#fb4934 ctermbg=167',
            \ 'sl_cmd_bg':  'guibg=#b8bb26 ctermbg=142',
            \ 'todo_bg':    'guibg=#fabd2f ctermbg=214',
            \ 'fixme_bg':   'guibg=#fb4934 ctermbg=167',
            \ 'note_bg':    'guibg=#83a598 ctermbg=109',
            \ 'mc_spec':    'cterm=reverse gui=reverse guifg=#282828 guibg=#ebdbb2 ctermfg=235 ctermbg=223',
            \ } : {
            \ 'added':      'guifg=#3d7e2f ctermfg=28',
            \ 'changed':    'guifg=#d79921 ctermfg=166',
            \ 'removed':    'guifg=#c6412b ctermfg=160',
            \ 'error':      'guifg=#cc241d ctermfg=160',
            \ 'warn':       'guifg=#b57614 ctermfg=166',
            \ 'info':       'guifg=#076678 ctermfg=24',
            \ 'hint':       'guifg=#7c6f64 ctermfg=59',
            \ 'subtle':     'guifg=#d5c4a1 ctermfg=250',
            \ 'accent':     'guifg=#b57614 ctermfg=166',
            \ 'magenta':    'guifg=#8f3f71 ctermfg=96',
            \ 'fg_normal':  'guifg=#3c3836 ctermfg=237',
            \ 'fg_muted':   'guifg=#7c6f64 ctermfg=243',
            \ 'bg_dark_fg': 'guifg=#282828 ctermfg=0',
            \ 'bg_mid':     'guibg=#ebdbb2 ctermbg=223',
            \ 'sel_bg':     'guibg=#ebdbb2 ctermbg=223',
            \ 'yank_bg':    'guibg=#ffffcc ctermbg=229',
            \ 'yank_fg':    'guifg=#000000 ctermfg=0',
            \ 'sl_norm_bg': 'guibg=#fabd2f ctermbg=214',
            \ 'sl_ins_bg':  'guibg=#83a598 ctermbg=109',
            \ 'sl_vis_bg':  'guibg=#d3869b ctermbg=175',
            \ 'sl_rep_bg':  'guibg=#fb4934 ctermbg=167',
            \ 'sl_cmd_bg':  'guibg=#b8bb26 ctermbg=142',
            \ 'todo_bg':    'guibg=#fabd2f ctermbg=214',
            \ 'fixme_bg':   'guibg=#fb4934 ctermbg=167',
            \ 'note_bg':    'guibg=#83a598 ctermbg=109',
            \ 'mc_spec':    'cterm=reverse gui=reverse guifg=#282828 guibg=#ebdbb2 ctermfg=235 ctermbg=223',
            \ }
    endif

    let l:defaults = {
        \ 'WplusAISuggest': l:p.hint,
        \ 'WplusBlameText': l:p.hint . ' gui=italic',
        \ 'WplusConflictMarker': l:p.error . ' gui=bold',
        \ 'WplusExplorerRoot': 'link Title',
        \ 'WplusExplorerDir': 'link Directory',
        \ 'WplusExplorerDirOpen': 'link Directory',
        \ 'WplusGGAdd': l:p.added,
        \ 'WplusGGChange': l:p.changed,
        \ 'WplusGGDelete': l:p.removed,
        \ 'WplusIlluminate': 'cterm=underline gui=underline ' . l:p.sel_bg,
        \ 'WplusIndentGuide': l:p.subtle,
        \ 'WplusDiagError': l:p.error,
        \ 'WplusDiagWarn': l:p.warn,
        \ 'WplusDiagInfo': l:p.info,
        \ 'WplusDiagHint': l:p.hint,
        \ 'WplusMarkSign': l:p.warn . ' gui=bold',
        \ 'WplusMultiCursor': l:p.mc_spec,
        \ 'WplusOutlineHeader': 'link Title',
        \ 'WplusOutlineKind': 'link Keyword',
        \ 'WplusRegBorder': l:p.subtle,
        \ 'WplusSlNormal': 'gui=bold cterm=bold ' . l:p.bg_dark_fg . ' ' . l:p.sl_norm_bg,
        \ 'WplusSlInsert': 'gui=bold cterm=bold ' . l:p.bg_dark_fg . ' ' . l:p.sl_ins_bg,
        \ 'WplusSlVisual': 'gui=bold cterm=bold ' . l:p.bg_dark_fg . ' ' . l:p.sl_vis_bg,
        \ 'WplusSlReplace': 'gui=bold cterm=bold ' . l:p.bg_dark_fg . ' ' . l:p.sl_rep_bg,
        \ 'WplusSlCommand': 'gui=bold cterm=bold ' . l:p.bg_dark_fg . ' ' . l:p.sl_cmd_bg,
        \ 'WplusSlMid': l:p.fg_normal . ' ' . l:p.bg_mid,
        \ 'WplusSlRight': l:p.fg_muted . ' ' . l:p.bg_mid,
        \ 'WplusSlNC': l:p.hint . ' ' . l:p.bg_mid,
        \ 'WplusSlErr': l:p.error . ' ' . l:p.bg_mid,
        \ 'WplusSlWarn': l:p.warn . ' ' . l:p.bg_mid,
        \ 'WplusSlLspOn': l:p.added . ' ' . l:p.bg_mid,
        \ 'WplusTabSel': 'gui=bold cterm=bold ' . l:p.bg_dark_fg . ' ' . l:p.sl_norm_bg,
        \ 'WplusTabNormal': l:p.hint . ' ' . l:p.bg_mid,
        \ 'WplusTabFill': l:p.hint . ' ' . l:p.bg_mid,
        \ 'WplusTabModSel': 'gui=bold cterm=bold ' . l:p.bg_dark_fg . ' ' . l:p.sl_rep_bg,
        \ 'WplusTabModNorm': l:p.error . ' ' . l:p.bg_mid,
        \ 'WplusTodo': 'gui=bold cterm=bold ' . l:p.todo_bg . ' ' . l:p.bg_dark_fg,
        \ 'WplusFixme': 'gui=bold cterm=bold ' . l:p.fixme_bg . ' ' . l:p.bg_dark_fg,
        \ 'WplusNote': 'gui=bold cterm=bold ' . l:p.note_bg . ' ' . l:p.bg_dark_fg,
        \ 'WplusYankHL': l:p.yank_bg . ' ' . l:p.yank_fg,
        \ }

    " Apply defaults
    for [l:group, l:spec] in items(l:defaults)
        if l:spec =~# '\m^link\s\+'
            let l:target = matchstr(l:spec, '\m^link\s\+\zs.*')
            execute 'highlight default link' l:group l:target
        else
            execute 'highlight default' l:group l:spec
        endif
    endfor

    " Apply module-registered overrides if any
    for [l:group, l:spec] in items(s:registered_groups)
        if l:spec =~# '\m^link\s\+'
            let l:target = matchstr(l:spec, '\m^link\s\+\zs.*')
            execute 'highlight default link' l:group l:target
        else
            execute 'highlight default' l:group l:spec
        endif
    endfor
endfunction
