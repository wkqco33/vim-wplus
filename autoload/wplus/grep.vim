" wplus/grep.vim — fast grep integration with history and advanced search

if exists('g:autoloaded_wplus_grep') | finish | endif
let g:autoloaded_wplus_grep = 1

let s:search_history = [] " Search history list

function! s:backend_spec(name) abort
    if a:name ==# 'rg' && executable('rg')
        let l:prg = 'rg --vimgrep --smart-case'
        if !get(g:, 'wplus_grep_ignore_vcs', 1)
            let l:prg .= ' --no-ignore-vcs'
        endif
        return {
            \ 'name': 'rg',
            \ 'grepprg': l:prg,
            \ 'format': '%f:%l:%c:%m',
            \ 'supports_ere': 1,
            \ }
    elseif a:name ==# 'git' && executable('git') && !empty(wplus#util#find_git_root(getcwd()))
        return {
            \ 'name': 'git',
            \ 'grepprg': 'git grep -n --column',
            \ 'format': '%f:%l:%c:%m',
            \ 'supports_ere': 1,
            \ }
    elseif a:name ==# 'grep' && executable('grep')
        return {
            \ 'name': 'grep',
            \ 'grepprg': 'grep -RIn $* .',
            \ 'format': '%f:%l:%m',
            \ 'supports_ere': 1,
            \ }
    elseif a:name ==# 'findstr' && has('win32')
        return {
            \ 'name': 'findstr',
            \ 'grepprg': 'findstr /S /N /P $* *',
            \ 'format': '%f:%l:%m',
            \ 'supports_ere': 0,
            \ }
    endif
    return {}
endfunction

function! wplus#grep#backend() abort
    let l:pref = get(g:, 'wplus_grep_backend', '')
    if !empty(l:pref)
        let l:spec = s:backend_spec(l:pref)
        if !empty(l:spec)
            return l:spec
        endif
    endif
    for l:candidate in ['rg', 'git', 'grep', 'findstr']
        let l:spec = s:backend_spec(l:candidate)
        if !empty(l:spec)
            return l:spec
        endif
    endfor
    return {}
endfunction

function! s:configure_grep() abort
    let l:b = wplus#grep#backend()
    if empty(l:b)
        call wplus#util#warn_msg('grep', 'no grep backend found — install ripgrep (rg) for :grep support')
        return
    endif
    let &grepprg = l:b.grepprg
    let &grepformat = l:b.format
endfunction

function! s:escape_regex(text) abort
    return substitute(a:text, '[\\.^$*+?(){}|\[\]]', '\\&', 'g')
endfunction

function! s:get_visual_text() abort
    let [l:line_start, l:col_start] = getpos("'<")[1:2]
    let [l:line_end, l:col_end] = getpos("'>")[1:2]
    let l:lines = getline(l:line_start, l:line_end)
    if empty(l:lines)
        return ''
    endif

    let l:last_line = l:lines[-1]
    if &selection ==# 'inclusive'
        let l:end_char_len = max([1, strlen(matchstr(l:last_line, '.', l:col_end - 1))])
        let l:end_bytes = l:col_end - 1 + l:end_char_len
    else
        let l:end_bytes = max([0, l:col_end - 1])
    endif
    let l:lines[-1] = strpart(l:last_line, 0, l:end_bytes)
    let l:lines[0]  = strpart(l:lines[0], max([0, l:col_start - 1]))
    return trim(substitute(join(l:lines, "\n"), '\_s\+', ' ', 'g'))
endfunction

