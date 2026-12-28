" wplus/stickyscroll.vim — Sticky top scope header overlay using popupwin

if exists('g:autoloaded_wplus_stickyscroll') | finish | endif
let g:autoloaded_wplus_stickyscroll = 1

let g:wplus_stickyscroll_enabled = get(g:, 'wplus_stickyscroll_enabled', 1)
let g:wplus_stickyscroll_max_lines = get(g:, 'wplus_stickyscroll_max_lines', 3)

let s:CONTAINER_KINDS = [2, 3, 5, 6, 9, 10, 11, 12, 23]
let s:HEADER_RE = '\v^\s*%(export\s+)?%(pub\s+)?%(async\s+)?%(static\s+)?%(class|struct|interface|enum|trait|impl|namespace|module|def|func|function|fun|fn|fu%[nction]!)\s+\w+'

let s:popup_id = -1
let s:timer_id = -1

function! s:ensure_hl() abort
    if !hlexists('WplusStickyScroll')
        if hlexists('Folded')
            highlight default link WplusStickyScroll Folded
        else
            highlight default link WplusStickyScroll StatusLine
        endif
    endif
endfunction

function! s:line_indent(text) abort
    return strlen(matchstr(substitute(a:text, '\m\t', repeat(' ', &tabstop), 'g'), '\m^\s*'))
endfunction

function! s:walk_lsp_symbols(bufnr, symbols, cur_line, top_line, out) abort
    for l:sym in a:symbols
        if type(l:sym) != v:t_dict
            continue
        endif
        let l:range = get(l:sym, 'range', get(get(l:sym, 'location', {}), 'range', {}))
        if type(l:range) != v:t_dict || !has_key(l:range, 'start') || !has_key(l:range, 'end')
            continue
        endif
        let l:start = get(l:range.start, 'line', -1) + 1
        let l:end = get(l:range.end, 'line', -1) + 1
        if l:start <= 0 || a:cur_line < l:start || a:cur_line > l:end
            continue
        endif
        if index(s:CONTAINER_KINDS, get(l:sym, 'kind', 0)) >= 0 && l:start < a:top_line
            let l:line_list = getbufline(a:bufnr, l:start)
            if !empty(l:line_list) && !empty(trim(l:line_list[0]))
                call add(a:out, l:line_list[0])
            endif
        endif
        if has_key(l:sym, 'children') && type(l:sym.children) == v:t_list
            call s:walk_lsp_symbols(a:bufnr, l:sym.children, a:cur_line, a:top_line, a:out)
        endif
    endfor
endfunction

function! s:collect_from_symbols(bufnr, symbols, cur_line, top_line, max_lines) abort
    if a:max_lines <= 0 || empty(a:symbols)
        return []
    endif
    let l:out = []
    call s:walk_lsp_symbols(a:bufnr, a:symbols, a:cur_line, a:top_line, l:out)
    if len(l:out) > a:max_lines
        return l:out[-a:max_lines :]
    endif
    return l:out
endfunction

function! s:is_scope_header(line, ft) abort
    if a:line =~# s:HEADER_RE
        return 1
    endif
    if a:ft =~# '\v^(c|cpp|java|cs)$'
        if a:line =~# '\v^\s*%(\w+%(::\w+)*[*&\s]+)+\w+\s*\([^;]*\)\s*%(\s*%(const|noexcept|override|final))*\s*\{\s*$'
            return a:line !~# '\v^\s*%(if|for|while|switch|catch)\s*\('
        endif
    elseif a:ft =~# '\v^(javascript|typescript|javascriptreact|typescriptreact)$'
        if a:line =~# '\v^\s*%(export\s+)?%(const|let|var)\s+\w+\s*\=\s*%(\([^)]*\)|\w+)\s*\=\>'
            return 1
        endif
    endif
    return 0
endfunction

function! s:collect_from_buffer(bufnr, cur_line, top_line, max_lines) abort
    if a:max_lines <= 0 || a:cur_line <= 1 || a:top_line <= 1
        return []
    endif
    let l:scan_start = max([1, a:cur_line - 300])
    let l:lines = getbufline(a:bufnr, l:scan_start, a:cur_line)
    if empty(l:lines)
        return []
    endif
    let l:ft = getbufvar(a:bufnr, '&filetype', '')
    let l:limit = -1
    let l:idx = len(l:lines) - 1
    while l:idx >= 0
        if !empty(trim(l:lines[l:idx]))
            let l:limit = s:line_indent(l:lines[l:idx])
            break
        endif
        let l:idx -= 1
    endwhile
    if l:limit <= 0
        return []
    endif

    let l:found = []
    let l:i = len(l:lines) - 2
    while l:i >= 0
        let l:text = l:lines[l:i]
        let l:trimmed = trim(l:text)
        if !empty(l:trimmed)
            let l:ind = s:line_indent(l:text)
            let l:lnum = l:scan_start + l:i
            if l:ind < l:limit
                if s:is_scope_header(l:text, l:ft)
                    let l:limit = l:ind
                    if l:lnum < a:top_line
                        call add(l:found, l:text)
                    endif
                elseif l:trimmed =~# '\m^[)}\]]'
                    let l:limit = l:ind
                endif
                if l:limit == 0
                    break
                endif
            elseif l:trimmed =~# '\m^[)}\]]'
                let l:limit = min([l:limit, l:ind])
            endif
        endif
        let l:i -= 1
    endwhile

    call reverse(l:found)
    if len(l:found) > a:max_lines
        return l:found[-a:max_lines :]
    endif
    return l:found
