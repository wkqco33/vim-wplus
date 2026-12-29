" wplus/lsp/popup.vim — LSP popup lifecycle helpers

if exists('g:autoloaded_wplus_lsp_popup') | finish | endif
let g:autoloaded_wplus_lsp_popup = 1

" Close a popup when it still exists; stale ids are ignored.
function! wplus#lsp#popup#close(winid) abort
    if type(a:winid) != v:t_number || a:winid <= 0 | return | endif
    if popup_getoptions(a:winid) != {}
        call popup_close(a:winid)
    endif
endfunction
