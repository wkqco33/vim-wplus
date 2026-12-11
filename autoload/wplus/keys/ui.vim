" wplus/keys/ui.vim — Popup UI for the :WplusKeys reference
"
" Split from keys.vim so the collection logic stays pure and testable; the
" stateful shell (popup, selection, filter typing) lives here.

if exists('g:autoloaded_wplus_keys_ui') | finish | endif
let g:autoloaded_wplus_keys_ui = 1

let s:view_titles = {'actions': 'Actions', 'keys': 'Keys', 'commands': 'Commands', 'modules': 'Modules'}

" ── popup UI ──────────────────────────────────────────────────────────────

let s:state = {
    \ 'winid': -1,
    \ 'view': 'keys',
    \ 'group': 'all',
    \ 'query': '',
    \ 'entries': [],
    \ 'filtered': [],
    \ 'selected': 0,
    \ 'height': 20,
    \ 'width': 80,
    \ 'source_win': -1,
    \ 'source_buf': -1,
    \ }

function! s:size_options() abort
    let s:state.width = min([max([&columns - 8, 1]), 120])
    let s:state.height = min([max([&lines - 6, 5]), 24])
    return {
        \ 'minwidth': s:state.width, 'maxwidth': s:state.width,
        \ 'minheight': s:state.height, 'maxheight': s:state.height,
        \ }
endfunction

