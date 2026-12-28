" wplus/log.vim — Central logging: levels, file sink, recent-message buffer

if exists('g:autoloaded_wplus_log') | finish | endif
let g:autoloaded_wplus_log = 1

let s:level_names = ['', 'ERROR', 'WARN', 'INFO', 'DEBUG']
let s:level_numbers = {'error': 1, 'warn': 2, 'warning': 2, 'info': 3, 'debug': 4}
let s:recent = []
let s:max_recent = 50
let s:file_warned = 0

" Default log location avoids the current working directory (project roots).
function! s:default_file() abort
    let l:base = ''
    if !empty($XDG_STATE_HOME)
        let l:base = $XDG_STATE_HOME
    elseif has('win32') && !empty($LOCALAPPDATA)
        let l:base = $LOCALAPPDATA
    elseif !empty($HOME)
        let l:base = $HOME . '/.local/state'
    elseif !empty($USERPROFILE)
        let l:base = $USERPROFILE . '/AppData/Local'
    endif
    if empty(l:base)
        let l:base = fnamemodify(tempname(), ':h')
    endif
    return l:base . '/wplus/wplus.log'
endfunction

function! s:level_number(level) abort
    if type(a:level) == v:t_number
        return a:level
    endif
    return get(s:level_numbers, tolower(a:level), 0)
endfunction

function! wplus#log#level() abort
    let l:level = get(g:, 'wplus_log_level', 0)
    return type(l:level) == v:t_number ? l:level : 0
endfunction

function! wplus#log#max_bytes() abort
    let l:max = get(g:, 'wplus_log_max_bytes', 1048576)
    return type(l:max) == v:t_number && l:max > 0 ? l:max : 1048576
endfunction

function! wplus#log#payload() abort
    return get(g:, 'wplus_log_payload', 0) ? 1 : 0
endfunction

function! wplus#log#file() abort
    let l:file = get(g:, 'wplus_log_file', '')
    if type(l:file) == v:t_string && !empty(l:file)
        return expand(l:file)
    endif
    return s:default_file()
endfunction

" Legacy LSP flags (wplus_lsp_log_enabled / wplus_lsp_debug) still turn on
" debug logging for the lsp module only.
function! wplus#log#enabled(level, ...) abort
    let l:level = wplus#log#level()
    if a:0 && a:1 ==# 'lsp'
                \ && (get(g:, 'wplus_lsp_log_enabled', 0) || get(g:, 'wplus_lsp_debug', 0))
        let l:level = max([l:level, 4])
    endif
    return l:level >= s:level_number(a:level)
endfunction

function! s:sanitize(text) abort
    let l:out = []
    for l:ch in split(a:text, '\m\zs')
        let l:n = char2nr(l:ch)
        if l:n >= 32 && l:n != 127
            call add(l:out, l:ch)
        elseif l:n == 9 || l:n == 10 || l:n == 13
            call add(l:out, ' ')
        endif
    endfor
    return join(l:out, '')
endfunction

" Mask credential-like substrings and clamp length before anything is logged.
function! wplus#log#redact(text, ...) abort
    let l:max = a:0 ? a:1 : 4096
    let l:text = substitute(a:text, '\m\C[\r\n\t]\+', ' ', 'g')
    let l:text = substitute(l:text, '\m\c\%(authorization\|x-api-key\)\s*[:=]\s*[^,;]\+',
                \ '[REDACTED]', 'g')
    let l:text = substitute(l:text, '\m\c\%(bearer\|basic\)\s\+[^,;[:space:]]\+',
                \ '[REDACTED]', 'g')
    let l:text = substitute(l:text,
                \ '\m\c\%(api[_-]\?key\|access[_-]\?token\|refresh[_-]\?token\|secret\|password\|passwd\|token\)\s*[:=]\s*["'']\?[^"'',;[:space:]]\+',
                \ '[REDACTED]', 'g')
    let l:text = substitute(l:text, '\m\C\%(sk\|pk\|ghp\|gho\|ghs\|glpat\|xox[baprs]\)-[A-Za-z0-9_-]\{8,\}',
                \ '[REDACTED]', 'g')
    let l:text = substitute(l:text, '\m\C\w\+://[^/@[:space:]]\+@', '[REDACTED]@', 'g')
    if l:max > 0 && strchars(l:text) > l:max
        let l:text = strcharpart(l:text, 0, l:max) . '... [truncated]'
    endif
    return l:text
endfunction

function! s:rotate(path) abort
    let l:old = a:path . '.1'
    if filereadable(l:old)
        call delete(l:old)
    endif
    call rename(a:path, l:old)
endfunction

