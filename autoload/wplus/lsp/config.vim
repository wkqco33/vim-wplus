" wplus/lsp/config.vim — LSP config helpers

if exists('g:autoloaded_wplus_lsp_config') | finish | endif
let g:autoloaded_wplus_lsp_config = 1

function! wplus#lsp#config#resolve_server_config(ft, root) abort
    let l:configured = get(g:wplus_lsp_servers, a:ft, [])
    if type(l:configured) == v:t_dict
        let l:root = get(l:configured, 'root', '')
        if !empty(l:root) && l:root !=# a:root
            return []
        endif
        return get(l:configured, 'cmd', [])
    elseif type(l:configured) == v:t_list
        " A plain command list (all strings) is returned as-is.
        if !empty(l:configured) && type(l:configured[0]) != v:t_dict
            return l:configured
        endif
        let l:fallback = []
        for l:cand in l:configured
            if type(l:cand) == v:t_dict
                let l:root = get(l:cand, 'root', '')
                if empty(l:root) || l:root ==# a:root
                    let l:cmd = get(l:cand, 'cmd', [])
                    if empty(l:fallback)
                        let l:fallback = l:cmd
                    endif
                    if type(l:cmd) == v:t_list && !empty(l:cmd) && executable(l:cmd[0])
                        return l:cmd
                    endif
                endif
            endif
        endfor
        return l:fallback
    endif
    return l:configured
endfunction

function! wplus#lsp#config#venv_python_bin(venv) abort
    if empty(a:venv) | return '' | endif
    let l:cands = has('win32')
        \ ? [a:venv . '/Scripts/python.exe', a:venv . '/Scripts/python']
        \ : [a:venv . '/bin/python', a:venv . '/bin/python3']
    for l:cand in l:cands
        if executable(l:cand) || filereadable(l:cand)
            return l:cand
        endif
    endfor
    return ''
endfunction

function! wplus#lsp#config#find_python_venv(root) abort
    let l:explicit = expand(get(g:, 'wplus_python_venv', ''))
    if !empty(l:explicit) && !empty(wplus#lsp#config#venv_python_bin(l:explicit))
        return l:explicit
    endif
    if !empty($VIRTUAL_ENV) && !empty(wplus#lsp#config#venv_python_bin($VIRTUAL_ENV))
        return $VIRTUAL_ENV
    endif
    if !empty($CONDA_PREFIX) && !empty(wplus#lsp#config#venv_python_bin($CONDA_PREFIX))
        return $CONDA_PREFIX
    endif
    if !empty(a:root)
        for l:name in ['.venv', 'venv', '.env', 'env']
            let l:cand = a:root . '/' . l:name
            if !empty(wplus#lsp#config#venv_python_bin(l:cand))
                return l:cand
            endif
        endfor
    endif
    return ''
endfunction

function! wplus#lsp#config#build_server_env(ft, root) abort
    if a:ft !=# 'python' | return {} | endif
    let l:venv = wplus#lsp#config#find_python_venv(a:root)
    if empty(l:venv) | return {} | endif
    let l:bin_dir = l:venv . (has('win32') ? '/Scripts' : '/bin')
    let l:sep = has('win32') ? ';' : ':'
    return {
        \ 'VIRTUAL_ENV': l:venv,
        \ 'PATH': empty($PATH) ? l:bin_dir : l:bin_dir . l:sep . $PATH,
        \ }
endfunction

function! wplus#lsp#config#workspace_configuration_items(ft, python_path, items) abort
    let l:out = []
    if type(a:items) != v:t_list | return l:out | endif
    for l:item in a:items
        let l:section = type(l:item) == v:t_dict ? get(l:item, 'section', '') : ''
        if a:ft ==# 'python' && !empty(a:python_path)
            if l:section ==# 'python'
                call add(l:out, {'pythonPath': a:python_path})
            elseif l:section ==# 'python.pythonPath'
                call add(l:out, a:python_path)
            else
                call add(l:out, {})
            endif
        else
            call add(l:out, {})
        endif
    endfor
    return l:out
endfunction

function! wplus#lsp#config#job_running(job) abort
    return type(a:job) == v:t_job && job_status(a:job) ==# 'run'
endfunction

function! wplus#lsp#config#project_root() abort
    let l:root = exists('*wplus#root#find_root') ? wplus#root#find_root() : ''
    return empty(l:root) ? getcwd() : resolve(fnamemodify(l:root, ':p'))
endfunction

function! wplus#lsp#config#server_key(ft, root) abort
    return a:ft . "\n" . a:root
endfunction
