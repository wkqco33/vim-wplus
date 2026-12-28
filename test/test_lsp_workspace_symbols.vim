" test/test_lsp_workspace_symbols.vim — Test workspace/symbol result handling

function! Test_lsp_workspace_symbols_empty() abort
    call wplus#lsp#setup()
    call assert_equal([], wplus#lsp#_test_workspace_symbols_to_qf([]), 'Empty result should produce an empty quickfix list')
endfunction

function! Test_lsp_workspace_symbols_single() abort
    call wplus#lsp#setup()
    let l:result = [{
        \ 'name': 'MyFunc',
        \ 'kind': 12,
        \ 'location': {
        \   'uri': 'file:///tmp/a.go',
        \   'range': {'start': {'line': 3, 'character': 0}, 'end': {'line': 3, 'character': 10}},
        \ },
        \ }]
    let l:qf = wplus#lsp#_test_workspace_symbols_to_qf(l:result)
    call assert_equal(1, len(l:qf), 'One symbol should yield one quickfix entry')
    call assert_equal('/tmp/a.go', l:qf[0].filename, 'filename should be decoded from the URI')
    call assert_equal(4, l:qf[0].lnum, 'lnum should be 1-based')
    call assert_equal(1, l:qf[0].col, 'col should be 1-based')
    call assert_equal('MyFunc', l:qf[0].text, 'text should be the symbol name')
endfunction

let s:finder_call = {}

" Pre-empt the autoload function so the finder branch is testable without a popup.
function! wplus#finder#open(items, action, title, ...) abort
    let s:finder_call = {'items': a:items, 'action': a:action, 'title': a:title}
endfunction

function! Test_lsp_workspace_symbols_finder_callback_resolves() abort
    if !has('popupwin')
        return
    endif
    call wplus#lsp#setup()
    let g:wplus_finder_enabled = 1
    let s:finder_call = {}
    let l:result = [
        \ {'name': 'A', 'kind': 6, 'location': {'uri': 'file:///tmp/a.go', 'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}}},
        \ ]
    try
        call wplus#lsp#navigation#show_workspace_symbols(l:result)
    catch
        call assert_report('show_workspace_symbols raised: ' . v:exception)
        return
    endtry
    call assert_equal('Workspace Symbols', get(s:finder_call, 'title', ''),
        \ 'Workspace symbols should use the finder when popupwin is available')
    let l:Action = get(s:finder_call, 'action', v:null)
    call assert_true(type(l:Action) == v:t_func, 'Finder action must be a funcref')
    if type(l:Action) == v:t_func
        try
            call call(l:Action, [{'lnum': 1, 'col': 1}])
        catch
            call assert_report('Workspace symbol action raised: ' . v:exception)
        endtry
    endif
endfunction

function! Test_lsp_workspace_symbols_multiple() abort
    call wplus#lsp#setup()
    let l:result = [
        \ {'name': 'A', 'kind': 6, 'location': {'uri': 'file:///tmp/a.go', 'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}}},
        \ {'name': 'B', 'kind': 6, 'location': {'uri': 'file:///tmp/b.go', 'range': {'start': {'line': 5, 'character': 0}, 'end': {'line': 5, 'character': 1}}}},
        \ ]
    let l:qf = wplus#lsp#_test_workspace_symbols_to_qf(l:result)
    call assert_equal(2, len(l:qf), 'Two symbols should yield two quickfix entries')
    call assert_equal('A', l:qf[0].text, 'First entry should be A')
    call assert_equal('B', l:qf[1].text, 'Second entry should be B')
endfunction
