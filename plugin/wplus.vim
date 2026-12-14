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

function! s:validate_config() abort
    " Validate numeric settings
    if exists('g:wplus_explorer_max_entries')
        if type(g:wplus_explorer_max_entries) != v:t_number || g:wplus_explorer_max_entries < 1
            let g:wplus_explorer_max_entries = 1000
            echomsg '[wplus] Warning: wplus_explorer_max_entries must be a positive number, reset to 1000'
        endif
    endif
    if exists('g:wplus_explorer_max_depth')
        if type(g:wplus_explorer_max_depth) != v:t_number || g:wplus_explorer_max_depth < 1
            let g:wplus_explorer_max_depth = 8
            echomsg '[wplus] Warning: wplus_explorer_max_depth must be a positive number, reset to 8'
        endif
    endif
    if exists('g:wplus_blame_delay')
        if type(g:wplus_blame_delay) != v:t_number || g:wplus_blame_delay < 0
            let g:wplus_blame_delay = 500
            echomsg '[wplus] Warning: wplus_blame_delay must be a non-negative number, reset to 500'
        endif
    endif
    if exists('g:wplus_lsp_hover_delay')
        if type(g:wplus_lsp_hover_delay) != v:t_number || g:wplus_lsp_hover_delay < 0
            let g:wplus_lsp_hover_delay = 1000
            echomsg '[wplus] Warning: wplus_lsp_hover_delay must be a non-negative number, reset to 1000'
        endif
    endif
    if exists('g:wplus_lsp_auto_hover')
        if type(g:wplus_lsp_auto_hover) != v:t_number || index([0, 1], g:wplus_lsp_auto_hover) < 0
            let g:wplus_lsp_auto_hover = 1
            echomsg '[wplus] Warning: wplus_lsp_auto_hover must be 0 or 1, reset to 1'
        endif
    endif
    if exists('g:wplus_lsp_hover_translate')
        \ && (type(g:wplus_lsp_hover_translate) != v:t_number || index([0, 1], g:wplus_lsp_hover_translate) < 0)
        let g:wplus_lsp_hover_translate = 0
        echomsg '[wplus] Warning: wplus_lsp_hover_translate must be 0 or 1, reset to 0'
    endif
    for l:flag in ['wplus_finder_preview', 'wplus_lsp_virtual_diag', 'wplus_statusline_breadcrumbs', 'wplus_markdown_scroll_sync', 'wplus_ai_suggest_project_context', 'wplus_ai_tab_complete', 'wplus_stickyscroll_enabled', 'wplus_replace_enabled']
        if exists('g:' . l:flag)
            if type(g:[l:flag]) != v:t_number || index([0, 1], g:[l:flag]) < 0
                let g:[l:flag] = 1
                echomsg '[wplus] Warning: ' . l:flag . ' must be 0 or 1, reset to 1'
            endif
        endif
    endfor
    if exists('g:wplus_illuminate_delay')
        if type(g:wplus_illuminate_delay) != v:t_number || g:wplus_illuminate_delay < 0
            let g:wplus_illuminate_delay = 200
            echomsg '[wplus] Warning: wplus_illuminate_delay must be a non-negative number, reset to 200'
        endif
    endif
    if exists('g:wplus_yank_duration')
        if type(g:wplus_yank_duration) != v:t_number || g:wplus_yank_duration < 0
            let g:wplus_yank_duration = 250
            echomsg '[wplus] Warning: wplus_yank_duration must be a non-negative number, reset to 250'
        endif
    endif
    if exists('g:wplus_harpoon_max_slots')
        if type(g:wplus_harpoon_max_slots) != v:t_number || g:wplus_harpoon_max_slots < 1
            let g:wplus_harpoon_max_slots = 4
            echomsg '[wplus] Warning: wplus_harpoon_max_slots must be a positive number, reset to 4'
        endif
    endif
    if exists('g:wplus_scratch_height')
        if type(g:wplus_scratch_height) != v:t_number || g:wplus_scratch_height < 1
            let g:wplus_scratch_height = 15
            echomsg '[wplus] Warning: wplus_scratch_height must be a positive number, reset to 15'
        endif
    endif
    if exists('g:wplus_history_max')
        if type(g:wplus_history_max) != v:t_number || g:wplus_history_max < 1
            let g:wplus_history_max = 50
            echomsg '[wplus] Warning: wplus_history_max must be a positive number, reset to 50'
        endif
    endif
    if exists('g:wplus_fold_level')
        if type(g:wplus_fold_level) != v:t_number || g:wplus_fold_level < 0
            let g:wplus_fold_level = 99
            echomsg '[wplus] Warning: wplus_fold_level must be a non-negative number, reset to 99'
        endif
    endif
    if exists('g:wplus_fold_column')
        if type(g:wplus_fold_column) != v:t_number || g:wplus_fold_column < 0
            let g:wplus_fold_column = 0
            echomsg '[wplus] Warning: wplus_fold_column must be a non-negative number, reset to 0'
        endif
    endif
    if exists('g:wplus_update_check_interval')
        if type(g:wplus_update_check_interval) != v:t_number || g:wplus_update_check_interval < 0
            let g:wplus_update_check_interval = 86400
            echomsg '[wplus] Warning: wplus_update_check_interval must be a non-negative number, reset to 86400'
        endif
    endif
    if exists('g:wplus_largefile_size')
        if type(g:wplus_largefile_size) != v:t_number || g:wplus_largefile_size < 0
            let g:wplus_largefile_size = 1048576
            echomsg '[wplus] Warning: wplus_largefile_size must be a non-negative number, reset to 1048576'
        endif
    endif
    if exists('g:wplus_ai_suggest_context_chars')
        if type(g:wplus_ai_suggest_context_chars) != v:t_number || g:wplus_ai_suggest_context_chars < 0
            let g:wplus_ai_suggest_context_chars = 3000
            echomsg '[wplus] Warning: wplus_ai_suggest_context_chars must be a non-negative number, reset to 3000'
        endif
    endif
    if exists('g:wplus_stickyscroll_max_lines')
        if type(g:wplus_stickyscroll_max_lines) != v:t_number || g:wplus_stickyscroll_max_lines < 1 || g:wplus_stickyscroll_max_lines > 10
            let g:wplus_stickyscroll_max_lines = 3
            echomsg '[wplus] Warning: wplus_stickyscroll_max_lines must be 1..10, reset to 3'
        endif
    endif

    " Validate string settings
    if exists('g:wplus_indent_char')
        if type(g:wplus_indent_char) != v:t_string || strchars(g:wplus_indent_char) != 1
            let g:wplus_indent_char = '▏'
            echomsg '[wplus] Warning: wplus_indent_char must be a single character, reset to ▏'
        endif
    endif
    if exists('g:wplus_blame_prefix')
        if type(g:wplus_blame_prefix) != v:t_string
            let g:wplus_blame_prefix = '   '
            echomsg '[wplus] Warning: wplus_blame_prefix must be a string, reset to spaces'
        endif
    endif
    if exists('g:wplus_blame_template')
        if type(g:wplus_blame_template) != v:t_string
            let g:wplus_blame_template = '<author>, <date> • <summary>'
            echomsg '[wplus] Warning: wplus_blame_template must be a string, reset to default'
        endif
    endif
    if exists('g:wplus_markdown_backend')
        if type(g:wplus_markdown_backend) != v:t_string || index(['auto', 'vim', 'pandoc', 'cmark'], g:wplus_markdown_backend) < 0
            let g:wplus_markdown_backend = 'auto'
            echomsg '[wplus] Warning: wplus_markdown_backend must be auto|vim|pandoc|cmark, reset to auto'
        endif
    endif
    if exists('g:wplus_markdown_theme')
        if type(g:wplus_markdown_theme) != v:t_string || index(['auto', 'light', 'dark'], g:wplus_markdown_theme) < 0
            let g:wplus_markdown_theme = 'auto'
            echomsg '[wplus] Warning: wplus_markdown_theme must be auto|light|dark, reset to auto'
        endif
    endif
    if exists('g:wplus_markdown_browser')
        if type(g:wplus_markdown_browser) != v:t_string
            let g:wplus_markdown_browser = ''
            echomsg '[wplus] Warning: wplus_markdown_browser must be a string, reset to empty'
        endif
    endif
endfunction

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
call s:validate_config()

" Load and setup modules
for s:module in s:modules
    let s:toggle = 'wplus_' . s:module . '_enabled'
    let g:[s:toggle] = get(g:, s:toggle, 1)
    if get(g:, s:toggle, 1)
        try
            execute 'call wplus#' . s:module . '#setup()'
        catch
            let s:err = '[wplus] Failed to load module ' . s:module . ': ' . v:exception
            call add(g:wplus_load_errors, s:err)
            echomsg s:err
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
            silent! doautocmd FileType
            silent! doautocmd BufReadPost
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
