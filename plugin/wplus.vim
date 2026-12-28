" vim-wplus: All-in-one vim plugin (dependency-free replacement)
" Requires: Vim 9.1+ with +job +channel +popupwin +signs

if exists('g:loaded_wplus') | finish | endif
let g:loaded_wplus = 1

" Register text property types
if !hlexists('WplusAISuggest')
    if hlexists('Comment')
        highlight default link WplusAISuggest Comment
    else
        highlight default WplusAISuggest ctermfg=244 guifg=#7c6f64
    endif
endif
if has('textprop') && empty(prop_type_get('WplusAISuggest'))
    call prop_type_add('WplusAISuggest', {'highlight': 'WplusAISuggest'})
endif

let g:wplus_load_errors = get(g:, 'wplus_load_errors', [])

" Modules are set up in this order; later entries win on any keymap collision.
"
" Not listed here, deliberately:
"   repeat  - autoloaded shim only, has no setup(). See autoload/wplus/repeat.vim.
let s:modules = ['theme', 'largefile', 'commentary', 'pairs', 'altfile', 'editorconfig', 'indent', 'statusline', 'tabline', 'gitgutter', 'blame', 'illuminate', 'surround', 'format', 'yankhighlight', 'textobj', 'bufdelete', 'quickfix', 'grep', 'replace', 'root', 'terminal', 'lsp', 'stickyscroll', 'finder', 'explorer', 'session', 'todo', 'conflict', 'ai', 'multicursor', 'register', 'outline', 'diffview', 'gitstatus', 'undotree', 'harpoon', 'marks', 'scratch', 'run', 'project', 'history', 'fold', 'markdown', 'vscode', 'keys', 'update', 'health']

" Exposed so the reference (:WplusKeys → Modules) can list every module, not
" just the ones that still own a registered mapping. Kept as a function so it
" does not look like a user-settable g:wplus_* option to :WplusHealth.
function! wplus#module_names() abort
    return copy(s:modules)
endfunction

" Validate user configuration
for s:warning in wplus#config#validate()
    call wplus#util#warn_msg('config', s:warning)
endfor
unlet! s:warning

" Load and setup modules
for s:module in s:modules
    let s:toggle = 'wplus_' . s:module . '_enabled'
    let g:[s:toggle] = get(g:, s:toggle, 1)
    if get(g:, s:toggle, 1)
        try
            execute 'call wplus#' . s:module . '#setup()'
        catch
            let s:err = 'Failed to load module ' . s:module . ': ' . v:exception
            call add(g:wplus_load_errors, '[wplus-load] ' . s:err)
            call wplus#util#error_msg('load', s:err)
        endtry
    endif
endfor
unlet! s:module s:toggle s:err

function! s:on_session_load() abort
    let l:cur_tab = tabpagenr()
    let l:cur_win = win_getid()
    
    " Iterate through all tabs and windows to trigger events for visible buffers
    for l:t in range(1, tabpagenr('$'))
        execute 'tabnext' l:t
        for l:w in range(1, winnr('$'))
            call win_gotoid(win_getid(l:w))
            try
                doautocmd FileType
            catch
                call wplus#log#log('debug', 'core', 'FileType autocmd failed: ' . v:exception)
            endtry
            try
                doautocmd BufReadPost
            catch
                call wplus#log#log('debug', 'core', 'BufReadPost autocmd failed: ' . v:exception)
            endtry
        endfor
    endfor
    
    execute 'tabnext' l:cur_tab
    call win_gotoid(l:cur_win)
    redraw!
endfunction

augroup wplus_core
    autocmd!
    autocmd SessionLoadPost * call s:on_session_load()
augroup END
