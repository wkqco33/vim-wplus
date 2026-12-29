" wplus/ai/project_context/imports.vim — Import parsing and resolution helpers

if exists('g:autoloaded_wplus_ai_project_context_imports') | finish | endif
let g:autoloaded_wplus_ai_project_context_imports = 1

let s:MAX_FILE_BYTES = 65536
let s:EXT_FT = {
    \ 'py': 'python', 'go': 'go', 'c': 'c', 'h': 'c',
    \ 'cpp': 'cpp', 'cc': 'cpp', 'cxx': 'cpp', 'hpp': 'cpp', 'hh': 'cpp',
    \ 'js': 'javascript', 'jsx': 'javascriptreact', 'mjs': 'javascript', 'cjs': 'javascript',
    \ 'ts': 'typescript', 'tsx': 'typescriptreact',
    \ 'rs': 'rust', 'java': 'java', 'kt': 'kotlin', 'rb': 'ruby',
    \ 'lua': 'lua', 'vim': 'vim',
    \ }

function! wplus#ai#project_context#imports#detect_ft(path) abort
    let l:ext = tolower(fnamemodify(a:path, ':e'))
    return get(s:EXT_FT, l:ext, '')
endfunction

function! wplus#ai#project_context#imports#path_within_dir(path, dir) abort
    if empty(a:path) || empty(a:dir)
        return 0
    endif
    let l:p = resolve(fnamemodify(a:path, ':p'))
    let l:d = substitute(resolve(fnamemodify(a:dir, ':p')), '\m/\+$', '', '') . '/'
    return strpart(l:p, 0, strlen(l:d)) ==# l:d
endfunction

" Parse imports from the first lines of a file into spec dictionaries:
" {'kind': 'include'|'py_abs'|'py_rel'|'js_rel'|'vim'|'go_dir', 'value': ..., 'depth': N}
function! wplus#ai#project_context#imports#parse_specs(ft, lines) abort
    let l:specs = []
    if a:ft ==# 'go'
        return [{'kind': 'go_dir', 'value': '', 'depth': 0}]
    endif
    for l:line in a:lines
        if a:ft =~# '\v^(c|cpp)$'
            let l:inc = matchstr(l:line, '\v^\s*#include\s+"\zs[^"]+\ze"')
            if !empty(l:inc)
                call add(l:specs, {'kind': 'include', 'value': l:inc, 'depth': 0})
            endif
        elseif a:ft ==# 'python'
            let l:m = matchlist(l:line, '\v^\s*from\s+(\.+)([A-Za-z0-9_.]*)\s+import\s+')
            if !empty(l:m)
                let l:depth = strlen(l:m[1])
                let l:mod = substitute(l:m[2], '\m\.', '/', 'g')
                if !empty(l:mod)
                    call add(l:specs, {'kind': 'py_rel', 'value': l:mod, 'depth': l:depth})
                else
                    let l:rest = substitute(matchstr(l:line, '\vimport\s+\zs.*'), '\m[()]', '', 'g')
                    for l:part in split(l:rest, ',')
                        let l:name = trim(matchstr(l:part, '\v^[A-Za-z_][A-Za-z0-9_]*'))
                        if !empty(l:name)
                            call add(l:specs, {'kind': 'py_rel', 'value': l:name, 'depth': l:depth})
                        endif
                    endfor
                endif
                continue
            endif
            let l:m2 = matchlist(l:line, '\v^\s*%(from|import)\s+([A-Za-z_][A-Za-z0-9_.]*)')
            if !empty(l:m2)
                call add(l:specs, {'kind': 'py_abs', 'value': substitute(l:m2[1], '\m\.', '/', 'g'), 'depth': 0})
            endif
        elseif a:ft =~# '\v^(typescript|javascript|typescriptreact|javascriptreact)$'
            let l:spec = matchstr(l:line, '\v%(from\s+|require\s*\(\s*)[''"]\zs\.[^''"]+\ze[''"]')
            if !empty(l:spec)
                call add(l:specs, {'kind': 'js_rel', 'value': l:spec, 'depth': 0})
            endif
        elseif a:ft ==# 'vim'
            let l:idx = 0
            while 1
                let l:m = matchstrpos(l:line, '\vwplus#\zs[a-z0-9_#]+\ze#', l:idx)
                if l:m[1] == -1
                    break
                endif
                call add(l:specs, {'kind': 'vim', 'value': l:m[0], 'depth': 0})
                let l:idx = l:m[2]
            endwhile
        endif
    endfor
    return l:specs
endfunction

function! s:usable_candidate(cand, boundary) abort
    if !filereadable(a:cand)
        return 0
    endif
    if !wplus#ai#project_context#imports#path_within_dir(a:cand, a:boundary)
        return 0
    endif
    return !wplus#ai#security#is_sensitive_file(a:cand)
endfunction

