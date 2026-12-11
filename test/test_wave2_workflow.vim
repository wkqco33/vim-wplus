" test/test_wave2_workflow.vim — Tests for Feature Wave 2 enhancements

function! s:git(dir, args) abort
    let l:cmd = ['git', '-C', a:dir] + a:args
    let l:out = system(join(map(copy(l:cmd), 'shellescape(v:val)'), ' '))
    if v:shell_error != 0
        throw 'git failed: ' . l:out
    endif
    return l:out
endfunction

function! Test_gitstatus_branches_log_discard_and_preview() abort
    call wplus#gitstatus#setup()
    call wplus#diffview#setup()
    call assert_equal(2, exists(':WgitBranch'))
    call assert_equal(2, exists(':WgitLog'))

    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    let l:saved_cwd = getcwd()
    try
        call s:git(l:tmp, ['init', '-q'])
        call s:git(l:tmp, ['config', 'user.email', 'test@example.com'])
        call s:git(l:tmp, ['config', 'user.name', 'Test'])
        call writefile(['v1'], l:tmp . '/app.txt')
        call s:git(l:tmp, ['add', 'app.txt'])
        call s:git(l:tmp, ['commit', '-q', '-m', 'initial commit'])
        call writefile(['v2'], l:tmp . '/app.txt')
        call s:git(l:tmp, ['add', 'app.txt'])
        call s:git(l:tmp, ['commit', '-q', '-m', 'second commit'])

        " Branches list & create/switch
        let l:res = wplus#gitstatus#checkout(l:tmp, 'feature/wave2', 1)
        call assert_equal(1, l:res.ok, 'Creating branch should succeed')
        let l:branches = wplus#gitstatus#list_branches(l:tmp)
        let l:cur = filter(copy(l:branches), 'v:val.current == 1')
        call assert_equal(1, len(l:cur))
        call assert_equal('feature/wave2', l:cur[0].name)

        " Commit log collection
        let l:logs = wplus#gitstatus#collect_log(l:tmp, 10)
        call assert_equal(2, len(l:logs))
        call assert_match('second commit', l:logs[0].subject)
        call assert_match('initial commit', l:logs[1].subject)

        " Discard tracked modification + untracked file
        call writefile(['dirty'], l:tmp . '/app.txt')
        call writefile(['temp'], l:tmp . '/untracked.txt')
        let l:entries = wplus#gitstatus#collect(l:tmp)
        call assert_equal(2, len(l:entries))
        for l:e in l:entries
            call assert_equal(1, wplus#gitstatus#discard(l:tmp, l:e))
        endfor
        call assert_equal(['v2'], readfile(l:tmp . '/app.txt'))
        call assert_false(filereadable(l:tmp . '/untracked.txt'))

        " Inline diff preview toggle inside :WgitStatus
        if has('popupwin')
            call writefile(['modified for preview'], l:tmp . '/app.txt')
            execute 'edit' fnameescape(l:tmp . '/app.txt')
            let l:winid = wplus#gitstatus#open()
            call assert_true(l:winid > 0)
            call wplus#gitstatus#_filter(l:winid, 'p')
            call assert_equal(2, len(popup_list()), 'p key should open inline diff preview popup')
            call wplus#gitstatus#_filter(l:winid, 'p')
            call assert_equal(1, len(popup_list()), 'Second p key should close preview popup')
            call wplus#gitstatus#_filter(l:winid, 'q')
            call assert_equal([], popup_list())
            bwipeout!
        endif
    finally
        silent! call popup_clear()
        execute 'cd ' . fnameescape(l:saved_cwd)
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_ai_edit_range_and_single_line_accept() abort
    call wplus#ai#setup()
    call assert_equal(2, exists(':WaiEdit'))
    call assert_equal(2, exists(':WaiAcceptLine'))

    let s:captured_prompt = ''
    let s:captured_cb = v:null
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python virtualedit=onemore
    call setline(1, ['def old_fn(x):', '    return x'])
    let l:buf = bufnr('%')

    try
        call wplus#ai#_test_set_send_interceptor({prompt, cb, ... -> [
            \ execute('let s:captured_prompt = prompt'),
            \ execute('let s:captured_cb = cb'),
            \ ]})
        1,2WaiEdit add docstring
        call assert_match('add docstring', s:captured_prompt)
        call assert_match('def old_fn', s:captured_prompt)

        " Preview + accept
        let l:tick = getbufvar(l:buf, 'changedtick', 0)
        if has('popupwin')
            call wplus#ai#ui#preview_edit_range(l:buf, 1, 2, l:tick,
                \ "```python\ndef new_fn(x):\n    \"\"\"Doc.\"\"\"\n    return x\n```")
            let l:popups = popup_list()
            call assert_equal(1, len(l:popups))
            call wplus#ai#ui#preview_filter(l:popups[0], "\<CR>")
            call assert_equal(['def new_fn(x):', '    """Doc."""', '    return x'], getline(1, '$'))

            " Changedtick mismatch must abort instead of clobbering newer edits
            call wplus#ai#ui#preview_edit_range(l:buf, 1, 2, l:tick, 'stale_overwrite()')
            let l:popups2 = popup_list()
            call wplus#ai#ui#preview_filter(l:popups2[0], "\<CR>")
            call assert_notequal('stale_overwrite()', getline(1))
        endif

        " Multi-line ghost text single-line accept
        call setline(1, [''])
        call cursor(1, 1)
        call wplus#ai#suggest#set_test_content("first_line()\n    second_line()\n    third_line()")
        call wplus#ai#suggest#apply_pending('line')
        call assert_equal('first_line()', getline(1))
        call assert_match('second_line', wplus#ai#suggest#_test_content())

        call wplus#ai#suggest#apply_pending('line')
        call assert_equal('    second_line()', getline(2))
        call assert_match('third_line', wplus#ai#suggest#_test_content())

        call wplus#ai#suggest#apply_pending('line')
        call assert_equal('    third_line()', getline(3))
        call assert_false(wplus#ai#suggest#has_suggestion())
    finally
        silent! call popup_clear()
        call wplus#ai#_test_clear_send_interceptor()
        unlet! s:captured_prompt s:captured_cb
        bwipeout!
    endtry
endfunction

function! Test_editorconfig_hierarchy_glob_and_apply() abort
    call wplus#editorconfig#setup()
    call assert_equal(2, exists(':WeditorconfigReload'))

    let l:tmp = tempname()
    let l:sub = l:tmp . '/sub/deep'
    call mkdir(l:sub, 'p')
    call writefile([
        \ '# outer ignored above root=true',
        \ '[*]',
        \ 'indent_size = 8',
        \ ], l:tmp . '/.editorconfig')
    call writefile([
        \ 'root = true',
        \ '',
        \ '[*]',
        \ 'indent_style = space',
        \ 'indent_size = 4',
        \ 'end_of_line = lf',
        \ 'trim_trailing_whitespace = true',
        \ 'insert_final_newline = false',
        \ '',
        \ '[*.{js,ts}]',
        \ 'indent_size = 2',
        \ 'max_line_length = 100',
        \ ], l:tmp . '/sub/.editorconfig')

    let l:ts_file = l:sub . '/index.ts'
    let l:py_file = l:sub . '/main.py'
    call writefile(['const x = 1;   '], l:ts_file)
    call writefile(['def f():'], l:py_file)

    try
        call assert_true(wplus#editorconfig#match('*.{js,ts}', 'sub/index.ts'))
        call assert_false(wplus#editorconfig#match('*.{js,ts}', 'sub/main.py'))
        call assert_true(wplus#editorconfig#match('sub/**/*.ts', 'sub/deep/index.ts'))

        execute 'edit' fnameescape(l:ts_file)
        call assert_equal(1, &l:expandtab)
        call assert_equal(2, &l:shiftwidth)
        call assert_equal(2, &l:softtabstop)
        call assert_equal('unix', &l:fileformat)
        call assert_equal(100, &l:textwidth)
        call assert_equal(0, &l:fixendofline)
        " Writing must trim trailing whitespace per trim_trailing_whitespace = true
        silent write
        call assert_equal(['const x = 1;'], readfile(l:ts_file))
        bwipeout!

        execute 'edit' fnameescape(l:py_file)
        call assert_equal(4, &l:shiftwidth)
        bwipeout!
    finally
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_run_collect_tasks_from_taskfile_makefile_package_json() abort
    call wplus#run#setup()
    call assert_equal(2, exists(':WrunTask'))

    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    try
        call writefile([
            \ 'version: "3"',
            \ 'tasks:',
            \ '  build:',
            \ '    cmds:',
            \ '      - go build ./...',
            \ '  lint:',
            \ '    cmds:',
            \ '      - golangci-lint run',
            \ ], l:tmp . '/Taskfile.yml')
        call writefile([
            \ '.PHONY: all test',
            \ 'all:',
            \ "\techo all",
            \ 'test:',
            \ "\techo test",
            \ ], l:tmp . '/Makefile')
        call writefile([
            \ '{"name": "demo", "scripts": {"dev": "vite", "check": "vitest"}}',
            \ ], l:tmp . '/package.json')

        let l:tasks = wplus#run#collect_tasks(l:tmp)
        let l:texts = map(copy(l:tasks), 'v:val.text')
        call assert_true(index(l:texts, '[task] build') >= 0)
        call assert_true(index(l:texts, '[task] lint') >= 0)
        call assert_true(index(l:texts, '[make] all') >= 0)
        call assert_true(index(l:texts, '[make] test') >= 0)
        call assert_false(index(l:texts, '[make] .PHONY') >= 0, 'Dot-prefixed special targets must be skipped')
        call assert_true(!empty(filter(copy(l:tasks), 'v:val.source ==# "npm" && v:val.name ==# "dev"')))
    finally
        call delete(l:tmp, 'rf')
    endtry
endfunction