function! s:append_file(level, module, message) abort
    let l:path = wplus#log#file()
    let l:dir = fnamemodify(l:path, ':h')
    try
        if !isdirectory(l:dir)
            call mkdir(l:dir, 'p', 0700)
        endif
        if filereadable(l:path) && getfsize(l:path) > wplus#log#max_bytes()
            call s:rotate(l:path)
        endif
        let l:created = !filereadable(l:path)
        let l:line = printf('[%s][%s][%s] %s',
                    \ strftime('%Y-%m-%d %H:%M:%S'), s:level_names[a:level],
                    \ a:module, s:sanitize(wplus#log#redact(a:message, 2048)))
        call writefile([l:line], l:path, 'a')
        if l:created && !has('win32')
            call setfperm(l:path, 'rw-------')
        endif
    catch
        " Avoid recursing through the logger when the sink itself fails.
        if !s:file_warned
            let s:file_warned = 1
            echohl WarningMsg
            echomsg '[wplus-log] cannot write log file ' . l:path . ': ' . v:exception
            echohl None
        endif
    endtry
endfunction

" Record a message. Errors and warnings are kept in the recent ring buffer;
" the file sink is only written when the effective level allows it.
function! wplus#log#log(level, module, message) abort
    let l:level = s:level_number(a:level)
    if l:level < 1 || l:level > 4
        return
    endif
    let l:msg = type(a:message) == v:t_string ? a:message : string(a:message)
    if l:level <= 2
        let l:entry = {
                    \ 'time': localtime(),
                    \ 'level': l:level == 1 ? 'error' : 'warn',
                    \ 'module': a:module,
                    \ 'message': l:msg,
                    \ }
        call add(s:recent, l:entry)
        if len(s:recent) > s:max_recent
            call remove(s:recent, 0, len(s:recent) - s:max_recent - 1)
        endif
    endif
    if !wplus#log#enabled(l:level, a:module)
        return
    endif
    call s:append_file(l:level, a:module, l:msg)
endfunction

function! wplus#log#recent() abort
    return deepcopy(s:recent)
endfunction

function! wplus#log#clear_recent() abort
    let s:recent = []
endfunction

function! s:tail(list, count) abort
    if a:count <= 0 || empty(a:list)
        return []
    endif
    return a:list[max([0, len(a:list) - a:count]) :]
endfunction

function! wplus#log#show(...) abort
    let l:count = 100
    if a:0 && type(a:1) == v:t_string && a:1 =~# '\m^\d\+$'
        let l:count = str2nr(a:1)
    elseif a:0 && type(a:1) == v:t_number
        let l:count = a:1
    endif
    if l:count <= 0
        let l:count = 100
    endif

    let l:path = wplus#log#file()
    let l:lines = [
                \ 'wplus log: ' . l:path,
                \ printf('level: %d (0=off, 1=error, 2=warn, 3=info, 4=debug)  payload: %s',
                \     wplus#log#level(), wplus#log#payload() ? 'on' : 'off'),
                \ '',
                \ 'Recent errors/warnings:',
                \ ]
    let l:recent = s:tail(wplus#log#recent(), l:count)
    if empty(l:recent)
        call add(l:lines, '  (none)')
    else
        for l:e in l:recent
            call add(l:lines, printf('  %s [%s] [wplus-%s] %s',
                        \ strftime('%H:%M:%S', l:e.time), l:e.level, l:e.module, l:e.message))
        endfor
    endif
    call add(l:lines, '')
    call add(l:lines, 'Log file tail:')
    if filereadable(l:path)
        try
            let l:tail = s:tail(readfile(l:path), l:count)
            if empty(l:tail)
                call add(l:lines, '  (empty)')
            else
                call extend(l:lines, l:tail)
            endif
        catch
            call add(l:lines, '  (cannot read log file: ' . v:exception . ')')
        endtry
    else
        call add(l:lines, '  (no log file)')
    endif

    let l:existing = bufnr('__WplusLog__')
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
        if &modified || &buftype !=# ''
            botright new
        else
            enew
        endif
        silent! execute 'file __WplusLog__'
    endif
    setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted nomodifiable
    setlocal modifiable
    silent %delete _
    call setline(1, l:lines)
    setlocal nomodifiable
    syntax clear
    syntax match WplusLogLevel /\[ERROR\]/
    syntax match WplusLogWarn /\[WARN\]/
    hi default link WplusLogLevel ErrorMsg
    hi default link WplusLogWarn WarningMsg
    nnoremap <buffer> <silent> q :execute winnr('$') == 1 ? 'enew' : 'close'<CR>
endfunction
