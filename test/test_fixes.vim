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

function! Test_bufdelete_across_tabs_and_quickfix_guard() abort
    call wplus#bufdelete#setup()
    let l:dir = tempname()
    call mkdir(l:dir, 'p')
    let l:f1 = l:dir . '/alpha.txt'
    let l:f2 = l:dir . '/beta.txt'
    call writefile(['a'], l:f1)
    call writefile(['b'], l:f2)

    try
        execute 'edit' fnameescape(l:f1)
        let l:b1 = bufnr('%')
        execute 'tabedit' fnameescape(l:f1)
        execute 'rightbelow vsplit' fnameescape(l:f2)
        wincmd h
        call assert_equal(l:b1, bufnr('%'))
        Bdelete
        call assert_false(buflisted(l:b1), 'Bdelete must unlist target buffer across all tabs')
        call assert_equal(2, tabpagenr('$'), 'Bdelete must preserve tab/window layout')

        " Quickfix window must refuse :Bdelete
        copen
        call assert_equal('quickfix', &buftype)
        Bdelete
        call assert_equal('quickfix', &buftype, 'Bdelete must refuse to run inside quickfix')
        cclose
    finally
        tabonly!
        only!
        enew!
        silent! execute 'bwipeout!' fnameescape(l:f1)
        silent! execute 'bwipeout!' fnameescape(l:f2)
        call delete(l:dir, 'rf')
    endtry
endfunction

function! Test_statusline_caches_git_branch() abort
    let l:dir = tempname()
    let l:gitdir = l:dir . '/.git'
    call mkdir(l:gitdir, 'p')
    call writefile(['ref: refs/heads/cached-branch'], l:gitdir . '/HEAD')
    call writefile(['x'], l:dir . '/a.txt')

    try
        call wplus#util#clear_git_root_cache()
        execute 'edit' fnameescape(l:dir . '/a.txt')
        unlet! b:wplus_git_branch b:wplus_git_root b:wplus_sl_branch
        call assert_match('cached-branch', wplus#statusline#_test_git_branch())
        call writefile(['ref: refs/heads/mutated-on-disk'], l:gitdir . '/HEAD')
        call assert_match('cached-branch', wplus#statusline#_test_git_branch(),
            \ 'statusline git_branch must use cached b:wplus_sl_branch between refreshes')
        bwipeout!
    finally
        call wplus#util#clear_git_root_cache()
        call delete(l:dir, 'rf')
    endtry
endfunction

function! Test_project_trust_store_atomic_no_tmp_leftover() abort
    let l:tmpdir = tempname()
    call mkdir(l:tmpdir, 'p')
    let l:cfg = l:tmpdir . '/.wplus.vim'
    let l:dummy_file = l:tmpdir . '/test.txt'
    let l:trust = l:tmpdir . '/trust.json'
    call writefile(['let g:wplus_test_atomic_trust = 1'], l:cfg)
    call writefile(['hello'], l:dummy_file)

    let g:wplus_project_trust_file = l:trust
    let g:wplus_test_trust_choice = 'T'
    try
        call wplus#project#setup()
        execute 'edit' fnameescape(l:dummy_file)
        silent doautocmd VimEnter
        call assert_true(filereadable(l:trust))
        call assert_equal([], glob(l:trust . '.tmp.*', 0, 1),
            \ 'Atomic write must not leave temp files in trust store directory')
    finally
        unlet! g:wplus_test_atomic_trust
        bwipeout!
        call delete(l:tmpdir, 'rf')
    endtry
endfunction

function! Test_undotree_skips_nomodifiable_without_error() abort
    call wplus#undotree#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile undolevels=100
    call setline(1, 'one')
    let &undolevels = &undolevels
    call setline(1, 'two')

    if exists('*popup_create')
        let l:winid = wplus#undotree#open()
        call assert_true(l:winid > 0)
        setlocal nomodifiable
        call wplus#undotree#_filter(l:winid, 'j')
        call wplus#undotree#_filter(l:winid, "\<CR>")
        call assert_equal('two', getline(1),
            \ 'Undotree must not modify a nomodifiable buffer')
    endif
    bwipeout!
endfunction

function! Test_keys_truncates_multibyte_within_display_width() abort
    nnoremap <silent> <F15> :echo 'wplus#keys# 한글가나다라마바사아자차카타파하길이테스트'<CR>
    try
        let l:hits = filter(wplus#keys#entries('keys'), 'v:val.lhs ==# "<F15>"')
        call assert_equal(1, len(l:hits))
        let l:rhs_col = matchstr(l:hits[0].text, 'wplus#keys#.*…')
        call assert_true(!empty(l:rhs_col), 'Long Korean rhs should be truncated with ellipsis')
        call assert_true(strdisplaywidth(l:hits[0].text) <= 72,
            \ 'Truncated key row must fit display width budget: ' . strdisplaywidth(l:hits[0].text))
    finally
        silent! nunmap <F15>
    endtry
endfunction
