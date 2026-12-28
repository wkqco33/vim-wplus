" wplus/util.vim — Utility functions for error handling and common operations

if exists('g:autoloaded_wplus_util') | finish | endif
let g:autoloaded_wplus_util = 1

" Standard error message format: [wplus-<module>] message
function! s:display(hl, message) abort
    if !empty(a:hl)
        execute 'echohl ' . a:hl
    endif
    try
        echomsg a:message
    finally
        if !empty(a:hl)
            echohl None
        endif
    endtry
endfunction

function! wplus#util#error(message) abort
    let v:errmsg = a:message
    call wplus#log#log('error', 'wplus', a:message)
    call s:display('ErrorMsg', a:message)
endfunction

function! wplus#util#warn(message) abort
    call wplus#log#log('warn', 'wplus', a:message)
    call s:display('WarningMsg', a:message)
endfunction

function! wplus#util#info(message) abort
    call wplus#log#log('info', 'wplus', a:message)
    call s:display('', a:message)
endfunction

" Log a message without displaying it (internal debug/error tracing).
function! wplus#util#log(level, module, message) abort
    call wplus#log#log(a:level, a:module, a:message)
endfunction

function! wplus#util#log_exception(module, context, exception) abort
    call wplus#log#log('error', a:module, a:context . ': ' . a:exception)
endfunction

" Log message with module prefix
function! wplus#util#error_msg(module, message) abort
    let l:text = '[wplus-' . a:module . '] ' . a:message
    let v:errmsg = l:text
    call wplus#log#log('error', a:module, a:message)
    call s:display('ErrorMsg', l:text)
endfunction

function! wplus#util#warn_msg(module, message) abort
    call wplus#log#log('warn', a:module, a:message)
    call s:display('WarningMsg', '[wplus-' . a:module . '] ' . a:message)
endfunction

function! wplus#util#info_msg(module, message) abort
    call wplus#log#log('info', a:module, a:message)
    call s:display('', '[wplus-' . a:module . '] ' . a:message)
endfunction

function! wplus#util#null_redirect() abort
    return has('win32') ? '2>nul' : '2>/dev/null'
endfunction

" Strip a:root prefix from a:file to get a path relative to the repo root.
" git commands (rev-parse --show-toplevel, etc.) always return '/'-separated
" paths, while expand('%:p')/fnamemodify() return native paths ('\' on
" Windows unless 'shellslash' is set). Normalize both to '/' before comparing
" so the prefix match works regardless of which style either side used.
function! wplus#util#relpath(root, file) abort
    let l:root = substitute(a:root, '\m\\', '/', 'g')
    let l:file = substitute(a:file, '\m\\', '/', 'g')
    return l:file[: len(l:root)] ==# l:root . '/' ? l:file[len(l:root) + 1 :] : a:file
endfunction

let s:git_root_cache = {}

function! wplus#util#clear_git_root_cache() abort
    let s:git_root_cache = {}
endfunction

function! wplus#util#channel_key(ch_or_job) abort
    if type(a:ch_or_job) == v:t_job
        return string(job_getchannel(a:ch_or_job))
    endif
    return string(a:ch_or_job)
endfunction

function! wplus#util#find_git_root(dir) abort
    if a:dir =~# '\m^\\\\' || a:dir =~# '\m^//' | return '' | endif
    if has_key(s:git_root_cache, a:dir) | return s:git_root_cache[a:dir] | endif
    let l:curr = a:dir
    let l:prev = ''
    while l:curr !=# l:prev
        let l:marker = l:curr . '/.git'
        " Worktrees and submodules use a gitfile instead of a .git directory.
        if isdirectory(l:marker) || (filereadable(l:marker)
            \ && get(readfile(l:marker, '', 1), 0, '') =~# '\m^gitdir: .')
            let s:git_root_cache[a:dir] = l:curr
            return l:curr
        endif
        let l:prev = l:curr
        let l:curr = fnamemodify(l:curr, ':h')
    endwhile
    let s:git_root_cache[a:dir] = ''
    return ''
endfunction

function! wplus#util#ensure_bufloaded(path) abort
    let l:abs = fnamemodify(a:path, ':p')
    if bufnr(l:abs) == -1
        silent execute 'badd ' . fnameescape(l:abs)
    endif
    let l:bufnr = bufnr(l:abs)
    if !bufloaded(l:bufnr)
        call bufload(l:bufnr)
    endif
    return l:bufnr
endfunction

function! wplus#util#popup_options(overrides) abort
    let l:opts = {
        \ 'border': [1, 1, 1, 1],
        \ 'padding': [0, 1, 0, 1],
        \ 'wrap': 1,
        \ 'maxwidth': 80,
        \ }
    if type(a:overrides) == v:t_dict
        call extend(l:opts, a:overrides)
    endif
    return l:opts
endfunction

function! wplus#util#goto_edit_window() abort
    if empty(&buftype) && !&previewwindow && bufname('%') !~# '\mWplusExplorer'
        return win_getid()
    endif
    let l:cur_win = win_getid()
    silent! wincmd p
    if win_getid() != l:cur_win && empty(&buftype) && !&previewwindow && bufname('%') !~# '\mWplusExplorer'
        return win_getid()
    endif
    for l:w in range(1, winnr('$'))
        let l:buf = winbufnr(l:w)
        if empty(getbufvar(l:buf, '&buftype')) && !getwinvar(l:w, '&previewwindow') && bufname(l:buf) !~# '\mWplusExplorer'
            let l:id = win_getid(l:w)
            call win_gotoid(l:id)
            return l:id
        endif
    endfor
    call win_gotoid(l:cur_win)
    rightbelow vsplit
    return win_getid()
endfunction

function! wplus#util#fit_display(text, max_width) abort
    if a:max_width <= 0
        return ''
    endif
    if strdisplaywidth(a:text) <= a:max_width
        return a:text
    endif
    if a:max_width == 1
        return '…'
    endif
    let l:chars = split(a:text, '\m\zs')
    let l:out = ''
    let l:used = 0
    for l:ch in l:chars
        let l:cw = strdisplaywidth(l:ch)
        if l:used + l:cw > a:max_width - 1
            break
        endif
        let l:out .= l:ch
        let l:used += l:cw
    endfor
    return l:out . '…'
endfunction

augroup WplusUtil
    autocmd!
    autocmd DirChanged * call wplus#util#clear_git_root_cache()
augroup END
