" wplus/undotree.vim — Built-in lightweight undo history viewer (uses undotree())

if exists('g:autoloaded_wplus_undotree') | finish | endif
let g:autoloaded_wplus_undotree = 1

let s:state = {'winid': -1, 'items': [], 'idx': 0, 'source_win': -1}

function! s:walk(entries, seq_cur, depth, out) abort
    for l:e in a:entries
        if has_key(l:e, 'alt')
            call s:walk(l:e.alt, a:seq_cur, a:depth + 1, a:out)
        endif
        call add(a:out, {
            \ 'seq': l:e.seq,
            \ 'time': get(l:e, 'time', 0),
            \ 'save': get(l:e, 'save', 0),
            \ 'depth': a:depth,
            \ 'current': l:e.seq == a:seq_cur ? 1 : 0,
            \ })
    endfor
endfunction

function! wplus#undotree#collect() abort
    let l:tree = undotree()
    let l:entries = get(l:tree, 'entries', [])
    if empty(l:entries)
        return []
    endif
    let l:out = []
    call s:walk(l:entries, get(l:tree, 'seq_cur', 0), 0, l:out)
    call reverse(l:out)
    return l:out
endfunction

function! s:format_item(item, selected) abort
    let l:prefix = a:selected ? ' > ' : '   '
    let l:indent = repeat('  ', a:item.depth)
    let l:branch = a:item.depth > 0 ? '└─ ' : ''
    let l:mark = a:item.current ? '*' : ' '
    let l:saved = a:item.save > 0 ? ' [S]' : ''
    let l:time = a:item.time > 0 ? strftime('%H:%M:%S', a:item.time) : '--:--:--'
    return printf('%s%s%s%s #%d  %s%s', l:prefix, l:indent, l:branch, l:mark, a:item.seq, l:time, l:saved)
endfunction

function! s:render() abort
    if s:state.winid == -1 || empty(popup_getpos(s:state.winid)) | return | endif
    let l:lines = [' Undo History (j/k move, Enter jump, Esc close)']
    call add(l:lines, ' ' . repeat('─', 48))
    let l:max_rows = min([len(s:state.items), 18])
    let l:offset = max([0, min([s:state.idx - l:max_rows / 2, len(s:state.items) - l:max_rows])])
    for l:i in range(l:offset, l:offset + l:max_rows - 1)
        call add(l:lines, s:format_item(s:state.items[l:i], l:i == s:state.idx))
    endfor
    call popup_settext(s:state.winid, l:lines)
    call win_execute(s:state.winid, 'call cursor(' . (3 + s:state.idx - l:offset) . ', 1)')
endfunction

function! wplus#undotree#close() abort
    if s:state.winid != -1 && !empty(popup_getpos(s:state.winid))
        call popup_close(s:state.winid)
    endif
    let s:state.winid = -1
endfunction

function! wplus#undotree#_filter(winid, key) abort
    if a:winid != s:state.winid | return 0 | endif
    if a:key ==# "\<Esc>" || a:key ==# 'q' || a:key ==# "\<C-c>"
        call wplus#undotree#close()
        return 1
    elseif a:key ==# "\<CR>"
        let l:item = get(s:state.items, s:state.idx, {})
        let l:win = s:state.source_win
        call wplus#undotree#close()
        if !empty(l:item) && l:win != -1 && win_id2tabwin(l:win) != [0, 0]
            let l:buf = winbufnr(l:win)
            if !getbufvar(l:buf, '&modifiable', 0)
                call wplus#util#warn_msg('undotree', 'Target buffer is not modifiable.')
                return 1
            endif
            try
                call win_execute(l:win, 'undo ' . l:item.seq)
                call wplus#util#info_msg('undotree', 'Restored undo state #' . l:item.seq)
            catch
                call wplus#util#warn_msg('undotree', 'Failed to restore undo state: ' . v:exception)
            endtry
        endif
        return 1
    elseif a:key ==# 'j' || a:key ==# "\<Down>" || a:key ==# "\<C-n>"
        let s:state.idx = min([s:state.idx + 1, len(s:state.items) - 1])
        call s:render()
        return 1
    elseif a:key ==# 'k' || a:key ==# "\<Up>" || a:key ==# "\<C-p>"
        let s:state.idx = max([s:state.idx - 1, 0])
        call s:render()
        return 1
    endif
    return 1
endfunction

function! wplus#undotree#open() abort
    let l:items = wplus#undotree#collect()
    if empty(l:items)
        call wplus#util#info_msg('undotree', 'No undo history for current buffer.')
        return -1
    endif
    if !exists('*popup_create')
        call wplus#util#warn_msg('undotree', 'Popup window support required.')
        return -1
    endif
    call wplus#undotree#close()
    let l:cur_idx = 0
    for l:i in range(len(l:items))
        if l:items[l:i].current
            let l:cur_idx = l:i
            break
        endif
    endfor
    let s:state = {
        \ 'winid': -1,
        \ 'items': l:items,
        \ 'idx': l:cur_idx,
        \ 'source_win': win_getid(),
        \ }
    let l:maxw = max([20, min([64, &columns - 4])])
    let l:minw = min([52, l:maxw])
    let l:maxh = max([4, min([len(l:items) + 2, 20, &lines - 4])])
    let s:state.winid = popup_create([], wplus#util#popup_options({
        \ 'title': ' wplus undotree ',
        \ 'pos': 'center',
        \ 'minwidth': l:minw,
        \ 'maxwidth': l:maxw,
        \ 'minheight': l:maxh,
        \ 'maxheight': l:maxh,
        \ 'cursorline': 1,
        \ 'filter': 'wplus#undotree#_filter',
        \ 'mapping': 0,
        \ }))
    call s:render()
    return s:state.winid
endfunction

function! wplus#undotree#setup() abort
    command! WundoTree call wplus#undotree#open()
endfunction