" Resolve one parsed spec to existing absolute paths inside boundary.
function! wplus#ai#project_context#imports#resolve_spec(ft, spec, cur_dir, root, boundary) abort
    let l:out = []
    let l:kind = a:spec.kind
    if l:kind ==# 'include'
        let l:dirs = [a:cur_dir, simplify(a:cur_dir . '/../include')]
        if !empty(a:root)
            call extend(l:dirs, [a:root . '/include', a:root])
        endif
        for l:d in l:dirs
            let l:cand = simplify(l:d . '/' . a:spec.value)
            if s:usable_candidate(l:cand, a:boundary)
                call add(l:out, l:cand)
                break
            endif
        endfor
    elseif l:kind ==# 'py_rel'
        let l:base = a:cur_dir
        let l:level = 1
        while l:level < a:spec.depth
            let l:base .= '/..'
            let l:level += 1
        endwhile
        let l:base = simplify(l:base)
        for l:cand in [l:base . '/' . a:spec.value . '.py', l:base . '/' . a:spec.value . '/__init__.py']
            if s:usable_candidate(l:cand, a:boundary)
                call add(l:out, l:cand)
                break
            endif
        endfor
    elseif l:kind ==# 'py_abs'
        let l:bases = [a:cur_dir]
        if !empty(a:root) && a:root !=# a:cur_dir
            call add(l:bases, a:root)
        endif
        for l:b in l:bases
            for l:cand in [l:b . '/' . a:spec.value . '.py', l:b . '/' . a:spec.value . '/__init__.py']
                if s:usable_candidate(l:cand, a:boundary)
                    call add(l:out, l:cand)
                    break
                endif
            endfor
            if !empty(l:out)
                break
            endif
        endfor
    elseif l:kind ==# 'js_rel'
        let l:base = simplify(a:cur_dir . '/' . a:spec.value)
        for l:ext in ['', '.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs',
                    \ '/index.ts', '/index.tsx', '/index.js', '/index.jsx']
            let l:cand = l:base . l:ext
            if s:usable_candidate(l:cand, a:boundary)
                call add(l:out, l:cand)
                break
            endif
        endfor
    elseif l:kind ==# 'vim'
        if !empty(a:root)
            let l:cand = a:root . '/autoload/wplus/' . substitute(a:spec.value, '\m#', '/', 'g') . '.vim'
            if s:usable_candidate(l:cand, a:boundary)
                call add(l:out, l:cand)
            endif
        endif
    elseif l:kind ==# 'go_dir'
        for l:cand in globpath(escape(a:cur_dir, ','), '*.go', 1, 1)
            if l:cand =~# '\m_test\.go$'
                continue
            endif
            if s:usable_candidate(l:cand, a:boundary)
                call add(l:out, l:cand)
                if len(l:out) >= 3
                    break
                endif
            endif
        endfor
    endif
    return l:out
endfunction

function! wplus#ai#project_context#imports#root_rel(full, root) abort
    if empty(a:full) || empty(a:root)
        return ''
    endif
    let l:p = resolve(fnamemodify(a:full, ':p'))
    let l:r = substitute(resolve(fnamemodify(a:root, ':p')), '\m/\+$', '', '') . '/'
    if strpart(l:p, 0, strlen(l:r)) ==# l:r
        return strpart(l:p, strlen(l:r))
    endif
    return ''
endfunction

" Shared safe file reader: refuses sensitive names/content and oversized files.
function! wplus#ai#project_context#imports#read_lines(path, max_lines) abort
    if empty(a:path) || wplus#ai#security#is_sensitive_file(a:path)
        return []
    endif
    let l:full = fnamemodify(a:path, ':p')
    let l:buf = bufnr(l:full)
    if l:buf > 0 && bufloaded(l:buf)
        if getbufvar(l:buf, 'wplus_largefile', 0)
            return []
        endif
        let l:lines = getbufline(l:buf, 1, a:max_lines)
    elseif filereadable(l:full)
        let l:size = getfsize(l:full)
        if l:size <= 0 || l:size > s:MAX_FILE_BYTES
            return []
        endif
        try
            let l:lines = readfile(l:full, '', a:max_lines)
        catch
            return []
        endtry
    else
        return []
    endif
    if wplus#ai#security#is_sensitive_source(l:full, join(l:lines, "\n"))
        return []
    endif
    return l:lines
endfunction

function! wplus#ai#project_context#imports#resolve_import_paths(...) abort
    let l:path = a:0 >= 1 && !empty(a:1) ? a:1 : expand('%:p')
    if empty(l:path)
        return []
    endif
    let l:full = fnamemodify(l:path, ':p')
    let l:cur_dir = fnamemodify(l:full, ':h')
    let l:root = wplus#root#find_root()
    let l:boundary = !empty(l:root) ? l:root : l:cur_dir
    let l:ft = l:full ==# expand('%:p') ? &filetype : wplus#ai#project_context#imports#detect_ft(l:full)
    if empty(l:ft)
        return []
    endif
    let l:lines = wplus#ai#project_context#imports#read_lines(l:full, 80)
    if empty(l:lines)
        return []
    endif
    let l:seen = {resolve(l:full): 1}
    let l:paths = []
    for l:spec in wplus#ai#project_context#imports#parse_specs(l:ft, l:lines)
        for l:cand in wplus#ai#project_context#imports#resolve_spec(l:ft, l:spec, l:cur_dir, l:root, l:boundary)
            if len(l:paths) >= 3
                break
            endif
            let l:res = resolve(l:cand)
            if !has_key(l:seen, l:res)
                let l:seen[l:res] = 1
                call add(l:paths, l:cand)
            endif
        endfor
        if len(l:paths) >= 3
            break
        endif
    endfor
    return l:paths
endfunction
