" Tests for autoload/wplus/largefile.vim

function! Test_largefile_activates_over_threshold() abort
    let l:saved_size = get(g:, 'wplus_largefile_size', 1048576)
    let l:tmp = tempname() . '.log'
    try
        let g:wplus_largefile_size = 512
        call wplus#largefile#setup()
        call writefile(repeat(['0123456789abcdef0123456789abcdef'], 30), l:tmp)

        execute 'edit ' . fnameescape(l:tmp)
        call assert_equal(1, get(b:, 'wplus_largefile', 0))
        call assert_equal('manual', &l:foldmethod)
        call assert_equal(0, &l:foldenable)
        call assert_equal(0, &l:swapfile)
        call assert_equal(0, &l:undofile)
        bwipeout!
    finally
        let g:wplus_largefile_size = l:saved_size
        call delete(l:tmp)
    endtry
endfunction

function! Test_largefile_ignores_small_files() abort
    let l:saved_size = get(g:, 'wplus_largefile_size', 1048576)
    let l:tmp = tempname() . '.txt'
    try
        let g:wplus_largefile_size = 4096
        call wplus#largefile#setup()
        call writefile(['small file'], l:tmp)

        execute 'edit ' . fnameescape(l:tmp)
        call assert_equal(0, get(b:, 'wplus_largefile', 0))
        bwipeout!
    finally
        let g:wplus_largefile_size = l:saved_size
        call delete(l:tmp)
    endtry
endfunction
