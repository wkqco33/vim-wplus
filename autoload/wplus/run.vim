" wplus/run.vim — Filetype-aware code runner / build system
" <leader>rr runs the current file; <leader>rb runs the build command.
" Configure per-filetype with g:wplus_run_commands / g:wplus_build_commands.

if exists('g:autoloaded_wplus_run') | finish | endif
let g:autoloaded_wplus_run = 1

" Default run commands per filetype.  %s is replaced with the file path.
" Override or extend in your vimrc with g:wplus_run_commands.
let s:default_run = {
    \ 'python':     'python3 %s',
    \ 'javascript': 'node %s',
    \ 'typescript': 'ts-node %s',
    \ 'lua':        'lua %s',
    \ 'ruby':       'ruby %s',
    \ 'sh':         'bash %s',
    \ 'bash':       'bash %s',
    \ 'zsh':        'zsh %s',
    \ 'perl':       'perl %s',
    \ 'php':        'php %s',
    \ 'r':          'Rscript %s',
    \ 'go':         'go run %s',
    \ 'rust':       'rustc %s && ./%r',
    \ 'c':          'cc %s -o %o && %o',
    \ 'cpp':        'c++ %s -o %o && %o',
    \ }

" Default build commands per marker file (project-root based).
let s:default_build = {
    \ 'Makefile':      'make',
    \ 'package.json':  'npm run build',
    \ 'Cargo.toml':    'cargo build',
    \ 'go.mod':        'go build ./...',
    \ 'build.gradle':  './gradlew build',
    \ 'pom.xml':       'mvn package -q',
    \ 'CMakeLists.txt': 'cmake --build build',
    \ }

let g:wplus_run_commands   = get(g:, 'wplus_run_commands', {})
let g:wplus_build_commands = get(g:, 'wplus_build_commands', {})
let g:wplus_test_commands  = get(g:, 'wplus_test_commands', {})
let g:wplus_run_use_terminal = get(g:, 'wplus_run_use_terminal', 1)

" ── helpers ───────────────────────────────────────────────────────────────

function! s:expand_cmd(tpl, file) abort
    let l:stem = fnamemodify(a:file, ':t:r')   " filename without extension
    let l:cmd = substitute(a:tpl, '\m%s', escape(shellescape(a:file), '\&~'), 'g')
    let l:cmd = substitute(l:cmd, '\m%r', escape(shellescape(l:stem), '\&~'), 'g')
    if l:cmd =~# '\m%o'
        let l:output = tempname()
        let l:quoted = shellescape(l:output)
        let l:cmd = substitute(l:cmd, '\m%o', escape(l:quoted, '\&~'), 'g')
        " Run inside a POSIX subshell so cleanup + exit code work in quickfix
        " without terminating an interactive terminal buffer.
        let l:cmd = '( ' . l:cmd . '; rc=$?; rm -f ' . l:quoted . '; exit $rc )'
    endif
    return l:cmd
endfunction

function! s:save_if_writable() abort
    if &modified && !&readonly && empty(&buftype) && !empty(expand('%'))
        silent write
    endif
endfunction

function! s:run_in_terminal(cmd) abort
    if !exists('*wplus#terminal#toggle')
        call wplus#util#error_msg('run', 'terminal module not loaded')
        return
    endif
    " Open terminal, send the command
    let l:term_buf = s:ensure_terminal()
    if l:term_buf == -1 | return | endif
    call s:send_to_term(l:term_buf, a:cmd)
endfunction