endfunction

function! wplus#stickyscroll#collect_scopes(bufnr, cur_line, top_line, max_lines) abort
    if a:max_lines <= 0 || a:top_line <= 1 || a:cur_line < a:top_line
        return []
    endif
    let l:symbols = exists('*wplus#lsp#get_symbols') ? wplus#lsp#get_symbols(a:bufnr) : []
    if !empty(l:symbols)
        let l:from_lsp = s:collect_from_symbols(a:bufnr, l:symbols, a:cur_line, a:top_line, a:max_lines)
        if !empty(l:from_lsp)
            return l:from_lsp
        endif
    endif
    return s:collect_from_buffer(a:bufnr, a:cur_line, a:top_line, a:max_lines)
endfunction

function! s:clamp_scopes(scopes, cur_line, top_line) abort
    let l:room = a:cur_line - a:top_line
    if l:room <= 0 || empty(a:scopes)
        return []
    endif
    if len(a:scopes) <= l:room
        return a:scopes
    endif
    return a:scopes[-l:room :]
endfunction

function! s:hide_popup() abort
    if s:popup_id > 0 && has('popupwin')
        silent! call popup_close(s:popup_id)
    endif
    let s:popup_id = -1
endfunction

function! s:refresh_now(...) abort
    let s:timer_id = -1
    if !g:wplus_stickyscroll_enabled || !has('popupwin')
        call s:hide_popup()
        return
    endif
    if &buftype !=# '' || !empty(getcmdwintype()) || get(b:, 'wplus_largefile', 0)
        call s:hide_popup()
        return
    endif
    let l:win_w = winwidth(0)
    let l:win_h = winheight(0)
    if l:win_w < 20 || l:win_h < 5
        call s:hide_popup()
        return
    endif
    let l:top_line = line('w0')
    let l:cur_line = line('.')
    let l:raw = wplus#stickyscroll#collect_scopes(bufnr('%'), l:cur_line, l:top_line, g:wplus_stickyscroll_max_lines)
    let l:scopes = s:clamp_scopes(l:raw, l:cur_line, l:top_line)
    if empty(l:scopes)
        call s:hide_popup()
        return
    endif

    call s:ensure_hl()
    let l:pos = win_screenpos(0)
    let l:display = map(copy(l:scopes), {_, s -> wplus#util#fit_display(s, l:win_w)})
    let l:opts = {
        \ 'line': l:pos[0],
        \ 'col': l:pos[1],
        \ 'minwidth': l:win_w,
        \ 'maxwidth': l:win_w,
        \ 'minheight': len(l:display),
        \ 'maxheight': len(l:display),
        \ 'wrap': 0,
        \ 'zindex': 40,
        \ 'highlight': 'WplusStickyScroll',
        \ 'scrollbar': 0,
        \ }
    if s:popup_id > 0 && !empty(popup_getpos(s:popup_id))
        call popup_settext(s:popup_id, l:display)
        call popup_move(s:popup_id, l:opts)
    else
        let s:popup_id = popup_create(l:display, l:opts)
    endif
endfunction

function! s:schedule_refresh() abort
    if s:timer_id > 0
        silent! call timer_stop(s:timer_id)
        let s:timer_id = -1
    endif
    if !g:wplus_stickyscroll_enabled
        call s:hide_popup()
        return
    endif
    let s:timer_id = timer_start(50, function('s:refresh_now'))
endfunction

function! wplus#stickyscroll#toggle() abort
    let g:wplus_stickyscroll_enabled = !g:wplus_stickyscroll_enabled
    if g:wplus_stickyscroll_enabled
        call wplus#util#info_msg('stickyscroll', 'Sticky Scroll enabled')
        call s:schedule_refresh()
    else
        call s:hide_popup()
        call wplus#util#info_msg('stickyscroll', 'Sticky Scroll disabled')
    endif
endfunction

function! wplus#stickyscroll#setup() abort
    call s:ensure_hl()
    command! WstickyScrollToggle call wplus#stickyscroll#toggle()

    augroup WplusStickyScroll
        autocmd!
        autocmd CursorMoved,WinScrolled,BufEnter,BufWinEnter * call s:schedule_refresh()
        autocmd WinLeave,BufLeave,TabLeave * call s:hide_popup()
    augroup END
endfunction

function! wplus#stickyscroll#_test_collect_from_symbols(bufnr, symbols, cur_line, top_line, max_lines) abort
    return s:collect_from_symbols(a:bufnr, a:symbols, a:cur_line, a:top_line, a:max_lines)
endfunction

function! wplus#stickyscroll#_test_clamp_scopes(scopes, cur_line, top_line) abort
    return s:clamp_scopes(a:scopes, a:cur_line, a:top_line)
endfunction
