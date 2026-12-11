" test/test_multicursor.vim — Unit tests for multicursor module

function! Test_multicursor_add_next_and_clear() abort
    call wplus#multicursor#setup()
    enew!
    setlocal buftype=nofile noswapfile
    call setline(1, ['foo bar foo', 'foo baz foo'])
    call cursor(1, 1)

    " First add_next selects current word 'foo'
    call wplus#multicursor#add_next()
    
    " Second add_next selects next 'foo'
    call wplus#multicursor#add_next()

    " Clear all cursors
    call wplus#multicursor#clear()

    bwipeout!
endfunction

function! Test_multicursor_select_all_and_delete() abort
    call wplus#multicursor#setup()
    enew!
    setlocal buftype=nofile noswapfile
    call setline(1, ['item A item', 'item B item'])
    call cursor(1, 1)

    " Select all occurrences of 'item'
    call wplus#multicursor#select_all()

    " Perform delete
    call wplus#multicursor#delete()

    let l:lines = getline(1, '$')
    call assert_equal([' A ', ' B '], l:lines, 'All occurrences of "item" should be deleted')

    bwipeout!
endfunction

function! Test_multicursor_handles_korean_words_and_nomodifiable() abort
    call wplus#multicursor#setup()
    enew!
    setlocal buftype=nofile noswapfile
    call setline(1, ['가나다 abc 가나다'])
    " Cursor in middle of Korean word '가나다' (byte col 4 = '나')
    call cursor(1, 4)
    call wplus#multicursor#add_next()
    call wplus#multicursor#add_next()
    call wplus#multicursor#delete()
    call assert_equal(' abc ', getline(1), 'Korean multibyte words must be selected and deleted cleanly')

    " nomodifiable buffer must not leave stuck mappings or crash with E21
    call setline(1, ['foo bar foo'])
    setlocal nomodifiable
    call cursor(1, 1)
    call wplus#multicursor#add_next()
    call assert_equal('', maparg('c', 'n', 0, 0), 'nomodifiable buffer must not activate multicursor edit maps')

    bwipeout!
endfunction
