" wplus/ai/project_context/imports.vim — Project context imports helpers

if exists('g:autoloaded_wplus_ai_project_context_imports') | finish | endif
let g:autoloaded_wplus_ai_project_context_imports = 1

function! wplus#ai#project_context#imports#path_within_dir(path, dir) abort
    if empty(a:path) || empty(a:dir)
        return 0
    endif
    let l:p = resolve(fnamemodify(a:path, ':p'))
    let l:d = substitute(resolve(fnamemodify(a:dir, ':p')), '\m/\+$', '', '') . '/'
    return strpart(l:p, 0, strlen(l:d)) ==# l:d
endfunction

function! wplus#ai#project_context#imports#resolve_import_paths() abort
    let l:ft = &filetype
    let l:cur_full = expand('%:p')
    if empty(l:cur_full)
        return []
    endif
    let l:cur_dir = fnamemodify(l:cur_full, ':h')
    let l:root = wplus#root#find_root()
    let l:boundary = !empty(l:root) ? l:root : l:cur_dir
    let l:scan = getline(1, min([line('$'), 80]))
    let l:paths = []
    let l:seen = {resolve(l:cur_full): 1}

    if l:ft =~# '\v^(c|cpp)$'
        let l:dirs = [l:cur_dir, l:cur_dir . '/../include']
        if !empty(l:root)
            call extend(l:dirs, [l:root . '/include', l:root])
        endif
        for l:line in l:scan
            let l:inc = matchstr(l:line, '\v^\s*#include\s+"\zs[^"]+\ze"')
            if empty(l:inc) | continue | endif
            for l:d in l:dirs
                let l:cand = simplify(l:d . '/' . l:inc)
                if filereadable(l:cand) && wplus#ai#project_context#imports#path_within_dir(l:cand, l:boundary)
                    let l:res = resolve(l:cand)
                    if !has_key(l:seen, l:res)
                        let l:seen[l:res] = 1
                        call add(l:paths, l:cand)
                    endif
                    break
                endif
            endfor
        endfor
    elseif l:ft ==# 'python'
        for l:line in l:scan
            let l:mod = ''
            let l:rel_only = 0
            let l:m = matchlist(l:line, '\v^\s*from\s+\.([A-Za-z0-9_.]+)\s+import\s+')
            if !empty(l:m)
                let l:mod = l:m[1]
                let l:rel_only = 1
            else
                let l:m2 = matchlist(l:line, '\v^\s*%(from|import)\s+([A-Za-z0-9_.]+)')
                if !empty(l:m2)
                    let l:mod = l:m2[1]
                endif
            endif
            if empty(l:mod) | continue | endif
            let l:sub = substitute(l:mod, '\m\.', '/', 'g')
            let l:bases = l:rel_only ? [l:cur_dir] : (!empty(l:root) ? [l:cur_dir, l:root] : [l:cur_dir])
            for l:b in l:bases
                for l:cand in [l:b . '/' . l:sub . '.py', l:b . '/' . l:sub . '/__init__.py']
                    if filereadable(l:cand) && wplus#ai#project_context#imports#path_within_dir(l:cand, l:boundary)
                        let l:res = resolve(l:cand)
                        if !has_key(l:seen, l:res)
                            let l:seen[l:res] = 1
                            call add(l:paths, l:cand)
                        endif
                        break
                    endif
                endfor
            endfor
        endfor
    elseif l:ft =~# '\v^(typescript|javascript|typescriptreact|javascriptreact)$'
        for l:line in l:scan
            let l:spec = matchstr(l:line, '\v%(from\s+|require\s*\(\s*)[''"]\zs\.[^''"]+\ze[''"]')
            if empty(l:spec) | continue | endif
            let l:base = simplify(l:cur_dir . '/' . l:spec)
            for l:ext in ['', '.ts', '.tsx', '.js', '.jsx', '/index.ts', '/index.js']
                let l:cand = l:base . l:ext
                if filereadable(l:cand) && wplus#ai#project_context#imports#path_within_dir(l:cand, l:boundary)
                    let l:res = resolve(l:cand)
                    if !has_key(l:seen, l:res)
                        let l:seen[l:res] = 1
                        call add(l:paths, l:cand)
                    endif
                    break
                endif
            endfor
        endfor
    elseif l:ft ==# 'go'
        for l:cand in globpath(escape(l:cur_dir, ','), '*.go', 1, 1)
            if l:cand =~# '\m_test\.go$'
                continue
            endif
            if wplus#ai#project_context#imports#path_within_dir(l:cand, l:boundary)
                let l:res = resolve(l:cand)
                if !has_key(l:seen, l:res)
                    let l:seen[l:res] = 1
                    call add(l:paths, l:cand)
                    if len(l:paths) >= 3 | break | endif
                endif
            endif
        endfor
    elseif l:ft ==# 'vim' && !empty(l:root)
        for l:line in l:scan
            let l:idx = 0
            while 1
                let l:m = matchstrpos(l:line, '\vwplus#\zs[a-z0-9_#]+\ze#', l:idx)
                if l:m[1] == -1 | break | endif
                let l:cand = l:root . '/autoload/wplus/' . substitute(l:m[0], '\m#', '/', 'g') . '.vim'
                if filereadable(l:cand) && wplus#ai#project_context#imports#path_within_dir(l:cand, l:boundary)
                    let l:res = resolve(l:cand)
                    if !has_key(l:seen, l:res)
                        let l:seen[l:res] = 1
                        call add(l:paths, l:cand)
                    endif
                endif
                let l:idx = l:m[2]
            endwhile
        endfor
    endif
    return l:paths[:2]
endfunction
