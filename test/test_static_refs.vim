" test/test_static_refs.vim — Guard against script-local references broken by file splits

let s:repo = fnamemodify(resolve(expand('<sfile>:p')), ':h:h')

function! s:list_source_files() abort
    let l:files = []
    for l:pattern in ['autoload/**/*.vim', 'plugin/*.vim']
        call extend(l:files, globpath(s:repo, l:pattern, 0, 1))
    endfor
    return sort(l:files)
endfunction

function! s:defined_names(lines) abort
    let l:funcs = {}
    let l:vars = {}
    for l:line in a:lines
        let l:m = matchlist(l:line, '\m^\s*fu\%[nction]!\?\s\+s:\([A-Za-z0-9_]\+\)\s*(')
        if !empty(l:m)
            let l:funcs[l:m[1]] = 1
        endif
        let l:m = matchlist(l:line, '\m\<let\s\+s:\([A-Za-z0-9_]\+\)\>')
        if !empty(l:m)
            let l:vars[l:m[1]] = 1
        endif
        let l:m = matchlist(l:line, '\m\<for\s\+s:\([A-Za-z0-9_]\+\)\>')
        if !empty(l:m)
            let l:vars[l:m[1]] = 1
        endif
    endfor
    return {'funcs': l:funcs, 'vars': l:vars}
endfunction

function! Test_no_undefined_script_local_references() abort
    let l:problems = []
    for l:file in s:list_source_files()
        let l:lines = readfile(l:file)
        let l:defs = s:defined_names(l:lines)
        let l:rel = fnamemodify(l:file, ':.')
        let l:lnum = 0
        for l:line in l:lines
            let l:lnum += 1
            if l:line =~# '\m^\s*"'
                continue
            endif
            let l:pos = 0
            while 1
                let l:hit = matchstrpos(l:line,
                    \ '\mfunction(\s*[''"]s:\zs[A-Za-z0-9_]\+\ze[''"]', l:pos)
                if l:hit[1] < 0 | break | endif
                if !has_key(l:defs.funcs, l:hit[0])
                    call add(l:problems, l:rel . ':' . l:lnum . ' unresolved funcref s:' . l:hit[0])
                endif
                let l:pos = l:hit[2]
            endwhile
            let l:pos = 0
            while 1
                let l:hit = matchstrpos(l:line,
                    \ '\m\<s:\zs[A-Za-z0-9_]\+\ze\s*(', l:pos)
                if l:hit[1] < 0 | break | endif
                if !has_key(l:defs.funcs, l:hit[0]) && !has_key(l:defs.vars, l:hit[0])
                    call add(l:problems, l:rel . ':' . l:lnum . ' unresolved call s:' . l:hit[0] . '()')
                endif
                let l:pos = l:hit[2]
            endwhile
        endfor
    endfor
    call assert_equal([], l:problems,
        \ 'Script-local references must resolve inside the file that uses them: ' . join(l:problems, '; '))
endfunction