function! wplus#keys#ui#open(view, query) abort
    let l:view = empty(a:view) ? 'keys' : a:view
    let l:query = a:query
    if index(wplus#keys#views(), l:view) < 0 | let l:view = 'keys' | endif
    if !exists('*popup_create')
        call s:open_buffer(l:view, l:query)
        return
    endif

    call wplus#keys#ui#close()
    if l:view ==# 'actions' && exists('*wplus#lsp#close_hover')
        call wplus#lsp#close_hover()
    endif
    let s:state.source_win = win_getid()
    let s:state.source_buf = bufnr('%')
    let s:state.group = 'all'
    let s:state.query = l:query
    call s:set_view(l:view)
    let s:state.winid = popup_create([], extend(s:size_options(), {
        \ 'title': ' wplus ',
        \ 'pos': 'center',
        \ 'border': [1, 1, 1, 1],
        \ 'padding': [0, 1, 0, 1],
        \ 'filter': 'wplus#keys#ui#filter',
        \ 'mapping': 0,
        \ 'cursorline': 1,
        \ 'wrap': 0,
        \ }))
    call s:refresh()
endfunction

function! s:set_view(view) abort
    let s:state.view = a:view
    let s:state.entries = wplus#keys#entries(a:view)
    let l:ids = map(s:available_groups(), 'v:val.id')
    if index(l:ids, s:state.group) < 0
        let s:state.group = 'all'
    endif
    let s:state.selected = 0
endfunction

function! s:available_groups() abort
    let l:groups = []
    for l:g in wplus#keys#groups()
        if l:g.id ==# 'all' || !empty(wplus#keys#filter_group(s:state.entries, l:g.id))
            call add(l:groups, l:g)
        endif
    endfor
    return l:groups
endfunction

function! s:step_group(delta) abort
    let l:groups = s:available_groups()
    if empty(l:groups) | return | endif
    let l:ids = map(copy(l:groups), 'v:val.id')
    let l:idx = index(l:ids, s:state.group)
    if l:idx < 0 | let l:idx = 0 | endif
    let s:state.group = l:ids[(l:idx + a:delta + len(l:ids)) % len(l:ids)]
    let s:state.selected = 0
endfunction

function! s:group_bar(width) abort
    let l:groups = s:available_groups()
    if empty(l:groups) | return '' | endif
    let l:tokens = []
    let l:active_idx = 0
    for l:i in range(len(l:groups))
        let l:g = l:groups[l:i]
        if l:g.id ==# s:state.group
            let l:active_idx = l:i
            call add(l:tokens, '[' . l:g.label . ']')
        else
            call add(l:tokens, l:g.label)
        endif
    endfor
    let l:full = ' ‹ ' . join(l:tokens, '  ') . ' ›'
    if strdisplaywidth(l:full) <= a:width
        return l:full
    endif
    let l:left = l:active_idx
    let l:right = l:active_idx
    while 1
        let l:expanded = 0
        if l:right + 1 < len(l:tokens)
            let l:cand = ' ‹ ' . join(l:tokens[l:left : l:right + 1], '  ') . ' ›'
            if strdisplaywidth(l:cand) <= a:width
                let l:right += 1
                let l:expanded = 1
            endif
        endif
        if l:left > 0
            let l:cand = ' ‹ ' . join(l:tokens[l:left - 1 : l:right], '  ') . ' ›'
            if strdisplaywidth(l:cand) <= a:width
                let l:left -= 1
                let l:expanded = 1
            endif
        endif
        if !l:expanded | break | endif
    endwhile
    return s:fit(' ‹ ' . join(l:tokens[l:left : l:right], '  ') . ' ›', a:width)
endfunction

function! wplus#keys#ui#close() abort
    if s:state.winid != -1 && !empty(popup_getpos(s:state.winid))
        call popup_close(s:state.winid)
    endif
    let s:state.winid = -1
endfunction

function! s:resize() abort
    if s:state.winid == -1 | return | endif
    if empty(popup_getpos(s:state.winid))
        let s:state.winid = -1
        return
    endif
    call popup_setoptions(s:state.winid, s:size_options())
    call s:refresh()
endfunction

augroup wplus_keys_popup
    autocmd!
    autocmd VimResized * call <SID>resize()
augroup END

function! s:fit(text, width) abort
    if strdisplaywidth(a:text) <= a:width | return a:text | endif
    let l:text = a:text
    while !empty(l:text) && strdisplaywidth(l:text . '…') > a:width
        let l:text = strcharpart(l:text, 0, strchars(l:text) - 1)
    endwhile
    return l:text . (a:width > 0 ? '…' : '')
endfunction

function! s:action_line(entry, selected, width) abort
    let l:prefix = a:selected ? '> ' : '  '
    let l:detail = empty(a:entry.reason) ? join(a:entry.keys, ' ') : a:entry.reason
    if empty(a:entry.reason) && empty(trim(s:state.query)) && !empty(a:entry.badge)
        let l:detail = trim(a:entry.badge . ' ' . l:detail)
    endif
    if empty(l:detail)
        return l:prefix . s:fit(a:entry.label, a:width - 2)
    endif
    let l:detail = s:fit(l:detail, max([a:width - 8, 0]))
    let l:left = l:prefix . s:fit(a:entry.label, a:width - strdisplaywidth(l:detail) - 4)
    return l:left . repeat(' ', max([a:width - strdisplaywidth(l:left . l:detail), 2])) . l:detail
endfunction

function! s:refresh() abort
    let l:pos = s:state.winid == -1 ? {} : popup_getpos(s:state.winid)
    if empty(l:pos) | return | endif
    let l:actions = s:state.view ==# 'actions'
    let l:grouped = wplus#keys#filter_group(s:state.entries, s:state.group)
    let s:state.filtered = l:actions
        \ ? wplus#keys#actions#filter(l:grouped, s:state.query)
        \ : wplus#keys#filter(l:grouped, s:state.query)
    let l:total = len(s:state.filtered)
    let l:has_description = l:actions && l:total > 0
    let l:max = max([s:state.height - 3 - l:has_description, 1])
    let s:state.selected = max([0, min([s:state.selected, l:total - 1])])
    let l:offset = l:total <= l:max ? 0
        \ : max([0, min([s:state.selected - l:max / 2, l:total - l:max])])
    let l:width = s:state.width
    let l:window = []
    for l:entry in s:state.filtered[l:offset : l:offset + l:max - 1]
        call add(l:window, l:actions
            \ ? s:action_line(l:entry, l:offset + len(l:window) == s:state.selected, l:width)
            \ : s:fit(l:entry.text, l:width))
    endfor
    if l:total == 0 | let l:window = ['  no matching entries'] | endif
    let l:shown = l:total == 0 ? 0 : s:state.selected + 1
    let l:header = s:fit(printf(' %s [%d/%d] query: %s',
        \ s:view_titles[s:state.view], l:shown, l:total,
        \ empty(s:state.query) ? '-' : s:state.query), l:width)
    let l:group_bar = s:group_bar(l:width)
    let l:hint = l:actions
        \ ? ' ↑↓ move  ←→ group  Enter run  Esc  Tab'
        \ : ' ↑↓ move  ←→ group  Enter open  q  Tab'
    if strdisplaywidth(l:hint) > l:width
        let l:hint = l:actions
            \ ? ' ↑↓←→ Enter run  Tab  Esc'
            \ : ' ↑↓←→ Enter open  Tab  q'
    endif
    if l:has_description
        call add(l:window, ' ' . s:fit(s:state.filtered[s:state.selected].description, l:width - 1))
    endif
    call popup_settext(s:state.winid, [l:header, l:group_bar] + l:window + [l:hint])
    call win_execute(s:state.winid, 'call cursor(' . (3 + s:state.selected - l:offset) . ', 1)')
endfunction

function! s:selected_entry() abort
    return get(s:state.filtered, s:state.selected, {})
endfunction

" <CR>: fills the command line (or opens the module help) so the request can be
" reviewed before it runs.
function! s:open_selected() abort
    let l:entry = s:selected_entry()
    let l:target = wplus#keys#target(l:entry)
    call wplus#keys#ui#close()
    if empty(l:target)
        call wplus#util#info_msg('keys', 'nothing to open for '
            \ . get(l:entry, 'lhs', get(l:entry, 'name', '?')))
        return
    endif
    if l:target.type ==# 'command'
        call feedkeys(':' . l:target.value, 'n')
        return
    endif
    try
        execute 'help' l:target.value
    catch
        call wplus#util#info_msg('keys', 'no help section for ' . l:target.value)
    endtry
