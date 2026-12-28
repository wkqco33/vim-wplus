" wplus/ai/chat.vim — Multi-turn AI Chat side panel

if exists('g:autoloaded_wplus_ai_chat') | finish | endif
let g:autoloaded_wplus_ai_chat = 1

let s:chat_buf = -1
let s:target_buf = -1
let s:target_win = -1
let s:history = []
let s:selection = {}
let s:pending = 0
let s:last_error = ''
let s:send_interceptor = v:null

let s:SYSTEM_PROMPT = 'You are a helpful coding assistant embedded in Vim. Be concise and wrap code snippets in fenced markdown code blocks.'

function! s:capture_target() abort
    let l:cur = bufnr('%')
    if l:cur == s:chat_buf
        return
    endif
    let s:target_buf = l:cur
    let s:target_win = win_getid()
endfunction

function! s:resolve_target_buf() abort
    if s:target_buf > 0 && bufloaded(s:target_buf) && s:target_buf != s:chat_buf
        return s:target_buf
    endif
    for l:w in range(1, winnr('$'))
        let l:b = winbufnr(l:w)
        if l:b != s:chat_buf && getbufvar(l:b, '&buftype') ==# ''
            let s:target_buf = l:b
            let s:target_win = win_getid(l:w)
            return l:b
        endif
    endfor
    return -1
endfunction

function! s:init_panel_buffer() abort
    setlocal buftype=nofile bufhidden=hide noswapfile nobuflisted
    setlocal nomodifiable wrap linebreak cursorline
    setlocal filetype=markdown
    setlocal statusline=\ AI\ Chat\ [i/<CR>:ask\ a:apply\ y:yank\ c:clear\ q:close]

    nnoremap <buffer> <silent> i    :call wplus#ai#chat#prompt_ask()<CR>
    nnoremap <buffer> <silent> <CR> :call wplus#ai#chat#prompt_ask()<CR>
    nnoremap <buffer> <silent> a    :call wplus#ai#chat#apply_block()<CR>
    nnoremap <buffer> <silent> y    :call wplus#ai#chat#yank_block()<CR>
    nnoremap <buffer> <silent> c    :call wplus#ai#chat#clear()<CR>
    nnoremap <buffer> <silent> q    :close<CR>
endfunction

function! s:open_panel() abort
    if s:chat_buf > 0 && bufexists(s:chat_buf)
        let l:winid = bufwinid(s:chat_buf)
        if l:winid != -1
            call win_gotoid(l:winid)
            call s:render()
            return
        endif
        botright 55vsplit
        execute 'buffer' s:chat_buf
    else
        botright 55vnew
        silent! file WplusAIChat
        let s:chat_buf = bufnr('%')
    endif
    call s:init_panel_buffer()
    call s:render()
endfunction

function! s:render() abort
    if s:chat_buf <= 0 || !bufexists(s:chat_buf)
        return
    endif
    let l:lines = [
        \ '=== wplus AI Chat ===',
        \ 'Keys: i/<CR>=ask  a=apply  y=yank  c=clear  q=close',
        \ 'Mentions: @file  @selection  @diag  @diff',
        \ repeat('─', 50),
        \ '',
        \ ]
    for l:item in s:history
        if l:item.role ==# 'user'
            call add(l:lines, '## You')
            call extend(l:lines, split(get(l:item, 'display', l:item.content), "\\m\n", 1))
        else
            call add(l:lines, '## AI')
            call extend(l:lines, split(l:item.content, "\\m\n", 1))
        endif
        call add(l:lines, '')
    endfor
    if !empty(s:last_error)
        call add(l:lines, '! ' . s:last_error)
    endif
    if s:pending
        call add(l:lines, '... thinking ...')
    endif

    let l:winid = bufwinid(s:chat_buf)
    let l:cur_win = win_getid()
    if l:winid != -1
        call win_gotoid(l:winid)
        setlocal modifiable
        silent %delete _
        call setline(1, l:lines)
        setlocal nomodifiable
        normal! G
        if l:cur_win != l:winid
            call win_gotoid(l:cur_win)
        endif
    else
        call setbufvar(s:chat_buf, '&modifiable', 1)
        call deletebufline(s:chat_buf, 1, '$')
        call setbufline(s:chat_buf, 1, l:lines)
        call setbufvar(s:chat_buf, '&modifiable', 0)
    endif
endfunction

function! s:collect_diag_text(bufnr) abort
    let l:diags = getbufvar(a:bufnr, 'wplus_lsp_diags', {})
    if type(l:diags) != v:t_dict || empty(l:diags)
        return ''
    endif
    let l:out = []
    for l:k in sort(keys(l:diags), {a, b -> str2nr(a) - str2nr(b)})
        let l:entries = type(l:diags[l:k]) == v:t_list ? l:diags[l:k] : [l:diags[l:k]]
        for l:d in l:entries
            if type(l:d) != v:t_dict | continue | endif
            let l:msg = trim(get(l:d, 'msg', get(l:d, 'text', '')))
            if empty(l:msg) || wplus#ai#security#is_sensitive_content(l:msg)
                continue
            endif
            call add(l:out, 'L' . l:k . ': ' . l:msg)
            if len(l:out) >= 15 | break | endif
        endfor
        if len(l:out) >= 15 | break | endif
    endfor
    return join(l:out, "\n")
