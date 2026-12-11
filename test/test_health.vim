" test/test_health.vim — Test :WplusHealth and health module

function! Test_health_command_and_output() abort
    call wplus#health#setup()
    
    " Execute health check command
    WplusHealth
    
    let l:buf = bufnr('__WplusHealth__')
    call assert_true(l:buf != -1, '__WplusHealth__ buffer should be created')

    let l:lines = getbufline(l:buf, 1, '$')
    call assert_true(len(l:lines) > 20, 'Health check output should contain full report')
    
    " Assert presence of all 7 sections
    let l:text = join(l:lines, "\n")
    call assert_true(l:text =~# '1\. Vim Environment', 'Section 1 missing')
    call assert_true(l:text =~# '2\. Modules & Startup Hygiene', 'Section 2 missing')
    call assert_true(l:text =~# '3\. External Tools', 'Section 3 missing')
    call assert_true(l:text =~# '4\. LSP Server Status', 'Section 4 missing')
    call assert_true(l:text =~# '5\. AI Provider Configuration', 'Section 5 missing')
    call assert_true(l:text =~# '6\. Keymap Conflicts', 'Section 6 missing')
    call assert_true(l:text =~# '7\. Unrecognized Global Options', 'Section 7 missing')

    " Assert API key is never printed
    let l:fake_key = repeat('k', 32)
    let g:wplus_ai_api_key = l:fake_key
    WplusHealth
    let l:lines2 = getbufline(l:buf, 1, '$')
    let l:text2 = join(l:lines2, "\n")
    call assert_false(l:text2 =~# l:fake_key, 'API key must never be printed in health report')

    " Assert zero unrecognized options by default after all modules load
    call assert_equal([], wplus#health#unknown_options(), 'No default wplus_* option should be unrecognized')

    let g:wplus_unknown_test_option = 1
    let l:unknown = wplus#health#unknown_options()
    call assert_equal(['wplus_unknown_test_option'], l:unknown, 'Unknown option should be detected')
    unlet g:wplus_unknown_test_option

    " Health output must include non-Normal global mapping modes.
    inoremap <F13> x
    inoremap <F13><F14> y
    WplusHealth
    let l:lines3 = getbufline(l:buf, 1, '$')
    call assert_match('\[i\] <F13> shadows <F13><F14>', join(l:lines3, "\n"),
        \ 'Health report must include Insert-mode prefix conflicts')
    iunmap <F13><F14>
    iunmap <F13>

    " Leave the test runner with a valid window; :close cannot close the last
    " window in Vim's ex mode.
    enew
endfunction

function! Test_health_composite_modes_and_optin_keys() abort
    call wplus#health#setup()

    " Composite mode mapping (' ') must be flagged in both n and x modes
    noremap <F13> x
    noremap <F13><F14> y
    try
        let l:n_shadows = filter(wplus#health#shadowed_maps('n'), 'v:val.short ==# "<F13>"')
        let l:x_shadows = filter(wplus#health#shadowed_maps('x'), 'v:val.short ==# "<F13>"')
        call assert_true(!empty(l:n_shadows), 'Composite mode mapping must be detected in Normal mode')
        call assert_true(!empty(l:x_shadows), 'Composite mode mapping must be detected in Visual mode')
    finally
        silent! unmap <F13><F14>
        silent! unmap <F13>
    endtry

    " Opt-in VS Code <C-p> should be allowed ONLY when g:wplus_vscode_keymaps == 1
    let l:saved_vscode = get(g:, 'wplus_vscode_keymaps', 0)
    try
        let g:wplus_vscode_keymaps = 1
        nnoremap <silent> <C-p> :WfindFiles<CR>
        call assert_equal(-1, index(wplus#health#hijacked_native_keys(), 'n:<C-p>'),
            \ 'Explicitly opted-in <C-p> for WfindFiles must not fail health check')

        let g:wplus_vscode_keymaps = 0
        call assert_true(index(wplus#health#hijacked_native_keys(), 'n:<C-p>') >= 0,
            \ '<C-p> must still be flagged when wplus_vscode_keymaps is disabled')
    finally
        silent! nunmap <C-p>
        let g:wplus_vscode_keymaps = l:saved_vscode
    endtry
endfunction

function! Test_health_modified_buffer_and_no_duplicate_options() abort
    call wplus#health#setup()
    enew!
    setlocal buftype= bufhidden=wipe noswapfile
    call setline(1, ['unsaved change'])
    let l:orig_buf = bufnr('%')

    WplusHealth
    let l:hbuf = bufnr('__WplusHealth__')
    call assert_true(l:hbuf != -1 && l:hbuf != l:orig_buf,
        \ ':WplusHealth must open in a new window when current buffer is modified')
    call assert_match('0\.?.*All contested\|All contested key owners verified\|FAIL.*misowned',
        \ join(getbufline(l:hbuf, 1, '$'), "\n"))
    call assert_match('4\. LSP Server Status', join(getbufline(l:hbuf, 1, '$'), "\n"))

    let l:opts = wplus#health#known_options()
    call assert_equal(len(l:opts), len(uniq(sort(copy(l:opts)))),
        \ 's:known_options must not contain duplicates')

    silent! execute 'bwipeout!' l:hbuf
    silent! execute 'bwipeout!' l:orig_buf
endfunction
