" wplus/ai/project_context/symbols.vim — Language-aware declaration extraction

if exists('g:autoloaded_wplus_ai_project_context_symbols') | finish | endif
let g:autoloaded_wplus_ai_project_context_symbols = 1

let s:keywords = {'if': 1, 'for': 1, 'switch': 1, 'while': 1, 'do': 1,
    \ 'else': 1, 'return': 1, 'case': 1, 'goto': 1, 'break': 1,
    \ 'continue': 1, 'throw': 1, 'sizeof': 1, 'typeof': 1, 'alignof': 1,
    \ 'static_cast': 1, 'dynamic_cast': 1, 'reinterpret_cast': 1,
    \ 'const_cast': 1, 'new': 1, 'delete': 1,
    \ 'func': 1, 'def': 1, 'class': 1, 'fn': 1, 'const': 1, 'let': 1, 'var': 1,
    \ 'function': 1, 'struct': 1, 'impl': 1, 'trait': 1, 'enum': 1,
    \ 'module': 1, 'pub': 1, 'fun': 1, 'object': 1, 'interface': 1,
    \ 'namespace': 1, 'typename': 1, 'template': 1, 'using': 1,
    \ 'operator': 1, 'virtual': 1, 'override': 1, 'final': 1,
    \ 'explicit': 1, 'inline': 1, 'constexpr': 1, 'static': 1,
    \ 'extern': 1, 'friend': 1, 'typedef': 1, 'auto': 1}

function! wplus#ai#project_context#symbols#decl_entry(ft, line) abort
    let l:t = trim(a:line)
    if empty(l:t)
        return {}
    endif
    let l:m = []
    if a:ft ==# 'python'
        let l:m = matchlist(l:t, '\v^%(async\s+)?(def|class)\s+(\w+)')
        if !empty(l:m)
            return {'kind': l:m[1], 'name': l:m[2]}
        endif
    elseif a:ft ==# 'go'
        let l:m = matchlist(l:t, '\v^(func|type|const|var)\s+%(\([^)]*\)\s+)?(\w+)')
        if !empty(l:m)
            return {'kind': l:m[1], 'name': l:m[2]}
        endif
    elseif a:ft =~# '\v^(c|cpp)$'
        let l:m = matchlist(l:t, '\v^(class|struct|enum\s+class|enum|namespace)\s+(\w+)')
        if !empty(l:m)
            return {'kind': matchstr(l:m[1], '\m^\w\+'), 'name': l:m[2]}
        endif
        let l:m = matchlist(l:t, '\v^%(\w+%(::\w+)*[*&\s]+)+(\w+)\s*\([^)]*\)\s*%(\s*%(const|noexcept|override|final))*\s*%(;|\{)?\s*$')
        if !empty(l:m)
            return {'kind': 'function', 'name': l:m[1]}
        endif
    elseif a:ft =~# '\v^(typescript|javascript|typescriptreact|javascriptreact)$'
        let l:m = matchlist(l:t, '\v^%(export\s+)?%(async\s+)?(function|class|interface|type|enum)\s+(\w+)')
        if !empty(l:m)
            return {'kind': l:m[1], 'name': l:m[2]}
        endif
        let l:m = matchlist(l:t, '\v^%(export\s+)?(const|let|var)\s+(\w+)\s*\=')
        if !empty(l:m)
            return {'kind': l:m[1], 'name': l:m[2]}
        endif
    elseif a:ft ==# 'rust'
        let l:m = matchlist(l:t, '\v^%(pub\s+)?%(async\s+)?(fn|struct|enum|trait|impl|type)\s+%(<[^>]*>\s+)?(\w+)')
        if !empty(l:m)
            return {'kind': l:m[1], 'name': l:m[2]}
        endif
    elseif a:ft ==# 'java'
        let l:m = matchlist(l:t, '\v^%(\w+\s+)*(class|interface|enum)\s+(\w+)')
        if !empty(l:m)
            return {'kind': l:m[1], 'name': l:m[2]}
        endif
        let l:m = matchlist(l:t, '\v^%(\w+\s+)+(\w+)\s*\(')
        if !empty(l:m)
            return {'kind': 'method', 'name': l:m[1]}
        endif
    elseif a:ft ==# 'kotlin'
        let l:m = matchlist(l:t, '\v^%(public|private|protected|internal)?\s*(class|object|interface|enum\s+class)\s+(\w+)')
        if !empty(l:m)
            return {'kind': matchstr(l:m[1], '\m^\w\+'), 'name': l:m[2]}
        endif
        let l:m = matchlist(l:t, '\v^%(public|private|protected|internal)?\s*%(suspend\s+)?fun\s+(\w+)\s*\(')
        if !empty(l:m)
            return {'kind': 'fun', 'name': l:m[1]}
        endif
    elseif a:ft ==# 'ruby'
        let l:m = matchlist(l:t, '\v^(def|class|module)\s+(\w+)')
        if !empty(l:m)
            return {'kind': l:m[1], 'name': l:m[2]}
        endif
    elseif a:ft ==# 'lua'
        let l:m = matchlist(l:t, '\v^%(local\s+)?function\s+(\w+)')
        if !empty(l:m)
            return {'kind': 'function', 'name': l:m[1]}
        endif
    elseif a:ft ==# 'vim'
        let l:m = matchlist(l:t, '\v^fu%[nction]!?\s+([A-Za-z0-9_#]+)')
        if !empty(l:m)
            return {'kind': 'function', 'name': l:m[1]}
        endif
    else
        let l:m = matchlist(l:t, '\v^%(public|private|protected|export|pub)?\s*(class|struct|interface|enum|def|func|function|fn)\s+(\w+)')
        if !empty(l:m)
            return {'kind': l:m[1], 'name': l:m[2]}
        endif
    endif
    return {}
endfunction

" Public: declaration lines (used for cross-file signature blocks).
function! wplus#ai#project_context#symbols#extract_declarations(lines, ft, max_lines) abort
    let l:out = []
    let l:in_block = 0
    for l:line in a:lines
        if len(l:out) >= a:max_lines
            break
        endif
        let l:t = trim(l:line)
        if empty(l:t)
            continue
        endif
        if l:in_block > 0
            call add(l:out, l:line)
            let l:in_block -= 1
            if l:t =~# '\m^\s*[)}];\=' || l:t =~# '\m[)}];\=\s*$'
                let l:in_block = 0
            endif
            continue
        endif
        if !empty(wplus#ai#project_context#symbols#decl_entry(a:ft, l:line))
            call add(l:out, l:line)
            if l:t =~# '\m{\s*$' && l:t !~# '\m}'
                let l:in_block = 4
            endif
        endif
    endfor
    return join(l:out, "\n")
endfunction

function! wplus#ai#project_context#symbols#extract_entries(lines, ft, max_symbols) abort
    let l:out = []
    let l:seen = {}
    let l:lnum = 0
    for l:line in a:lines
        let l:lnum += 1
        if len(l:out) >= a:max_symbols
            break
        endif
        let l:entry = wplus#ai#project_context#symbols#decl_entry(a:ft, l:line)
        if empty(l:entry)
            continue
        endif
        let l:name = l:entry.name
        if has_key(s:keywords, l:name) || has_key(l:seen, l:name) || len(l:name) < 2
            continue
        endif
        let l:seen[l:name] = 1
        call add(l:out, {'name': l:name, 'kind': l:entry.kind, 'lnum': l:lnum})
    endfor
    return l:out
endfunction