function! s:ensure_terminal() abort
    " Reuse existing running terminal buffer or create a new one
    for l:b in range(1, bufnr('$'))
        if getbufvar(l:b, '&buftype') ==# 'terminal' && bufloaded(l:b)
                    \ && (!exists('*wplus#terminal#is_running') || wplus#terminal#is_running(l:b))
            let l:win = bufwinid(l:b)
            if l:win == -1
                execute 'botright 12split'
                execute 'buffer ' . l:b
            else
                call win_gotoid(l:win)
            endif
            return l:b
        endif
    endfor
    " Create new terminal
    execute 'botright 12split'
    if has('nvim')
        terminal
    else
        terminal ++curwin ++close
    endif
    return bufnr('%')
endfunction

function! s:send_to_term(bufnr, cmd) abort
    let l:win = bufwinid(a:bufnr)
    if l:win == -1 | return | endif
    call win_gotoid(l:win)
    if has('nvim')
        call chansend(getbufvar(a:bufnr, 'terminal_job_id', -1), a:cmd . "\n")
    else
        call term_sendkeys(a:bufnr, a:cmd . "\r")
    endif
    startinsert
endfunction

function! s:run_in_quickfix(cmd) abort
    " Use :make-style async execution via job
    let l:lines = []
    call setqflist([], 'r', {'title': '[wplus-run] ' . a:cmd})
    copen
    let l:job = job_start(['sh', '-c', a:cmd], {
        \ 'out_cb':   {_, l -> s:qf_add(l)},
        \ 'err_cb':   {_, l -> s:qf_add(l)},
        \ 'close_cb': {_ -> s:qf_done(a:cmd)},
        \ })
endfunction

function! s:qf_add(line) abort
    call setqflist([], 'a', {'lines': [a:line]})
    " Scroll to bottom
    let l:qfwin = getqflist({'winid': 1}).winid
    if l:qfwin > 0
        call win_execute(l:qfwin, 'normal! G')
    endif
endfunction

function! s:qf_done(cmd) abort
    call wplus#util#info_msg('run', 'finished: ' . a:cmd)
endfunction

" ── public API ────────────────────────────────────────────────────────────

function! wplus#run#run() abort
    call s:save_if_writable()

    let l:ft = &filetype
    let l:file = expand('%:p')
    if empty(l:file)
        call wplus#util#warn_msg('run', 'no file to run')
        return
    endif

    " User override > defaults
    let l:cmds = extend(copy(s:default_run), g:wplus_run_commands)
    if !has_key(l:cmds, l:ft)
        call wplus#util#warn_msg('run', 'no run command for filetype: ' . l:ft
                    \ . '. Set g:wplus_run_commands["' . l:ft . '"] = "your_cmd %s"')
        return
    endif

    let l:cmd = s:expand_cmd(l:cmds[l:ft], l:file)
    call wplus#util#info_msg('run', l:cmd)

    if g:wplus_run_use_terminal
        call s:run_in_terminal(l:cmd)
    else
        call s:run_in_quickfix(l:cmd)
    endif
endfunction

function! wplus#run#build() abort
    call s:save_if_writable()

    let l:root = wplus#root#find_root()
    if empty(l:root) | let l:root = getcwd() | endif

    let l:build_cmds = extend(copy(s:default_build), g:wplus_build_commands)
    for [l:marker, l:cmd] in items(l:build_cmds)
        if filereadable(l:root . '/' . l:marker) || isdirectory(l:root . '/' . l:marker)
            let l:full_cmd = 'cd ' . shellescape(l:root) . ' && ' . l:cmd
            call wplus#util#info_msg('run', 'build: ' . l:cmd)
            if g:wplus_run_use_terminal
                call s:run_in_terminal(l:full_cmd)
            else
                call s:run_in_quickfix(l:full_cmd)
            endif
            return
        endif
    endfor

    call wplus#util#warn_msg('run', 'no build system detected in ' . l:root)
endfunction

let s:default_test = {
    \ 'package.json':  'npm test',
    \ 'Cargo.toml':    'cargo test',
    \ 'go.mod':        'go test ./...',
    \ 'Makefile':      'make test',
    \ 'pytest.ini':    'pytest',
    \ 'setup.py':      'python -m pytest',
    \ 'pyproject.toml': 'python -m pytest',
    \ }

function! s:resolve_test_cmd(root, ...) abort
    let l:test_cmds = extend(copy(s:default_test), get(g:, 'wplus_test_commands', {}))
    let l:available = a:0 > 0 ? a:1 : []
    for [l:marker, l:cmd] in items(l:test_cmds)
        if (!empty(l:available) && index(l:available, l:marker) >= 0) ||
            \ (empty(l:available) && (filereadable(a:root . '/' . l:marker) || isdirectory(a:root . '/' . l:marker)))
            return l:cmd
        endif
    endfor
    return ''
endfunction

function! wplus#run#test() abort
    call s:save_if_writable()

    let l:root = wplus#root#find_root()
    if empty(l:root) | let l:root = getcwd() | endif

    let l:cmd = s:resolve_test_cmd(l:root)
    if !empty(l:cmd)
        let l:full_cmd = 'cd ' . shellescape(l:root) . ' && ' . l:cmd
        call wplus#util#info_msg('run', 'test: ' . l:cmd)
        if g:wplus_run_use_terminal
            call s:run_in_terminal(l:full_cmd)
        else
            call s:run_in_quickfix(l:full_cmd)
        endif
        return
    endif

    call wplus#util#warn_msg('run', 'no test system detected in ' . l:root)
endfunction

function! wplus#run#_test_qf_add(line) abort
    call s:qf_add(a:line)
endfunction

function! wplus#run#_test_resolve_test_cmd(root, available) abort
    return s:resolve_test_cmd(a:root, a:available)
endfunction

function! wplus#run#_test_expand_cmd(tpl, file) abort
    return s:expand_cmd(a:tpl, a:file)
endfunction

" ── setup ─────────────────────────────────────────────────────────────────

