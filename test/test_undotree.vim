" Tests for autoload/wplus/undotree.vim

function! Test_undotree_flatten_and_jump_to_state() abort
    call wplus#undotree#setup()
    call assert_equal(2, exists(':WundoTree'))

    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile undolevels=100
    call setline(1, 'first')
    let &undolevels = &undolevels
    call setline(1, 'second')
    let &undolevels = &undolevels
    call setline(1, 'third')

    let l:items = wplus#undotree#collect()
    call assert_true(len(l:items) >= 2, 'Expected at least 2 undo states')
    call assert_equal(1, l:items[0].current, 'Newest entry should be current')

    " Jump to an older undo state via popup filter
    if exists('*popup_create')
        let l:winid = wplus#undotree#open()
        call assert_true(l:winid > 0)
        call wplus#undotree#_filter(l:winid, 'j')
        call wplus#undotree#_filter(l:winid, "\<CR>")
        call assert_notequal('third', getline(1))
    endif

    bwipeout!
endfunction

function! Test_undotree_handles_empty_history() abort
    call wplus#undotree#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile
    let l:items = wplus#undotree#collect()
    call assert_equal(0, len(l:items))
    bwipeout!
endfunction
