" Regression tests for audit fixes (worktree statusline, vimrc mapping hygiene)

let s:repo_root = fnamemodify(resolve(expand('<sfile>:p')), ':h:h')

function! Test_vimrc_example_has_no_inline_map_comments() abort
    let l:lines = readfile(s:repo_root . '/.vimrc.example')
    let l:bad = []
    let l:lnum = 0
    for l:line in l:lines
        let l:lnum += 1
        if l:line =~# '\m^\s*[nvxio]\?noremap\s\+.*"'
            call add(l:bad, l:lnum . ': ' . l:line)
        endif
    endfor
    call assert_equal([], l:bad, 'Map lines must not have trailing comments (included in rhs)')
endfunction

function! Test_statusline_reads_branch_in_git_worktree() abort
    let l:tmp = tempname()
    let l:gitdir = l:tmp . '/main/.git/worktrees/wt1'
    let l:wt = l:tmp . '/wt1'
    call mkdir(l:gitdir, 'p')
    call mkdir(l:wt, 'p')
    call writefile(['ref: refs/heads/feat/worktree-test'], l:gitdir . '/HEAD')
    call writefile(['gitdir: ' . l:gitdir], l:wt . '/.git')
    call writefile(['hello'], l:wt . '/sample.txt')

    try
        call wplus#util#clear_git_root_cache()
        execute 'edit ' . fnameescape(l:wt . '/sample.txt')
        unlet! b:wplus_git_branch
        unlet! b:wplus_git_root
        let l:branch = wplus#statusline#_test_git_branch()
        call assert_match('feat/worktree-test', l:branch)
        bwipeout!
    finally
        call wplus#util#clear_git_root_cache()
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_quickfix_project_replace_works_with_nohidden_and_regex() abort
    let l:dir = tempname()
    call mkdir(l:dir, 'p')
    let l:f1 = l:dir . '/one.txt'
    let l:f2 = l:dir . '/two.txt'
    call writefile(['item_123'], l:f1)
    call writefile(['item_456'], l:f2)
    let l:saved_hidden = &hidden
    try
        set nohidden
        call setqflist([
            \ {'filename': l:f1, 'lnum': 1, 'text': 'item_123'},
            \ {'filename': l:f2, 'lnum': 1, 'text': 'item_456'},
            \ ], 'r')
        call wplus#quickfix#run_replace('apply', 'item_\d\+', 'entry')
        call assert_equal(['entry'], readfile(l:f1), 'First file must be replaced and saved with regex')
        call assert_equal(['entry'], readfile(l:f2), 'Second file must not abort with E37 under nohidden')
    finally
        let &hidden = l:saved_hidden
        call setqflist([], 'r')
        silent! execute 'bwipeout!' fnameescape(l:f1)
        silent! execute 'bwipeout!' fnameescape(l:f2)
        call delete(l:dir, 'rf')
    endtry
endfunction
