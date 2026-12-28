" wplus/explorer/actions.vim — Pure path/filesystem helpers for Explorer

if exists('g:autoloaded_wplus_explorer_actions') | finish | endif
let g:autoloaded_wplus_explorer_actions = 1

function! wplus#explorer#actions#normalize_dir(path) abort
    let l:path = simplify(fnamemodify(a:path, ':p'))
    if l:path !=# '/'
        let l:path = substitute(l:path, '\m/\+$', '', '')
    endif
    return l:path
endfunction

function! wplus#explorer#actions#inside_root(path, root) abort
    let l:root = resolve(wplus#explorer#actions#normalize_dir(a:root))
    let l:path = fnamemodify(a:path, ':p')
    let l:parent = resolve(fnamemodify(l:path, ':h'))
    let l:target = (filereadable(l:path) || isdirectory(l:path)) ? resolve(l:path) : l:parent . '/' . fnamemodify(l:path, ':t')
    return l:target ==# l:root || l:target[: len(l:root)] ==# l:root . '/'
endfunction

function! wplus#explorer#actions#open_file_in_edit_win(path, ...) abort
    let l:cmd = a:0 > 0 ? a:1 : 'edit'
    if l:cmd ==# 'tabedit'
        execute 'tabedit' fnameescape(a:path)
        return
    endif

    if l:cmd !=# 'tabedit'
        call wplus#util#goto_edit_window()
        if l:cmd ==# 'split'
            split
        elseif l:cmd ==# 'vsplit'
            vsplit
        endif
    endif
    
    execute 'edit' fnameescape(a:path)
endfunction

function! wplus#explorer#actions#create_entry(parent, name, root) abort
    if empty(a:name) | return 0 | endif
    if a:name =~# '\m^/' || a:name =~# '\m^\a:\\' || a:name =~# '\m\.\.'
        call wplus#util#warn_msg('explorer', 'path must stay inside the project root')
        return 0
    endif
    let l:full_path = a:parent . '/' . a:name
    if !wplus#explorer#actions#inside_root(l:full_path, a:root)
        call wplus#util#warn_msg('explorer', 'path must stay inside the project root')
        return 0
    endif
    if filereadable(l:full_path) || isdirectory(l:full_path)
        call wplus#util#warn_msg('explorer', 'already exists: ' . a:name)
        return 0
    endif
    if a:name =~# '\m/$'
        call mkdir(l:full_path, 'p')
    else
        let l:dir = fnamemodify(l:full_path, ':h')
        if !isdirectory(l:dir)
            call mkdir(l:dir, 'p')
        endif
        if writefile([], l:full_path) != 0
            call wplus#util#error_msg('explorer', 'Failed to create: ' . a:name)
            return 0
        endif
    endif
    return 1
endfunction

function! wplus#explorer#actions#dir_is_nonempty(path) abort
    try
        return !empty(readdir(a:path))
    catch
        call wplus#log#log('debug', 'explorer', 'directory read failed: ' . v:exception)
        return 1
    endtry
endfunction
