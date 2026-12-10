" wplus/largefile.vim — Automatic lightweight mode for large files

if exists('g:autoloaded_wplus_largefile') | finish | endif
let g:autoloaded_wplus_largefile = 1

function! wplus#largefile#is_large(path) abort
    if empty(a:path) || !filereadable(a:path)
        return 0
    endif
    let l:limit = get(g:, 'wplus_largefile_size', 1048576)
    if l:limit <= 0
        return 0
    endif
    return getfsize(a:path) >= l:limit
endfunction

function! s:on_buf_read_pre(file) abort
    if !wplus#largefile#is_large(a:file)
        let b:wplus_largefile = 0
        return
    endif
    let b:wplus_largefile = 1
    setlocal noswapfile noundofile
    setlocal foldmethod=manual nofoldenable
    setlocal bufhidden=unload
endfunction

function! s:on_buf_read_post() abort
    if !get(b:, 'wplus_largefile', 0)
        return
    endif
    setlocal syntax=OFF
    setlocal foldmethod=manual nofoldenable
    if exists('*wplus#indent#disable')
        call wplus#indent#disable()
    endif
    call wplus#util#info_msg('largefile', 'Lightweight mode enabled (> ' . (get(g:, 'wplus_largefile_size', 1048576) / 1024) . ' KB)')
endfunction

function! wplus#largefile#setup() abort
    let g:wplus_largefile_size = get(g:, 'wplus_largefile_size', 1048576)
    augroup wplus_largefile
        autocmd!
        autocmd BufReadPre  * call s:on_buf_read_pre(expand('<afile>:p'))
        autocmd BufReadPost * call s:on_buf_read_post()
    augroup END
endfunction
