" wplus/replace.vim — Project-wide search and replace with line diff preview

if exists('g:autoloaded_wplus_replace') | finish | endif
let g:autoloaded_wplus_replace = 1

let s:MAX_MATCHES = 500
let s:replace_buf = -1
let s:root = ''
let s:from = ''
let s:to = ''
let s:glob = ''
let s:matches = []

function! s:norm(path) abort
    let l:p = simplify(fnamemodify(a:path, ':p'))
    return l:p ==# '/' ? l:p : substitute(l:p, '\m/\+$', '', '')
endfunction

function! s:inside_root(path, root) abort
    if empty(a:path) || empty(a:root)
        return 0
    endif
    let l:r = resolve(s:norm(a:root))
    let l:p = resolve(s:norm(a:path))
    return strpart(l:p, 0, strlen(l:r) + 1) ==# l:r . '/'
endfunction

function! s:literal_replace(text, from, to) abort
    if empty(a:from)
        return a:text
    endif
    return substitute(a:text, '\V' . escape(a:from, '\'), escape(a:to, '\&~'), 'g')
endfunction

function! s:matches_glob(rel, glob) abort
    if empty(a:glob)
        return 1
    endif
    let l:name = fnamemodify(a:rel, ':t')
    for l:g in split(a:glob, '\m[, ]\+')
        if empty(l:g) | continue | endif
        let l:pat = exists('*glob2regpat') ? glob2regpat(l:g) : l:g
        if l:name =~# l:pat || a:rel =~# l:pat
            return 1
        endif
    endfor
    return 0
endfunction

function! s:exec_argv(argv) abort
    return systemlist(join(map(copy(a:argv), 'shellescape(v:val)'), ' '))
endfunction

function! s:run_search_cmd(root, from, glob) abort
    if executable('rg')
        let l:cmd = ['rg', '--vimgrep', '--fixed-strings', '--no-heading', '--color=never']
        if !empty(a:glob)
            for l:g in split(a:glob, '\m[, ]\+')
                if !empty(l:g)
                    call extend(l:cmd, ['-g', l:g])
                endif
            endfor
        endif
        call extend(l:cmd, ['--', a:from, a:root])
        return s:exec_argv(l:cmd)
    endif
    if executable('git') && !empty(wplus#util#find_git_root(a:root))
        let l:out = s:exec_argv(['git', '-C', a:root, 'grep', '-n', '--column', '-F', '--', a:from])
        if v:shell_error <= 1
            return l:out
        endif
    endif
    if executable('grep')
        return s:exec_argv(['grep', '-RInF', '--exclude-dir=.git', '--', a:from, a:root])
    endif
    return []
endfunction

function! s:cmp_match(a, b) abort
    if a:a.file !=# a:b.file
        return a:a.file <# a:b.file ? -1 : 1
    endif
    return a:a.lnum == a:b.lnum ? 0 : (a:a.lnum < a:b.lnum ? -1 : 1)
endfunction

function! wplus#replace#collect_matches(root, from, to, glob) abort
    if empty(a:root) || empty(a:from)
        return []
    endif
    let l:root = s:norm(a:root)
    let l:raw_lines = s:run_search_cmd(l:root, a:from, a:glob)
    let l:matches = []
    let l:seen = {}
    let l:prefix = l:root . '/'

    for l:raw in l:raw_lines
        let l:m = matchlist(l:raw, '\m^\(.\{-}\):\(\d\+\):\(\d\+\):\(.*\)$')
        if !empty(l:m)
            let [l:fpath, l:lnum, l:col, l:text] = [l:m[1], str2nr(l:m[2]), str2nr(l:m[3]), l:m[4]]
        else
            let l:m2 = matchlist(l:raw, '\m^\(.\{-}\):\(\d\+\):\(.*\)$')
            if empty(l:m2) | continue | endif
            let [l:fpath, l:lnum, l:col, l:text] = [l:m2[1], str2nr(l:m2[2]), 1, l:m2[3]]
        endif
        let l:rel = strpart(l:fpath, 0, strlen(l:prefix)) ==# l:prefix
            \ ? strpart(l:fpath, strlen(l:prefix))
            \ : substitute(l:fpath, '\m^\./', '', '')
        if !s:matches_glob(l:rel, a:glob)
            continue
        endif
        let l:full = l:root . '/' . l:rel
        if !s:inside_root(l:full, l:root)
            continue
        endif
        let l:key = l:full . ':' . l:lnum
        if has_key(l:seen, l:key)
            continue
        endif
        let l:seen[l:key] = 1
        call add(l:matches, {
            \ 'file': l:rel,
            \ 'path': l:full,
            \ 'lnum': l:lnum,
            \ 'col': l:col,
            \ 'line': l:text,
            \ 'after': s:literal_replace(l:text, a:from, a:to),
            \ 'included': 1,
            \ })
        if len(l:matches) >= s:MAX_MATCHES
            break
        endif
    endfor
    call sort(l:matches, function('s:cmp_match'))
    return l:matches
endfunction

function! s:item_index_at(lnum) abort
    if a:lnum <= 3
        return -1
    endif
    let l:idx = (a:lnum - 4) / 3
    return (l:idx >= 0 && l:idx < len(s:matches)) ? l:idx : -1
endfunction

function! s:render() abort
    if s:replace_buf <= 0 || !bufexists(s:replace_buf)
        return
    endif
    let l:checked = len(filter(copy(s:matches), 'v:val.included'))
    let l:glob_info = empty(s:glob) ? '' : '  glob=' . s:glob
    let l:lines = [
        \ printf('=== wplus Replace: "%s" -> "%s"%s (%d/%d selected) ===', s:from, s:to, l:glob_info, l:checked, len(s:matches)),
        \ 'Keys: <Space>/x=toggle  a=toggle-all  <CR>=jump  r=apply  e=re-search  q=close',
        \ repeat('─', 70),
        \ ]
    for l:m in s:matches
        let l:box = l:m.included ? '[x]' : '[ ]'
        call add(l:lines, printf('%s %s:%d', l:box, l:m.file, l:m.lnum))
        call add(l:lines, '  - ' . l:m.line)
        call add(l:lines, '  + ' . l:m.after)
    endfor
    if empty(s:matches)
        call add(l:lines, '  (no matches)')
    endif

    let l:winid = bufwinid(s:replace_buf)
    if l:winid != -1
        let l:cur = win_getid()
        call win_gotoid(l:winid)
        let l:pos = getpos('.')
        setlocal modifiable
        silent %delete _
        call setline(1, l:lines)
        setlocal nomodifiable
        call setpos('.', l:pos)
        if l:cur != l:winid && win_id2win(l:cur) > 0
            call win_gotoid(l:cur)
        endif
    else
        call setbufvar(s:replace_buf, '&modifiable', 1)
        call deletebufline(s:replace_buf, 1, '$')
        call setbufline(s:replace_buf, 1, l:lines)
        call setbufvar(s:replace_buf, '&modifiable', 0)
    endif
endfunction

function! s:init_buffer() abort
    setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted
    setlocal nomodifiable cursorline nowrap
    setlocal filetype=wplus-replace

    syntax clear
    syntax match WplusReplaceHeader /^===.*$/
    syntax match WplusReplaceOld /^  - .*$/
    syntax match WplusReplaceNew /^  + .*$/
    syntax match WplusReplaceItem /^\[[ x]\] .*$/
    highlight default link WplusReplaceHeader Title
    highlight default link WplusReplaceOld DiffDelete
    highlight default link WplusReplaceNew DiffAdd
    highlight default link WplusReplaceItem Directory

    nnoremap <buffer> <silent> <Space> :call <SID>toggle_current()<CR>
    nnoremap <buffer> <silent> x       :call <SID>toggle_current()<CR>
    nnoremap <buffer> <silent> a       :call <SID>toggle_all()<CR>
    nnoremap <buffer> <silent> <CR>    :call <SID>jump_current()<CR>
    nnoremap <buffer> <silent> r       :call wplus#replace#apply_selected()<CR>
    nnoremap <buffer> <silent> e       :call wplus#replace#open()<CR>
    nnoremap <buffer> <silent> /       :call wplus#replace#open()<CR>
    nnoremap <buffer> <silent> q       :close<CR>
endfunction

function! s:toggle_current() abort
    let l:idx = s:item_index_at(line('.'))
    if l:idx < 0 | return | endif
    let s:matches[l:idx].included = !s:matches[l:idx].included
    call s:render()
endfunction

function! s:toggle_all() abort
    let l:all_on = len(filter(copy(s:matches), 'v:val.included')) == len(s:matches)
    for l:m in s:matches
        let l:m.included = !l:all_on
    endfor
    call s:render()
endfunction

function! s:jump_current() abort
    let l:idx = s:item_index_at(line('.'))
    if l:idx < 0 | return | endif
    let l:m = s:matches[l:idx]
    if !s:inside_root(l:m.path, s:root) | return | endif
    call wplus#util#goto_edit_window()
    execute 'edit' fnameescape(l:m.path)
    call cursor(l:m.lnum, l:m.col)
endfunction

function! wplus#replace#open_with(root, from, to, glob) abort
    let s:root = s:norm(a:root)
    let s:from = a:from
    let s:to = a:to
    let s:glob = a:glob
    let s:matches = wplus#replace#collect_matches(s:root, s:from, s:to, s:glob)

    if s:replace_buf > 0 && bufexists(s:replace_buf) && bufwinid(s:replace_buf) != -1
        call win_gotoid(bufwinid(s:replace_buf))
    else
        botright 16new
        silent! file WplusReplace
        let s:replace_buf = bufnr('%')
    endif
    call s:init_buffer()
    call s:render()
endfunction

function! wplus#replace#open(...) abort
    let l:default_from = a:0 >= 1 && !empty(trim(a:1)) ? trim(a:1) : expand('<cword>')
    let l:from = input('Search (literal): ', l:default_from)
    if empty(l:from)
        return
    endif
    let l:to = input('Replace with: ', s:to)
    let l:glob = input('File glob (e.g. *.py, optional): ', s:glob)

    let l:root = wplus#root#find_root()
    if empty(l:root)
        let l:root = getcwd()
    endif
    call wplus#replace#open_with(l:root, l:from, l:to, trim(l:glob))
endfunction

function! s:write_hidden_buffer(buf, path) abort
    let l:lines = getbufline(a:buf, 1, '$')
    let l:ff = getbufvar(a:buf, '&fileformat', 'unix')
    let l:eol = getbufvar(a:buf, '&endofline', 1)
    if l:ff ==# 'dos'
        let l:lines = map(l:lines, 'v:val . "\r"')
        return writefile(l:lines, a:path, l:eol ? '' : 'b')
    elseif l:ff ==# 'mac'
        let l:content = join(l:lines, "\r") . (l:eol ? "\r" : '')
        return writefile([l:content], a:path, 'b')
    endif
    return writefile(l:lines, a:path, l:eol ? '' : 'b')
endfunction

function! wplus#replace#apply_selected(...) abort
    let l:skip_confirm = a:0 >= 1 ? a:1 : 0
    let l:selected = filter(copy(s:matches), 'v:val.included')
    if empty(l:selected)
        call wplus#util#warn_msg('replace', 'no matches selected')
        return 0
    endif
    if !l:skip_confirm
        if confirm(printf('Apply %d replacement(s)?', len(l:selected)), "&Yes\n&No", 2) != 1
            return 0
        endif
    endif

    let l:by_file = {}
    for l:m in l:selected
        if !s:inside_root(l:m.path, s:root)
            call wplus#util#warn_msg('replace', 'skipped outside-root path: ' . l:m.path)
            continue
        endif
        if !has_key(l:by_file, l:m.path)
            let l:by_file[l:m.path] = []
        endif
        call add(l:by_file[l:m.path], l:m)
    endfor

    let l:applied = 0
    for [l:path, l:items] in items(l:by_file)
        let l:buf = bufnr(l:path)
        if l:buf > 0 && bufloaded(l:buf)
            if !getbufvar(l:buf, '&modifiable', 0)
                call wplus#util#warn_msg('replace', 'skipped nomodifiable buffer: ' . l:path)
                continue
            endif
            for l:m in l:items
                call setbufline(l:buf, l:m.lnum, l:m.after)
                let l:applied += 1
            endfor
            let l:win = bufwinid(l:buf)
            if l:win != -1 && getbufvar(l:buf, '&buftype') ==# ''
                let l:cur = win_getid()
                call win_gotoid(l:win)
                silent! update
                if win_id2win(l:cur) > 0 | call win_gotoid(l:cur) | endif
            elseif s:write_hidden_buffer(l:buf, l:path) == 0
                call setbufvar(l:buf, '&modified', 0)
            else
                call wplus#util#warn_msg('replace', 'failed to write hidden buffer: ' . l:path)
            endif
        elseif filereadable(l:path)
            let l:lines = readfile(l:path)
            for l:m in l:items
                if l:m.lnum >= 1 && l:m.lnum <= len(l:lines)
                    let l:lines[l:m.lnum - 1] = l:m.after
                    let l:applied += 1
                endif
            endfor
            call writefile(l:lines, l:path)
        endif
    endfor

    let s:matches = wplus#replace#collect_matches(s:root, s:from, s:to, s:glob)
    call s:render()
    call wplus#util#info_msg('replace', printf('applied %d replacement(s)', l:applied))
    return l:applied
endfunction

function! wplus#replace#setup() abort
    command! -nargs=* WgrepReplace call wplus#replace#open(<q-args>)
    nnoremap <silent> <leader>xR :WgrepReplace<CR>
endfunction

function! wplus#replace#_test_toggle_index(idx) abort
    if a:idx >= 0 && a:idx < len(s:matches)
        let s:matches[a:idx].included = !s:matches[a:idx].included
        call s:render()
    endif
endfunction

function! wplus#replace#_test_set_matches(root, from, to, matches) abort
    let s:root = s:norm(a:root)
    let s:from = a:from
    let s:to = a:to
    let s:matches = copy(a:matches)
    call s:render()
endfunction