endfunction

function! s:build_expanded_prompt(prompt) abort
    let l:buf = s:resolve_target_buf()
    let l:ctx = []
    let l:target_path = l:buf > 0 ? fnamemodify(bufname(l:buf), ':p') : ''
    let l:rel = !empty(l:target_path) ? wplus#ai#context#get_relative_path(l:target_path) : ''
    let l:ft = l:buf > 0 ? getbufvar(l:buf, '&filetype', '') : ''

    if a:prompt =~# '\m@file\>' && l:buf > 0
        let l:text = join(getbufline(l:buf, 1, '$'), "\n")
        if strlen(l:text) > 8192
            let l:text = strpart(l:text, 0, 8192) . "\n... (truncated)"
        endif
        if wplus#ai#security#is_sensitive_source(l:target_path, l:text)
            return {'blocked': 1, 'content': ''}
        endif
        call add(l:ctx, "File (" . (!empty(l:rel) ? l:rel : 'buffer') . "):\n```" . l:ft . "\n" . l:text . "\n```")
    endif

    if a:prompt =~# '\m@selection\>'
        let l:sel_text = ''
        let l:sel_path = l:target_path
        if !empty(s:selection) && !empty(get(s:selection, 'text', ''))
            let l:sel_text = s:selection.text
            let l:sel_path = fnamemodify(bufname(s:selection.bufnr), ':p')
        elseif l:buf > 0
            let l:sel_text = join(getbufline(l:buf, 1, 40), "\n")
        endif
        if !empty(l:sel_text)
            if wplus#ai#security#is_sensitive_source(l:sel_path, l:sel_text)
                return {'blocked': 1, 'content': ''}
            endif
            call add(l:ctx, "Selection:\n```" . l:ft . "\n" . l:sel_text . "\n```")
        endif
    endif

    if a:prompt =~# '\m@diag\>' && l:buf > 0
        let l:diag_text = s:collect_diag_text(l:buf)
        if !empty(l:diag_text)
            call add(l:ctx, "Diagnostics:\n" . l:diag_text)
        endif
    endif

    if a:prompt =~# '\m@diff\>' && !empty(l:target_path) && executable('git')
        let l:root = wplus#util#find_git_root(fnamemodify(l:target_path, ':h'))
        if !empty(l:root)
            let l:cmd = join(map(['git', '-C', l:root, 'diff', '--', l:target_path], 'shellescape(v:val)'), ' ')
            let l:diff_lines = systemlist(l:cmd)
            if v:shell_error == 0 && !empty(l:diff_lines)
                let l:diff_text = join(l:diff_lines, "\n")
                if strlen(l:diff_text) > 6144
                    let l:diff_text = strpart(l:diff_text, 0, 6144)
                endif
                if wplus#ai#security#is_sensitive_source(l:target_path, l:diff_text)
                    return {'blocked': 1, 'content': ''}
                endif
                call add(l:ctx, "Git Diff:\n```diff\n" . l:diff_text . "\n```")
            endif
        endif
    endif

    let l:full = a:prompt
    if !empty(l:ctx)
        let l:full .= "\n\n" . join(l:ctx, "\n\n")
    endif
    if wplus#ai#security#is_sensitive_content(l:full)
        return {'blocked': 1, 'content': ''}
    endif
    return {'blocked': 0, 'content': l:full}
endfunction

function! s:on_reply(content) abort
    let s:pending = 0
    let s:last_error = ''
    call add(s:history, {'role': 'assistant', 'content': a:content})
    if len(s:history) > 40
        let s:history = s:history[-40 :]
    endif
    call s:render()
endfunction

function! s:on_error(message) abort
    let s:pending = 0
    let s:last_error = a:message
    call s:render()
endfunction

function! wplus#ai#chat#ask(prompt) abort
    let l:q = trim(a:prompt)
    if empty(l:q)
        return 0
    endif
    let l:built = s:build_expanded_prompt(l:q)
    if l:built.blocked
        call wplus#util#warn_msg('ai', 'request blocked: sensitive file or credential-like content detected')
        return 0
    endif

    call add(s:history, {'role': 'user', 'content': l:built.content, 'display': l:q})
    if len(s:history) > 40
        let s:history = s:history[-40 :]
    endif

    let l:api_msgs = map(copy(s:history), {_, v -> {'role': v.role, 'content': v.content}})
    let s:pending = 1
    let s:last_error = ''
    call s:render()

    if s:send_interceptor isnot v:null
        call call(s:send_interceptor, [l:api_msgs, s:SYSTEM_PROMPT, function('s:on_reply')])
        return 1
    endif
    let l:id = wplus#ai#http#send_chat_request(l:api_msgs, s:SYSTEM_PROMPT,
        \ function('s:on_reply'), g:wplus_ai_max_tokens, g:wplus_ai_temperature,
        \ function('s:on_error'))
    if empty(l:id)
        let s:pending = 0
        call s:render()
        return 0
    endif
    return 1
