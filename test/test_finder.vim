" test/test_finder.vim — Unit tests for wplus fuzzy finder

let s:repo = fnamemodify(resolve(expand('<sfile>:p')), ':h:h')

function! Test_finder_file_job_opens_with_collected_output() abort
    if !has('popupwin') || !has('job') | return | endif
    let l:cwd = getcwd()
    try
        execute 'lcd' fnameescape(s:repo)
        WfindFiles
        let l:start = reltime()
        while empty(popup_list()) && reltimefloat(reltime(l:start)) < 2.0
            sleep 10m
        endwhile
        let l:popups = popup_list()
        call assert_equal(1, len(l:popups), 'WfindFiles should open the file list')
        if empty(l:popups) | return | endif
        let l:popup = l:popups[0]
        for l:key in split('README.md', '\zs')
            call wplus#finder#filter(l:popup, l:key)
        endfor
        call assert_true(index(getbufline(winbufnr(l:popup), 3, '$'), 'README.md') >= 0)
    finally
        for l:popup in popup_list()
            call wplus#finder#filter(l:popup, "\<Esc>")
        endfor
        execute 'lcd' fnameescape(l:cwd)
    endtry
endfunction

function! Test_finder_fuzzy_filtering() abort
    call wplus#finder#open(['apple', 'banana', 'apricot', 'cherry'], 'edit', 'TestFinder')
    
    let l:winid = popup_list()[0]
    
    " Test filter handling C-j and C-k
    call wplus#finder#filter(0, 'a')
    call wplus#finder#filter(0, 'p')
    " Now query is 'ap', matches should be 'apple' and 'apricot'
    
    " Navigate down with C-j
    call wplus#finder#filter(0, "\<C-j>")
    
    " Close popup with Esc
    call wplus#finder#filter(l:winid, "\<Esc>")
endfunction

function! Test_finder_cleans_up_before_callback_and_closes_previous_popup() abort
    call wplus#finder#open(['first'], {item -> wplus#finder#open(['nested'], 'edit', 'Nested')}, 'Outer')
    let l:outer = popup_list()[0]
    call wplus#finder#filter(l:outer, "\<CR>")

    let l:popups = popup_list()
    call assert_equal(1, len(l:popups), 'Nested finder opened by callback must remain open after outer closes')
    call wplus#finder#filter(l:popups[0], "\<Esc>")
    call assert_equal([], popup_list(), 'All finder popups should close cleanly')

    " Opening a second finder while one is open must close the first instead of leaking
    call wplus#finder#open(['a'], 'edit', 'One')
    call wplus#finder#open(['b'], 'edit', 'Two')
    call assert_equal(1, len(popup_list()), 'Second finder#open must close previous popup')
    call wplus#finder#filter(popup_list()[0], "\<Esc>")
endfunction