endfunction

function! s:run_selected() abort
    let l:entry = s:selected_entry()
    if empty(l:entry) | return | endif
    if win_getid() == s:state.source_win && bufnr('%') == s:state.source_buf
        let l:entry.reason = wplus#keys#actions#unavailable(l:entry.name)
        if !empty(l:entry.reason)
            call s:refresh()
            return
        endif
    endif
    let l:call = printf(':call wplus#keys#actions#run(%s, %d, %d)',
        \ string(l:entry.name), s:state.source_win, s:state.source_buf)
    call wplus#keys#ui#close()
    " Execute outside the popup filter, where commands can edit or open windows.
    call feedkeys(l:call . "\<CR>", 'ni')
endfunction

function! wplus#keys#ui#filter(winid, key) abort
    if a:winid != s:state.winid | return 0 | endif
    let l:actions = s:state.view ==# 'actions'
    if a:key ==# "\<Esc>" || (!l:actions && a:key ==# 'q') || a:key ==# "\<C-c>"
        call wplus#keys#ui#close()
        return 1
    elseif a:key ==# "\<CR>"
        if l:actions
            call s:run_selected()
        else
            call s:open_selected()
        endif
        return 1
    elseif a:key ==# "\<Tab>"
        let l:idx = index(wplus#keys#views(), s:state.view)
        let l:views = wplus#keys#views()
        call s:set_view(l:views[(l:idx + 1) % len(l:views)])
    elseif a:key ==# "\<Right>"
        call s:step_group(1)
    elseif a:key ==# "\<Left>"
        call s:step_group(-1)
    elseif a:key ==# "\<C-n>" || a:key ==# "\<Down>" || a:key ==# "\<C-j>"
        let s:state.selected += 1
    elseif a:key ==# "\<C-p>" || a:key ==# "\<Up>" || a:key ==# "\<C-k>"
        let s:state.selected -= 1
    elseif a:key ==# "\<BS>" || a:key ==# "\<C-h>"
        if !empty(s:state.query)
            let s:state.query = strcharpart(s:state.query, 0, strchars(s:state.query) - 1)
            let s:state.selected = 0
        endif
    elseif strchars(a:key) == 1 && char2nr(a:key) >= 32
        let s:state.query .= a:key
        let s:state.selected = 0
    else
        return 1
    endif
    call s:refresh()
    return 1
endfunction

" ── no-popup fallback ─────────────────────────────────────────────────────

function! s:open_buffer(view, query) abort
    let l:lines = []
    let l:views = wplus#keys#views()
    call remove(l:views, index(l:views, a:view))
    call insert(l:views, a:view)
    for l:view in l:views
        call add(l:lines, repeat('─', 78))
        call add(l:lines, s:view_titles[l:view]
            \ . (l:view ==# a:view && !empty(a:query) ? ' (query: ' . a:query . ')' : ''))
        call add(l:lines, repeat('─', 78))
        call extend(l:lines, wplus#keys#render(l:view,
            \ l:view ==# a:view ? a:query : ''))
        call add(l:lines, '')
    endfor

    let l:existing = bufnr('__WplusKeys__')
    if l:existing != -1 && bufexists(l:existing)
        let l:win = bufwinid(l:existing)
        if l:win != -1
            call win_gotoid(l:win)
        elseif &modified || &buftype !=# ''
            execute 'botright sbuffer' l:existing
        else
            execute 'buffer' l:existing
        endif
    else
        botright new
        silent! execute 'file __WplusKeys__'
    endif
    setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted
    setlocal modifiable
    silent %delete _
    call setline(1, l:lines)
    call cursor(1, 1)
    setlocal nomodifiable
    setlocal filetype=wpluskeys
    nnoremap <buffer> <silent> q :bwipeout<CR>
endfunction

