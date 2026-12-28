" Tests for autoload/wplus/gitstatus.vim

function! s:git(dir, args) abort
    let l:cmd = ['git', '-C', a:dir] + a:args
    let l:out = system(join(map(copy(l:cmd), 'shellescape(v:val)'), ' '))
    if v:shell_error != 0
        throw 'git failed: ' . l:out
    endif
    return l:out
endfunction

function! Test_gitstatus_parse_and_stage_toggle() abort
    call wplus#gitstatus#setup()
    call assert_equal(2, exists(':WgitStatus'))

    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    try
        call s:git(l:tmp, ['init', '-q'])
        call s:git(l:tmp, ['config', 'user.email', 'test@example.com'])
        call s:git(l:tmp, ['config', 'user.name', 'Test'])
        call writefile(['v1'], l:tmp . '/tracked.txt')
        call s:git(l:tmp, ['add', 'tracked.txt'])
        call s:git(l:tmp, ['commit', '-q', '-m', 'init'])

        " Modify tracked file and create untracked file
        call writefile(['v2'], l:tmp . '/tracked.txt')
        call writefile(['new'], l:tmp . '/new.txt')

        let l:entries = wplus#gitstatus#collect(l:tmp)
        call assert_equal(2, len(l:entries))

        " Stage tracked.txt via toggle_stage
        let l:tracked = filter(copy(l:entries), 'v:val.path ==# "tracked.txt"')[0]
        call assert_equal(0, l:tracked.staged)
        call wplus#gitstatus#toggle_stage(l:tmp, l:tracked)

        let l:after_stage = filter(wplus#gitstatus#collect(l:tmp), 'v:val.path ==# "tracked.txt"')[0]
        call assert_equal(1, l:after_stage.staged)

        " Unstage tracked.txt via toggle_stage
        call wplus#gitstatus#toggle_stage(l:tmp, l:after_stage)
        let l:after_unstage = filter(wplus#gitstatus#collect(l:tmp), 'v:val.path ==# "tracked.txt"')[0]
        call assert_equal(0, l:after_unstage.staged)
    finally
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_gitstatus_discard_staged_new_file() abort
    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    try
        call s:git(l:tmp, ['init', '-q'])
        call s:git(l:tmp, ['config', 'user.email', 'test@example.com'])
        call s:git(l:tmp, ['config', 'user.name', 'Test'])
        call writefile(['init'], l:tmp . '/base.txt')
        call s:git(l:tmp, ['add', 'base.txt'])
        call s:git(l:tmp, ['commit', '-q', '-m', 'init'])

        call writefile(['new'], l:tmp . '/new.txt')
        call s:git(l:tmp, ['add', 'new.txt'])
        let l:entries = wplus#gitstatus#collect(l:tmp)
        let l:new = filter(copy(l:entries), 'v:val.path ==# "new.txt"')[0]
        call assert_equal('A', l:new.x)

        call assert_equal(1, wplus#gitstatus#discard(l:tmp, l:new))
        call assert_false(filereadable(l:tmp . '/new.txt'), 'Discarded new file must be deleted')
        let l:after = wplus#gitstatus#collect(l:tmp)
        call assert_equal([], l:after, 'Git status must be clean after discarding staged new file')
    finally
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_gitstatus_unavailable_outside_git_repo() abort
    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    let l:saved_cwd = getcwd()
    try
        call wplus#util#clear_git_root_cache()
        execute 'cd ' . fnameescape(l:tmp)
        enew!
        setlocal buftype=nofile bufhidden=wipe noswapfile
        call assert_notequal('', wplus#gitstatus#action_unavailable())
        bwipeout!
    finally
        execute 'cd ' . fnameescape(l:saved_cwd)
        call wplus#util#clear_git_root_cache()
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_gitstatus_korean_paths_and_unborn_head_unstage() abort
    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    try
        call s:git(l:tmp, ['init', '-q'])
        call s:git(l:tmp, ['config', 'user.email', 'test@example.com'])
        call s:git(l:tmp, ['config', 'user.name', 'Test'])

        let l:kr = '한글 파일.txt'
        call writefile(['초기 내용'], l:tmp . '/' . l:kr)

        " Stage on unborn HEAD (before first commit)
        let l:entries = wplus#gitstatus#collect(l:tmp)
        call assert_equal(1, len(l:entries))
        call assert_equal(l:kr, l:entries[0].path, 'Korean path must not be C-quoted by git status')

        call assert_equal(1, wplus#gitstatus#toggle_stage(l:tmp, l:entries[0]))
        let l:staged = wplus#gitstatus#collect(l:tmp)
        call assert_equal(1, l:staged[0].staged, 'Korean file should be staged before initial commit')

        " Unstage on unborn HEAD must succeed via git rm --cached
        call assert_equal(1, wplus#gitstatus#toggle_stage(l:tmp, l:staged[0]))
        let l:unstaged = wplus#gitstatus#collect(l:tmp)
        call assert_equal(0, l:unstaged[0].staged, 'Unstaging on unborn HEAD must succeed via rm --cached')
    finally
        call delete(l:tmp, 'rf')
    endtry
endfunction
