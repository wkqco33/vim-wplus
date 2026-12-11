" test/test_lsp_auto_hover.vim — Test automatic LSP hover scheduling

function! Test_lsp_auto_hover_defaults_enabled_with_longer_delay() abort
    call wplus#lsp#setup()

    call assert_equal(1, g:wplus_lsp_auto_hover,
        \ 'automatic hover should be enabled by default')
    call assert_equal(1000, g:wplus_lsp_hover_delay,
        \ 'automatic hover should wait one second by default')
endfunction

function! Test_lsp_auto_hover_timer_can_be_scheduled_and_cancelled() abort
    call wplus#lsp#setup()

    call wplus#lsp#_test_schedule_auto_hover()
    let l:timer = wplus#lsp#_test_auto_hover_timer()
    call assert_true(l:timer > 0, 'scheduling should create a timer')
    call assert_false(empty(timer_info(l:timer)), 'scheduled timer should be active')

    call wplus#lsp#_test_cancel_auto_hover()
    call assert_true(empty(timer_info(l:timer)), 'cancelled timer should no longer be active')
endfunction