function! wplus#run#collect_tasks(root) abort
    if empty(a:root) | return [] | endif
    let l:tasks = []

    " 1. Taskfile.yml / Taskfile.yaml
    for l:tf in ['Taskfile.yml', 'Taskfile.yaml']
        let l:path = a:root . '/' . l:tf
        if !filereadable(l:path) | continue | endif
        let l:in_tasks = 0
        for l:line in readfile(l:path)
            if l:line =~# '\m^\s*#' || empty(trim(l:line))
                continue
            endif
            if l:line =~# '\m^tasks:\s*$'
                let l:in_tasks = 1
                continue
            endif
            if l:in_tasks
                if l:line =~# '\m^\S'
                    let l:in_tasks = 0
                    continue
                endif
                let l:m = matchlist(l:line, '\m^  \([A-Za-z0-9_.:-]\+\):')
                if !empty(l:m)
                    call add(l:tasks, {
                        \ 'source': 'task',
                        \ 'name': l:m[1],
                        \ 'cmd': 'task ' . shellescape(l:m[1]),
                        \ 'text': '[task] ' . l:m[1],
                        \ })
                endif
            endif
        endfor
        break
    endfor

    " 2. Makefile
    let l:mf = a:root . '/Makefile'
    if filereadable(l:mf)
        let l:seen_make = {}
        for l:line in readfile(l:mf)
            let l:m = matchlist(l:line, '\m^\([A-Za-z0-9_.-]\+\):\%([^=]\|$\)')
            if !empty(l:m) && l:m[1][0] !=# '.' && !has_key(l:seen_make, l:m[1])
                let l:seen_make[l:m[1]] = 1
                call add(l:tasks, {
                    \ 'source': 'make',
                    \ 'name': l:m[1],
                    \ 'cmd': 'make ' . shellescape(l:m[1]),
                    \ 'text': '[make] ' . l:m[1],
                    \ })
            endif
        endfor
    endif

    " 3. package.json scripts
    let l:pkg = a:root . '/package.json'
    if filereadable(l:pkg)
        try
            let l:data = json_decode(join(readfile(l:pkg), "\n"))
            if type(l:data) == v:t_dict && type(get(l:data, 'scripts', v:null)) == v:t_dict
                for l:name in sort(keys(l:data.scripts))
                    let l:cmd_str = string(l:data.scripts[l:name])
                    if type(l:data.scripts[l:name]) == v:t_string
                        let l:cmd_str = l:data.scripts[l:name]
                    endif
                    call add(l:tasks, {
                        \ 'source': 'npm',
                        \ 'name': l:name,
                        \ 'cmd': 'npm run ' . shellescape(l:name),
                        \ 'text': printf('[npm]  %-16s %s', l:name, l:cmd_str),
                        \ })
                endfor
            endif
        catch
            call wplus#log#log('debug', 'run', 'package.json parse failed: ' . v:exception)
        endtry
    endif

    return l:tasks
endfunction

function! s:execute_task(root, task) abort
    if type(a:task) != v:t_dict || empty(get(a:task, 'cmd', ''))
        return
    endif
    call s:save_if_writable()
    let l:full_cmd = 'cd ' . shellescape(a:root) . ' && ' . a:task.cmd
    call wplus#util#info_msg('run', a:task.cmd)
    if g:wplus_run_use_terminal
        call s:run_in_terminal(l:full_cmd)
    else
        call s:run_in_quickfix(l:full_cmd)
    endif
endfunction

function! wplus#run#pick_task() abort
    let l:root = wplus#root#find_root()
    if empty(l:root) | let l:root = getcwd() | endif
    let l:tasks = wplus#run#collect_tasks(l:root)
    if empty(l:tasks)
        call wplus#util#warn_msg('run', 'no tasks found in Taskfile.yml, Makefile, or package.json')
        return
    endif
    if has('popupwin') && get(g:, 'wplus_finder_enabled', 1) && exists('*wplus#finder#open')
        call wplus#finder#open(l:tasks, function('s:execute_task', [l:root]), 'Run Task', {'preview': 0})
    else
        call wplus#util#info_msg('run', 'Tasks: ' . join(map(copy(l:tasks), 'v:val.name'), ', '))
    endif
endfunction

function! wplus#run#setup() abort
    command! Wrun              call wplus#run#run()
    command! Wbuild            call wplus#run#build()
    command! Wtest             call wplus#run#test()
    command! WtestNearest      call wplus#run#nearest#run()
    command! WtestNearestClear call wplus#run#nearest#clear()
    command! WrunTask          call wplus#run#pick_task()

    nnoremap <silent> <leader>rr :Wrun<CR>
    nnoremap <silent> <leader>rb :Wbuild<CR>
    nnoremap <silent> <leader>rt :Wtest<CR>
    nnoremap <silent> <leader>rT :WtestNearest<CR>
endfunction