endfunction

function! wplus#ai#chat#prompt_ask() abort
    let l:q = input('AI Chat (@file @selection @diag @diff): ')
    if !empty(trim(l:q))
        call wplus#ai#chat#ask(l:q)
    endif
endfunction

function! wplus#ai#chat#toggle() abort
    if s:chat_buf > 0 && bufwinid(s:chat_buf) != -1
        let l:winid = bufwinid(s:chat_buf)
        let l:cur = win_getid()
        call win_gotoid(l:winid)
        close
        if l:cur != l:winid && win_id2win(l:cur) > 0
            call win_gotoid(l:cur)
        endif
        return
    endif
    call s:capture_target()
    call s:open_panel()
endfunction

function! wplus#ai#chat#command(range, line1, line2, args) abort
    call s:capture_target()
    if a:range > 0 && s:target_buf > 0
        let l:text = join(getbufline(s:target_buf, a:line1, a:line2), "\n")
        let s:selection = {
            \ 'bufnr': s:target_buf,
            \ 'start': a:line1,
            \ 'end': a:line2,
            \ 'text': l:text,
            \ 'tick': getbufvar(s:target_buf, 'changedtick', 0),
            \ }
    endif
    call s:open_panel()
    if !empty(trim(a:args))
        call wplus#ai#chat#ask(a:args)
    endif
endfunction

function! s:extract_fence_at_cursor() abort
    if bufnr('%') != s:chat_buf
        return ''
    endif
    let l:cur = line('.')
    let l:start = l:cur
    while l:start >= 1 && getline(l:start) !~# '\m^\s*```'
        let l:start -= 1
    endwhile
    if l:start < 1 || getline(l:start) =~# '\m^\s*```\s*$'
        return ''
    endif
    let l:end = l:start + 1
    let l:max = line('$')
    while l:end <= l:max && getline(l:end) !~# '\m^\s*```\s*$'
        let l:end += 1
    endwhile
    if l:end > l:max || l:cur > l:end
        return ''
    endif
    return l:end > l:start + 1 ? join(getline(l:start + 1, l:end - 1), "\n") : ''
endfunction

function! wplus#ai#chat#extract_code_block() abort
    let l:at_cursor = s:extract_fence_at_cursor()
    if !empty(l:at_cursor)
        return l:at_cursor
    endif
    for l:item in reverse(copy(s:history))
        if l:item.role !=# 'assistant'
            continue
        endif
        let l:code = matchstr(l:item.content, '\m```[^\n]*\n\zs\_.\{-}\ze\n```')
        if !empty(l:code)
            return l:code
        endif
    endfor
    return ''
endfunction

function! wplus#ai#chat#yank_block() abort
    let l:code = wplus#ai#chat#extract_code_block()
    if empty(l:code)
        call wplus#util#warn_msg('ai', 'no code block found in chat')
        return 0
    endif
    call setreg('"', l:code)
    if has('clipboard')
        silent! call setreg('+', l:code)
    endif
    call wplus#util#info_msg('ai', 'code block copied to register "')
    return 1
endfunction

function! wplus#ai#chat#apply_block() abort
    let l:code = wplus#ai#chat#extract_code_block()
    if empty(l:code)
        call wplus#util#warn_msg('ai', 'no code block found in chat')
        return
    endif
    let l:buf = s:resolve_target_buf()
    if l:buf <= 0 || !bufloaded(l:buf)
        call wplus#util#warn_msg('ai', 'no target edit buffer')
        return
    endif
    if !empty(s:selection) && get(s:selection, 'bufnr', -1) == l:buf
        call wplus#ai#ui#preview_edit_range(l:buf, s:selection.start, s:selection.end, s:selection.tick, l:code)
        return
    endif
    let l:win = bufwinid(l:buf)
    let l:lnum = l:win != -1 ? line('.', l:win) : 1
    call wplus#ai#ui#preview_insert_after(l:buf, l:lnum, l:code)
endfunction

function! wplus#ai#chat#clear() abort
    let s:history = []
    let s:selection = {}
    let s:pending = 0
    let s:last_error = ''
    call s:render()
endfunction

function! wplus#ai#chat#_test_set_send_interceptor(fn) abort
    let s:send_interceptor = a:fn
endfunction

function! wplus#ai#chat#_test_clear_send_interceptor() abort
    let s:send_interceptor = v:null
endfunction

function! wplus#ai#chat#_test_history() abort
    return deepcopy(s:history)
endfunction

function! wplus#ai#chat#_test_build_prompt(prompt) abort
    return s:build_expanded_prompt(a:prompt)
endfunction

function! wplus#ai#chat#_test_deliver_error(message) abort
    call s:on_error(a:message)
endfunction

function! wplus#ai#chat#_test_is_pending() abort
    return s:pending
endfunction
