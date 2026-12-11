" wplus/terminal.vim — terminal toggle integration

if exists('g:autoloaded_wplus_terminal') | finish | endif
let g:autoloaded_wplus_terminal = 1

let s:terms = {}
let s:current_slot = 1
let g:wplus_terminal_height = get(g:, 'wplus_terminal_height', 15)
let g:wplus_terminal_position = get(g:, 'wplus_terminal_position', 'bottom')

function! s:open_terminal_window() abort
    let l:size = max([1, get(g:, 'wplus_terminal_height', 15)])
    let l:position = get(g:, 'wplus_terminal_position', 'bottom')
    if l:position ==# 'top'
        execute 'topleft ' . l:size . 'split'
    elseif l:position ==# 'left'
        execute 'topleft ' . l:size . 'vsplit'
    elseif l:position ==# 'right'
        execute 'botright ' . l:size . 'vsplit'
    else
        execute 'botright ' . l:size . 'split'
    endif
endfunction

function! wplus#terminal#is_running(bufnr) abort
    if a:bufnr <= 0 || !bufexists(a:bufnr) || getbufvar(a:bufnr, '&buftype') !=# 'terminal'
        return 0
    endif
    if has('nvim')
        let l:jid = getbufvar(a:bufnr, 'terminal_job_id', -1)
        return l:jid > 0 && jobwait([l:jid], 0)[0] == -1
    endif
    return exists('*term_getstatus') ? (term_getstatus(a:bufnr) =~# '\mrunning') : 1
endfunction

function! s:prune_dead() abort
    for l:k in keys(s:terms)
        if !wplus#terminal#is_running(s:terms[l:k])
            call remove(s:terms, l:k)
        endif
    endfor
endfunction

function! s:visible_terminal_win() abort
    for l:k in sort(keys(s:terms), 'n')
        let l:wid = bufwinid(s:terms[l:k])
        if l:wid != -1
            return [l:wid, str2nr(l:k)]
        endif
    endfor
    return [-1, 0]
endfunction

function! wplus#terminal#toggle(...) abort
    call s:prune_dead()
    let l:arg = a:0 >= 1 && !empty(a:1) ? str2nr(a:1) : 0
    let l:slot = l:arg > 0 ? l:arg : s:current_slot
    let l:skey = string(l:slot)
    let s:current_slot = l:slot

    if has_key(s:terms, l:skey)
        let l:buf = s:terms[l:skey]
        let l:winid = bufwinid(l:buf)
        if l:winid != -1
            if winnr('$') > 1
                call win_execute(l:winid, 'hide')
            else
                echo 'Terminal is the only window'
            endif
        else
            let [l:other_win, l:_] = s:visible_terminal_win()
            if l:other_win != -1
                call win_gotoid(l:other_win)
            else
                call s:open_terminal_window()
            endif
            execute 'buffer' l:buf
            startinsert
        endif
        return
    endif

    let [l:vis_win, l:_] = s:visible_terminal_win()
    if l:vis_win != -1
        call win_gotoid(l:vis_win)
    else
        call s:open_terminal_window()
    endif
    if has('nvim')
        terminal
    else
        terminal ++curwin ++close
    endif
    let l:new_buf = bufnr('%')
    let s:terms[l:skey] = l:new_buf
    let b:wplus_terminal_slot = l:slot
    setlocal nobuflisted
endfunction

function! wplus#terminal#slots() abort
    call s:prune_dead()
    let l:out = []
    for l:k in sort(keys(s:terms), 'n')
        let l:b = s:terms[l:k]
        let l:name = fnamemodify(bufname(l:b), ':t')
        if empty(l:name) | let l:name = 'terminal' | endif
        call add(l:out, {
            \ 'slot': str2nr(l:k),
            \ 'bufnr': l:b,
            \ 'running': 1,
            \ 'text': printf('#%s  %s%s', l:k, l:name, str2nr(l:k) == s:current_slot ? '  *' : ''),
            \ })
    endfor
    return l:out
endfunction

function! wplus#terminal#next() abort
    call s:prune_dead()
    let l:keys = sort(map(keys(s:terms), 'str2nr(v:val)'), 'n')
    if empty(l:keys)
        call wplus#terminal#toggle(1)
        return
    endif
    if len(l:keys) == 1
        call wplus#terminal#toggle(l:keys[0] + 1)
        return
    endif
    let l:idx = index(l:keys, s:current_slot)
    let l:next = l:idx < 0 ? l:keys[0] : l:keys[(l:idx + 1) % len(l:keys)]
    let [l:vis_win, l:_] = s:visible_terminal_win()
    let s:current_slot = l:next
    if l:vis_win != -1
        call win_gotoid(l:vis_win)
        execute 'buffer' s:terms[string(l:next)]
        startinsert
    else
        call wplus#terminal#toggle(l:next)
    endif
endfunction

function! s:on_term_pick(item) abort
    if type(a:item) != v:t_dict | return | endif
    let l:slot = get(a:item, 'slot', 1)
    let [l:vis_win, l:_] = s:visible_terminal_win()
    if get(a:item, 'action', '') ==# 'new' || !has_key(s:terms, string(l:slot))
        call wplus#terminal#toggle(l:slot)
        return
    endif
    let s:current_slot = l:slot
    if l:vis_win != -1
        call win_gotoid(l:vis_win)
    else
        call s:open_terminal_window()
    endif
    execute 'buffer' s:terms[string(l:slot)]
    startinsert
endfunction

function! wplus#terminal#list() abort
    let l:items = wplus#terminal#slots()
    let l:max_slot = empty(l:items) ? 0 : l:items[-1].slot
    let l:next_slot = l:max_slot + 1
    call add(l:items, {
        \ 'slot': l:next_slot,
        \ 'action': 'new',
        \ 'text': '+ New terminal (#' . l:next_slot . ')',
        \ })
    if has('popupwin') && get(g:, 'wplus_finder_enabled', 1) && exists('*wplus#finder#open')
        call wplus#finder#open(l:items, function('s:on_term_pick'), 'Terminals', {'preview': 0})
    else
        call wplus#util#info_msg('terminal', join(map(copy(l:items), 'v:val.text'), ' | '))
    endif
endfunction

function! wplus#terminal#setup() abort
    command! -nargs=? WplusTerminalToggle call wplus#terminal#toggle(<q-args>)
    command! -nargs=? WterminalToggle     call wplus#terminal#toggle(<q-args>)
    command! WterminalNext               call wplus#terminal#next()
    command! WterminalList               call wplus#terminal#list()

    " Mappings
    nnoremap <silent> <leader>tt :WplusTerminalToggle<CR>

    " Easy exit from terminal mode
    if has('nvim')
        tnoremap <Esc><Esc> <C-\><C-n>
    else
        tnoremap <Esc><Esc> <C-w>N
    endif
endfunction

function! wplus#terminal#_test_set_slot(slot, bufnr) abort
    let s:terms[string(a:slot)] = a:bufnr
endfunction

function! wplus#terminal#_test_reset() abort
    let s:terms = {}
    let s:current_slot = 1
endfunction
