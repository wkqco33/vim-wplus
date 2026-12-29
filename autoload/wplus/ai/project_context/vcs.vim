" wplus/ai/project_context/vcs.vim — Cached working-tree change list for context

if exists('g:autoloaded_wplus_ai_project_context_vcs') | finish | endif
let g:autoloaded_wplus_ai_project_context_vcs = 1

let s:cache = {}
let s:ttl = 10

function! wplus#ai#project_context#vcs#reset() abort
    let s:cache = {}
endfunction

" Cached {relative_path: 1} for working-tree changes. This is the read-only
" accessor used on the request path; it never runs git synchronously.
function! wplus#ai#project_context#vcs#changed_files(root) abort
    return get(get(s:cache, a:root, {}), 'files', {})
endfunction

" Refresh the change list from git status. Called from the background index
" timer, not from Ghost Text requests.
function! wplus#ai#project_context#vcs#refresh(root) abort
    if empty(a:root)
        return
    endif
    if has_key(s:cache, a:root) && (localtime() - s:cache[a:root].ts) < s:ttl
        return
    endif
    let l:files = {}
    if executable('git') && (isdirectory(a:root . '/.git') || filereadable(a:root . '/.git'))
        try
            let l:lines = systemlist(['git', '-C', a:root, 'status', '--porcelain'])
        catch
            let l:lines = []
        endtry
        if !v:shell_error
            for l:line in l:lines
                if strlen(l:line) < 4
                    continue
                endif
                let l:path = trim(strpart(l:line, 3))
                if stridx(l:path, ' -> ') >= 0
                    let l:path = substitute(l:path, '\m^.* -> ', '', '')
                endif
                let l:path = substitute(l:path, '\m^"\(.*\)"$', '\1', '')
                if empty(l:path) || l:path =~# '\m/$'
                    continue
                endif
                let l:files[l:path] = 1
            endfor
        endif
    endif
    let s:cache[a:root] = {'ts': localtime(), 'files': l:files}
    return l:files
endfunction
