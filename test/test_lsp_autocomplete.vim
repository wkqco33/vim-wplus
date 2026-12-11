" test/test_lsp_autocomplete.vim — Test LSP auto-completion trigger gating

function! Test_lsp_autocomplete_disabled_by_config() abort
    call wplus#lsp#setup()
    let g:wplus_lsp_auto_complete = 0
    call wplus#lsp#_test_set_caps('go', {'completionProvider': {'triggerCharacters': ['.']}})
    call assert_equal(0, wplus#lsp#_test_auto_complete_enabled('go'), 'Auto-complete must be off when g:wplus_lsp_auto_complete is 0')
    unlet! g:wplus_lsp_auto_complete
endfunction

function! Test_lsp_autocomplete_requires_server_support() abort
    call wplus#lsp#setup()
    let g:wplus_lsp_auto_complete = 1
    call wplus#lsp#_test_set_caps('go', {'completionProvider': v:false})
    call assert_equal(0, wplus#lsp#_test_auto_complete_enabled('go'), 'Auto-complete must be off when the server lacks completionProvider')
endfunction

function! Test_lsp_autocomplete_enabled_when_supported() abort
    call wplus#lsp#setup()
    let g:wplus_lsp_auto_complete = 1
    call wplus#lsp#_test_set_caps('go', {'completionProvider': {'triggerCharacters': ['.']}})
    call assert_equal(1, wplus#lsp#_test_auto_complete_enabled('go'), 'Auto-complete should be on when supported and enabled')
endfunction

function! Test_lsp_autocomplete_default_config() abort
    call wplus#lsp#setup()
    call assert_equal(1, g:wplus_lsp_auto_complete, 'Auto-complete should default to on')
    call assert_true(g:wplus_lsp_complete_delay > 0, 'Auto-complete delay should be a positive number')
endfunction

function! Test_lsp_autocomplete_rejects_stale_cursor() abort
    call wplus#lsp#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=go
    call setline(1, 'fmt.')
    call cursor(1, 5)
    let l:req = {'bufnr': bufnr('%'), 'uri': 'file://' . expand('%:p'), 'changedtick': b:changedtick, 'lnum': 1, 'col': 5}
    call cursor(1, 4)
    call assert_false(wplus#lsp#_test_completion_context_valid(l:req), 'Completion response must be discarded after cursor movement')
    bwipeout!
endfunction

function! Test_lsp_autocomplete_rejects_non_insert_mode() abort
    call wplus#lsp#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=go
    call setline(1, 'fmt.')
    call cursor(1, 5)
    let l:req = {'bufnr': bufnr('%'), 'uri': 'file://' . expand('%:p'), 'changedtick': b:changedtick, 'lnum': 1, 'col': 5}
    call assert_false(wplus#lsp#_test_completion_context_valid(l:req), 'Completion response must be discarded outside Insert mode')
    bwipeout!
endfunction

function! Test_lsp_autocomplete_does_not_trigger_on_insert_enter() abort
    call wplus#lsp#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    let b:wplus_lsp_insert_enter_tick = b:changedtick
    call assert_false(wplus#lsp#_test_insert_changed(bufnr('%')), 'Entering Insert mode alone must not trigger completion')
    let b:wplus_lsp_insert_enter_tick = b:changedtick - 1
    call assert_true(wplus#lsp#_test_insert_changed(bufnr('%')), 'Completion should trigger after an actual edit')
    bwipeout!
endfunction

function! Test_lsp_autocomplete_requires_a_completion_prefix() abort
    call wplus#lsp#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, '')
    call cursor(1, 1)
    call assert_false(wplus#lsp#_test_completion_input_available(), 'Empty input must not open the completion popup')
    call setline(1, '    ')
    call cursor(1, 5)
    call assert_false(wplus#lsp#_test_completion_input_available(), 'Whitespace-only input must not open the completion popup')
    call setline(1, 'abs')
    call cursor(1, 4)
    call assert_true(wplus#lsp#_test_completion_input_available(), 'A typed identifier should allow completion')
    call setline(1, 'value.')
    call cursor(1, 7)
    call assert_true(wplus#lsp#_test_completion_input_available(), 'A member trigger should allow completion')
    bwipeout!
endfunction

function! Test_lsp_autocomplete_only_uses_server_trigger_characters() abort
    call wplus#lsp#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call wplus#lsp#_test_set_caps('python', {'completionProvider': {'triggerCharacters': ['.']}})
    call setline(1, 'a')
    call cursor(1, 2)
    call assert_false(wplus#lsp#_test_auto_completion_trigger_available('python'), 'A one-character identifier should not open a completion list')
    call setline(1, 'ab ')
    call cursor(1, 3)
    call assert_true(wplus#lsp#_test_auto_completion_trigger_available('python'), 'A short identifier should open global completion')
    " In the ex test harness the normal-mode cursor sits on the character
    " where Insert mode would place the cursor after the trigger.
    call setline(1, 'value..')
    call cursor(1, 7)
    call assert_true(wplus#lsp#_test_auto_completion_trigger_available('python'), 'A server trigger character should open member completion')
    bwipeout!
endfunction

function! Test_lsp_completion_prefers_text_edit_and_utf16_position() abort
    call wplus#lsp#setup()
    let l:item = {'label': 'printf', 'insertText': 'wrong', 'textEdit': {'range': {'start': {'line': 0, 'character': 2}, 'end': {'line': 0, 'character': 3}}, 'newText': 'printf(${1})'}, 'insertTextFormat': 2}
    call assert_equal('printf(${1})', wplus#lsp#_test_completion_item_text(l:item), 'LSP textEdit.newText should be used over insertText')
    call assert_equal(7, wplus#lsp#_test_lsp_character_to_col('ab😀', 3), 'UTF-16 positions should map to Vim columns')
endfunction

function! Test_lsp_completion_enforces_noselect_and_restores_completeopt() abort
    call wplus#lsp#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    setlocal completeopt=menu,preview

    call wplus#lsp#_test_prepare_completeopt()
    call assert_match('noinsert', &l:completeopt, 'completeopt must contain noinsert during completion')
    call assert_match('noselect', &l:completeopt, 'completeopt must contain noselect during completion')
    call assert_match('menuone', &l:completeopt, 'completeopt must contain menuone during completion')

    call wplus#lsp#_test_restore_completeopt()
    call assert_equal('menu,preview', &l:completeopt, 'completeopt must be restored to original value after completion')
    bwipeout!
endfunction

function! Test_lsp_completion_sorts_and_deduplicates() abort
    call wplus#lsp#setup()
    let l:items = [
        \ {'label': 'beta', 'sortText': '20', 'insertText': 'beta'},
        \ {'label': 'alpha', 'sortText': '10', 'insertText': 'alpha'},
        \ {'label': 'alpha', 'sortText': '10', 'insertText': 'alpha'},
        \ ]
    let l:matches = wplus#lsp#_test_format_completion_matches(l:items)
    call assert_equal(2, len(l:matches), 'Duplicate completion items must be removed')
    call assert_equal('alpha', l:matches[0].word, 'Items must be sorted by sortText')
    call assert_equal('beta', l:matches[1].word, 'Items must be sorted by sortText')
endfunction

function! Test_lsp_autocomplete_multibyte_char_count_not_bytes() abort
    call wplus#lsp#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call wplus#lsp#_test_set_caps('python', {'completionProvider': {'triggerCharacters': ['.']}})
    let g:wplus_lsp_complete_min_chars = 2

    " '가 ' -> 1 Korean character (3 bytes) before cursor at end of token
    call setline(1, '가 ')
    call cursor(1, 4)
    call assert_false(wplus#lsp#_test_auto_completion_trigger_available('python'),
        \ 'Single Korean character (3 UTF-8 bytes) must not satisfy min_chars=2')

    bwipeout!
    let g:wplus_lsp_complete_min_chars = 2
endfunction