function! s:add_to_history(query) abort
    " Add to history, avoid duplicates
    if !empty(a:query) && (empty(s:search_history) || s:search_history[-1] !=# a:query)
        call add(s:search_history, a:query)
        " Limit history size
        if len(s:search_history) > 100
            call remove(s:search_history, 0)
        endif
    endif
endfunction

let g:wplus_grep_max_results = get(g:, 'wplus_grep_max_results', 5000)
let s:grep_job = v:null
let s:grep_request = {}
let s:grep_buffer = []
let s:grep_count = 0

function! s:flush_grep_buffer(...) abort
    let l:buf = a:0 > 0 ? a:1 : s:grep_buffer
    if empty(l:buf) | return | endif
    let l:efm = !empty(&grepformat) ? &grepformat : &errorformat
    call setqflist([], 'a', {'lines': l:buf, 'efm': l:efm})
    if a:0 == 0
        let s:grep_buffer = []
    endif
endfunction

function! s:on_grep_out(req, ch, msg) abort
    if a:req isnot s:grep_request
        return
    endif
    if a:req.count >= g:wplus_grep_max_results
        if type(a:req.job) == v:t_job && job_status(a:req.job) ==# 'run'
            silent! call job_stop(a:req.job)
        endif
        return
    endif
    call add(a:req.buffer, a:msg)
    let a:req.count += 1
    if len(a:req.buffer) >= 50
        call s:flush_grep_buffer(a:req.buffer)
        let a:req.buffer = []
    endif
endfunction

function! wplus#grep#search_async(args) abort
    call s:configure_grep()
    let l:prev_job = s:grep_job
    let s:grep_request = {}
    let s:grep_job = v:null
    if type(l:prev_job) == v:t_job && job_status(l:prev_job) ==# 'run'
        silent! call job_stop(l:prev_job)
    endif
    call setqflist([], 'r')
    let s:grep_buffer = []
    let s:grep_count = 0
    call s:add_to_history(a:args)
    call wplus#util#info_msg('grep', 'Searching for: ' . a:args . '...')

    let l:b = wplus#grep#backend()
    if empty(l:b)
        call wplus#util#warn_msg('grep', 'no grep backend found — install ripgrep (rg) for search support')
        return
    endif

    let l:cmd = []
    if l:b.name ==# 'rg'
        let l:cmd = ['rg', '--vimgrep', '--smart-case']
        if !get(g:, 'wplus_grep_ignore_vcs', 1)
            call add(l:cmd, '--no-ignore-vcs')
        endif
        " An explicit path keeps ripgrep from waiting on the job's stdin pipe.
        call extend(l:cmd, ['--', a:args, '.'])
    elseif l:b.name ==# 'git'
        let l:cmd = ['git', 'grep', '-n', '--column', '--', a:args]
    elseif l:b.name ==# 'grep'
        let l:cmd = ['grep', '-RIn', '--', a:args, '.']
    elseif l:b.name ==# 'findstr'
        let l:cmd = ['findstr', '/S', '/N', '/P', a:args, '*']
    endif

    let l:req = {'buffer': [], 'count': 0, 'job': v:null}
    let s:grep_request = l:req
    let s:grep_job = job_start(l:cmd, {
        \ 'out_cb': function('s:on_grep_out', [l:req]),
        \ 'close_cb': {ch -> s:on_grep_complete(l:req)},
        \ })
    let l:req.job = s:grep_job
endfunction

function! s:on_grep_complete(req) abort
    if a:req isnot s:grep_request
        return
    endif
    call s:flush_grep_buffer(a:req.buffer)
    let a:req.buffer = []
    let s:grep_job = v:null
    let s:grep_request = {}
    let l:qf = getqflist()
    if empty(l:qf)
        if getcmdwintype() ==# ''
            cclose
        endif
        call wplus#util#warn_msg('grep', 'No matches found')
    else
        if getcmdwintype() ==# ''
            botright copen
        endif
        call wplus#util#info_msg('grep', 'Found ' . len(l:qf) . ' match(es)')
    endif
endfunction

function! wplus#grep#_test_push_line(line) abort
    call add(s:grep_buffer, a:line)
endfunction

function! wplus#grep#_test_flush() abort
    call s:flush_grep_buffer()
endfunction

function! wplus#grep#search(args) abort
    call wplus#grep#search_async(a:args)
endfunction

function! wplus#grep#search_visual() abort
    let l:text = s:get_visual_text()
    if empty(l:text) | return | endif
    " No shellescape(): the pattern is passed as a job_start() list element, so
    " it reaches the backend as a single argv entry with no shell in between.
    " Escaping here made the quotes part of the search pattern itself.
    call wplus#grep#search(s:escape_regex(l:text))
endfunction

function! wplus#grep#search_regex() abort
    let l:pattern = input('Regex pattern: ', get(s:search_history, -1, ''))
    if empty(l:pattern) | return | endif
    call wplus#grep#search(l:pattern)
endfunction

function! wplus#grep#search_word() abort
    let l:word = expand('<cword>')
    if empty(l:word) | return | endif
    " See search_visual(): argv list form needs no shell quoting.
    call wplus#grep#search(l:word)
endfunction

function! wplus#grep#setup() abort
    call s:configure_grep()

    " Commands
    command! -nargs=+ -complete=file Wgrep      call wplus#grep#search(<q-args>)
    command! -nargs=0                  WgrepRx   call wplus#grep#search_regex()
    command! -nargs=0                  WgrepWord call wplus#grep#search_word()

    " Mappings
    nnoremap <silent> <leader>fg :WgrepWord<CR>
    nnoremap <silent> <leader>fG :WgrepRx<CR>
    xnoremap <silent> <leader>fg :<C-u>call wplus#grep#search_visual()<CR>
endfunction

