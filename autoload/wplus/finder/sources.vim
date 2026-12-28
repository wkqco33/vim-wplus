" wplus/finder/sources.vim — File, buffer and MRU sources for finder

if exists('g:autoloaded_wplus_finder_sources') | finish | endif
let g:autoloaded_wplus_finder_sources = 1

let s:file_request = {}
let s:file_job = v:null

function! wplus#finder#sources#on_file_job_output(request, channel, lines) abort
    if a:request isnot s:file_request
        return
    endif
    let l:limit = 50000
    if len(a:request.items) >= l:limit
        return
    endif
    if type(a:lines) == v:t_list
        let l:rem = l:limit - len(a:request.items)
        call extend(a:request.items, a:lines[: l:rem - 1])
    else
        call add(a:request.items, a:lines)
    endif
    if len(a:request.items) >= l:limit && type(s:file_job) == v:t_job && job_status(s:file_job) ==# 'run'
        silent! call job_stop(s:file_job)
    endif
endfunction

function! wplus#finder#sources#finish_file_request(request) abort
    " Exit may arrive before the channel has delivered all output.
    if a:request isnot s:file_request || !a:request.closed || a:request.status is v:null
        return
    endif
    let s:file_request = {}
    let s:file_job = v:null
    if a:request.status != 0
        call wplus#util#warn_msg('finder', 'file search failed (exit ' . a:request.status . ')')
        return
    endif
    try
        call wplus#finder#open(filter(a:request.items, '!empty(v:val)'), 'edit', 'Find Files')
    catch
        call wplus#util#log_exception('finder', 'file search result handler failed', v:exception)
        call wplus#util#warn_msg('finder', 'file search result handler failed: ' . v:exception)
    endtry
endfunction

function! wplus#finder#sources#on_file_job_close(request, channel) abort
    let a:request.closed = 1
    call wplus#finder#sources#finish_file_request(a:request)
endfunction

function! wplus#finder#sources#on_file_job_exit(request, job, status) abort
    let a:request.status = a:status
    call wplus#finder#sources#finish_file_request(a:request)
endfunction

function! wplus#finder#sources#files() abort
    let l:previous = s:file_job
    let s:file_request = {}
    let s:file_job = v:null
    if type(l:previous) == v:t_job && job_status(l:previous) ==# 'run'
        call job_stop(l:previous)
    endif
    if executable('rg')
        let l:cmd = ['rg', '--files']
    elseif executable('git')
        let l:cmd = ['git', 'ls-files']
    else
        let l:items = glob('**/*', 0, 1)
        call filter(l:items, '!isdirectory(v:val)')
        call wplus#finder#open(l:items, 'edit', 'Find Files')
        return
    endif
    let l:request = {'items': [], 'closed': 0, 'status': v:null}
    let s:file_request = l:request
    let s:file_job = job_start(l:cmd, {
        \ 'out_mode': 'nl',
        \ 'out_cb': function('wplus#finder#sources#on_file_job_output', [l:request]),
        \ 'close_cb': function('wplus#finder#sources#on_file_job_close', [l:request]),
        \ 'exit_cb': function('wplus#finder#sources#on_file_job_exit', [l:request]),
        \ })
    if job_status(s:file_job) ==# 'fail'
        let s:file_request = {}
        let s:file_job = v:null
        call wplus#util#error_msg('finder', 'failed to start file search')
    endif
endfunction

function! wplus#finder#sources#buffers() abort
    let l:bufs = filter(getbufinfo({'buflisted':1}), 'v:val.name != ""')
    let l:items = map(l:bufs, 'fnamemodify(v:val.name, ":.")')
    call wplus#finder#open(l:items, 'buffer', 'Find Buffers')
endfunction

function! wplus#finder#sources#mru() abort
    let l:items = filter(copy(v:oldfiles), 'filereadable(v:val)')
    let l:items = map(l:items, 'fnamemodify(v:val, ":.")')
    call wplus#finder#open(l:items, 'edit', 'Recent Files')
endfunction

function! wplus#finder#sources#cancel() abort
    if type(s:file_job) == v:t_job && job_status(s:file_job) ==# 'run'
        silent! call job_stop(s:file_job)
    endif
    let s:file_job = v:null
    let s:file_request = {}
endfunction
