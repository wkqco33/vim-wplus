" wplus/gitgutter.vim — sign-column git diff markers (replaces vim-gitgutter)
" Uses job_start() for async git diff; sign_place() to mark changes.

if exists('g:autoloaded_wplus_gitgutter') | finish | endif
let g:autoloaded_wplus_gitgutter = 1

let g:wplus_gitgutter_sign_add    = get(g:, 'wplus_gitgutter_sign_add',    '┃')
let g:wplus_gitgutter_sign_change = get(g:, 'wplus_gitgutter_sign_change', '┃')
let g:wplus_gitgutter_sign_delete = get(g:, 'wplus_gitgutter_sign_delete', '▁')

let s:sign_group = 'wplus_gitgutter'
let s:pending    = {}   " bufnr → job handle

" ── sign definitions ──────────────────────────────────────────────────────

function! s:define_signs() abort
    call sign_define('WplusGGAdd',    {'text': g:wplus_gitgutter_sign_add,    'texthl': 'WplusGGAdd'})
    call sign_define('WplusGGChange', {'text': g:wplus_gitgutter_sign_change, 'texthl': 'WplusGGChange'})
    call sign_define('WplusGGDelete', {'text': g:wplus_gitgutter_sign_delete, 'texthl': 'WplusGGDelete'})
endfunction


" ── unified-diff parser → list of {lnum, type} ────────────────────────────

function! s:parse_diff(lines) abort
    let hunks = []
    let new_lnum = 0
    " Only interpret +/-/context lines once we are inside a hunk. The diff
    " file headers ("--- a/x", "+++ b/x") also start with '-'/'+' and would
    " otherwise be misread as content lines.
    let in_hunk = 0
    for line in a:lines
        if line =~# '\m^@@'
            let in_hunk = 1
            " @@ -old_start[,old_count] +new_start[,new_count] @@
            let m = matchlist(line, '\m^@@ -\d\+\%(,\d\+\)\? +\(\d\+\)\%(,\(\d\+\)\)\? @@')
            if !empty(m)
                let new_lnum = str2nr(m[1])
            endif
        elseif in_hunk && line[0] ==# '+'
            call add(hunks, {'lnum': new_lnum, 'type': 'WplusGGAdd'})
            let new_lnum += 1
        elseif in_hunk && line[0] ==# '-'
            " deleted lines don't advance new file lnum; anchor line-1 deletions at line 1
            let l:del_lnum = max([new_lnum, 1])
            if empty(hunks) || hunks[-1].lnum != l:del_lnum || hunks[-1].type !=# 'WplusGGDelete'
                call add(hunks, {'lnum': l:del_lnum, 'type': 'WplusGGDelete'})
            endif
        elseif in_hunk && line[0] ==# ' '
            let new_lnum += 1
        endif
    endfor
    " Merge adjacent adds that also had a delete → change
    let result = []
    let i = 0
    while i < len(hunks)
        let h = hunks[i]
        if h.type ==# 'WplusGGDelete' && i + 1 < len(hunks) && hunks[i + 1].type ==# 'WplusGGAdd' && hunks[i + 1].lnum == h.lnum
            call add(result, {'lnum': h.lnum, 'type': 'WplusGGChange'})
            let i += 2
            continue
        endif
        call add(result, h)
        let i += 1
    endwhile
    return result
endfunction

" ── unified-diff hunk parser → list of {new_start, new_count, lines} ─────

function! s:parse_hunks(lines) abort
    let l:hunks = []
    let l:current = {}
    for l:line in a:lines
        if l:line =~# '\m^@@'
            if !empty(l:current)
                call add(l:hunks, l:current)
            endif
            let l:m = matchlist(l:line, '\m^@@ -\d\+\%(,\d\+\)\? +\(\d\+\)\%(,\(\d\+\)\)\? @@')
            if !empty(l:m)
                let l:current = {
                    \ 'new_start': str2nr(l:m[1]),
                    \ 'new_count': empty(l:m[2]) ? 1 : str2nr(l:m[2]),
                    \ 'lines': [l:line],
                    \ }
            else
                let l:current = {}
            endif
        elseif !empty(l:current)
            call add(l:current.lines, l:line)
        endif
    endfor
    if !empty(l:current)
        call add(l:hunks, l:current)
    endif
    return l:hunks
endfunction

" ── async refresh ─────────────────────────────────────────────────────────

function! wplus#gitgutter#_test_parse_diff(lines) abort
    return s:parse_diff(a:lines)
endfunction

function! wplus#gitgutter#_test_parse_hunks(lines) abort
    return s:parse_hunks(a:lines)
endfunction

function! s:clear_diff(bufnr) abort
    call sign_unplace(s:sign_group, {'buffer': a:bufnr})
    call setbufvar(a:bufnr, 'wplus_gitgutter_hunks', [])
    call setbufvar(a:bufnr, 'wplus_gitgutter_diff_header', [])
endfunction

function! wplus#gitgutter#refresh(bufnr) abort
    let bufnr = a:bufnr == 0 ? bufnr('%') : a:bufnr
    if !bufloaded(bufnr) || getbufvar(bufnr, '&buftype', '') !=# '' | return | endif
    if has_key(s:pending, bufnr)
        call job_stop(remove(s:pending, bufnr))
    endif
    let file = bufname(bufnr)
    let l:too_large = get(g:, 'wplus_gitgutter_disable_on_large_files', 1)
        \ && getfsize(file) > get(g:, 'wplus_gitgutter_file_size_limit', 500000)
    if empty(file) || !filereadable(file) || l:too_large
        call s:clear_diff(bufnr)
        return
    endif
    let root = wplus#util#find_git_root(fnamemodify(file, ':p:h'))
    if empty(root)
        call s:clear_diff(bufnr)
        call setbufvar(bufnr, 'wplus_git_branch', '')
        return
    endif
    let relfile = wplus#util#relpath(root, fnamemodify(file, ':p'))

    let lines  = []
    let job = job_start(['git', '-C', root, 'diff', '--unified=0', 'HEAD', '--', relfile], {
        \ 'out_cb':  {_, l -> add(lines, l)},
        \ 'close_cb': function('s:on_diff_complete', [bufnr, lines]),
        \ 'err_cb':  {_ch, _msg -> 0},
        \ })

    let s:pending[bufnr] = job
    " Also capture branch name while we're here
    call s:update_branch(bufnr, root)
endfunction

function! s:on_diff_complete(bufnr, lines, channel) abort
    let l:job = get(s:pending, a:bufnr, v:null)
    if l:job is v:null || job_getchannel(l:job) isnot a:channel
        return
    endif
    call remove(s:pending, a:bufnr)
    if !bufloaded(a:bufnr) | return | endif
    " Clear old signs
    silent! call sign_unplace(s:sign_group, {'buffer': a:bufnr})
    let hunks = s:parse_diff(a:lines)
    let info = getbufinfo(a:bufnr)
    if empty(info) | return | endif
    let buflen = info[0].linecount
    
    " Batch sign placement for better performance
    let l:signs = []
    let id = 1000
    for h in hunks
        if h.lnum >= 1 && h.lnum <= buflen
            call add(l:signs, {'id': id, 'group': s:sign_group, 'name': h.type, 'buffer': a:bufnr, 'lnum': h.lnum})
            let id += 1
        endif
    endfor
    if !empty(l:signs)
        call sign_placelist(l:signs)
    endif
    
    " Store hunk data for navigation/preview/staging
    call setbufvar(a:bufnr, 'wplus_gitgutter_hunks', s:parse_hunks(a:lines))
    " Store file header lines (before first @@) for patch construction
    call setbufvar(a:bufnr, 'wplus_gitgutter_diff_header', s:diff_header(a:lines))
    " Trigger statusline refresh for diagnostic counts
    if exists('#User#WplusGitGutterUpdate')
        doautocmd User WplusGitGutterUpdate
    endif
endfunction

function! s:update_branch(bufnr, root) abort
    let l:bkey = 'branch_' . a:bufnr
    if has_key(s:pending, l:bkey)
        silent! call job_stop(remove(s:pending, l:bkey))
    endif
    let lines = []
    let job = job_start(['git', '-C', a:root, 'rev-parse', '--abbrev-ref', 'HEAD'], {
        \ 'out_cb':  {_, l -> add(lines, l)},
        \ 'close_cb': {ch -> s:set_branch(a:bufnr, lines, ch)},
        \ 'err_cb':  {_ch, _msg -> 0},
        \ })
    if job isnot v:null
        let s:pending[l:bkey] = job
    endif
endfunction

function! s:set_branch(bufnr, lines, ch) abort
    let l:bkey = 'branch_' . a:bufnr
    let l:job = get(s:pending, l:bkey, v:null)
    if l:job is v:null || job_getchannel(l:job) isnot a:ch
        return
    endif
    call remove(s:pending, l:bkey)
    if bufloaded(a:bufnr) && !empty(a:lines)
        call setbufvar(a:bufnr, 'wplus_git_branch', trim(a:lines[0]))
        " nudge statusline redraw
        redrawstatus
    endif
endfunction

" ── hunk helpers ──────────────────────────────────────────────────────────

function! s:diff_header(lines) abort
    let l:header = []
    for l:line in a:lines
        if l:line =~# '\m^@@' | break | endif
        call add(l:header, l:line)
    endfor
    return l:header
endfunction

function! s:find_hunk_at(lnum, ...) abort
    let l:hunks = a:0 ? a:1 : get(b:, 'wplus_gitgutter_hunks', [])
    for l:h in l:hunks
        let l:start = max([l:h.new_start, 1])
        let l:end = l:start + max([l:h.new_count - 1, 0])
        if a:lnum >= l:start && a:lnum <= l:end
            return l:h
        endif
    endfor
    return {}
endfunction

function! wplus#gitgutter#next_hunk() abort
    let l:hunks = getbufvar(bufnr('%'), 'wplus_gitgutter_hunks', [])
    let l:lnum = line('.')
    for l:h in l:hunks
        if l:h.new_start > l:lnum
            execute l:h.new_start
            return
        endif
    endfor
    call wplus#util#warn_msg('gitgutter', 'No more hunks')
endfunction

function! wplus#gitgutter#prev_hunk() abort
    let l:hunks = getbufvar(bufnr('%'), 'wplus_gitgutter_hunks', [])
    let l:lnum = line('.')
    let l:found = {}
    for l:h in l:hunks
        if l:h.new_start < l:lnum
            let l:found = l:h
        endif
    endfor
    if !empty(l:found)
        execute l:found.new_start
    else
        call wplus#util#warn_msg('gitgutter', 'No previous hunks')
    endif
endfunction

function! wplus#gitgutter#preview_hunk() abort
    let l:h = s:find_hunk_at(line('.'))
    if empty(l:h)
        call wplus#util#warn_msg('gitgutter', 'No hunk at cursor')
        return
    endif
    call popup_atcursor(l:h.lines, {
        \ 'title': ' Hunk Preview ',
        \ 'padding': [0,1,0,1],
        \ 'border': [1,1,1,1],
        \ 'moved': 'any',
        \ 'highlight': 'Normal',
        \ 'borderhighlight': ['Special'],
        \ 'maxwidth': float2nr(&columns * 0.7),
        \ 'maxheight': 20,
        \ })
endfunction

" Apply only the displayed change that still matches the index-to-disk diff.
function! s:apply_hunk(mode) abort
    let l:reverting = a:mode ==# 'revert'
    let l:label = l:reverting ? 'Revert' : 'Stage'

    let l:bufnr = bufnr('%')
    let l:h = s:find_hunk_at(line('.'))
    if empty(l:h)
        call wplus#util#warn_msg('gitgutter', 'No hunk at cursor')
        return
    endif
    let l:file = fnamemodify(bufname(l:bufnr), ':p')
    let l:root = wplus#util#find_git_root(fnamemodify(l:file, ':h'))
    if empty(l:root)
        call wplus#util#error_msg('gitgutter', 'Not in a git repository')
        return
    endif
    if &modified
        call wplus#util#error_msg('gitgutter', 'Buffer has unsaved changes — write or undo them before applying a hunk')
        return
    endif
    let l:relfile = wplus#util#relpath(l:root, l:file)
    let l:git = 'git --literal-pathspecs -C ' . shellescape(l:root)
    let l:diff = systemlist(l:git . ' diff --no-color --no-ext-diff --no-textconv --unified=0 -- ' . shellescape(l:relfile))
    if v:shell_error != 0
        call wplus#util#error_msg('gitgutter', 'Could not read unstaged changes: ' . join(l:diff, ' '))
        return
    endif
    let l:fresh = s:find_hunk_at(line('.'), s:parse_hunks(l:diff))
    if empty(l:fresh) || l:fresh.new_start != l:h.new_start || l:fresh.new_count != l:h.new_count
        \ || l:fresh.lines[1:] !=# l:h.lines[1:]
        call wplus#util#warn_msg('gitgutter', 'Hunk changed or already staged — check the current diff')
        call wplus#gitgutter#refresh(l:bufnr)
        return
    endif
    let l:flag = l:reverting ? '--reverse' : '--cached'
    let l:permissions = l:reverting && getftype(l:file) ==# 'file' ? getfperm(l:file) : ''
    let l:header = filter(s:diff_header(l:diff), 'v:val !~# ''\m^\%(old\|new\) mode 100\%(644\|755\)$''')
    let l:patch = l:header + l:fresh.lines + ['']
    let l:out = system(l:git . ' apply --unidiff-zero ' . l:flag . ' -', l:patch)

    if v:shell_error != 0
        call wplus#util#error_msg('gitgutter', l:label . ' failed: ' . trim(l:out))
        return
    endif

    if l:reverting
        if !empty(l:permissions) && getftype(l:file) ==# 'file' && getfperm(l:file) !=# l:permissions
            if !setfperm(l:file, l:permissions)
                call wplus#util#warn_msg('gitgutter', 'Could not restore file permissions after reverting the hunk')
            endif
        endif
        " Safe now: the buffer is unmodified, so this only picks up git's change.
        silent execute 'edit!'
    endif
    call wplus#util#info_msg('gitgutter', 'Hunk ' . (l:reverting ? 'reverted' : 'staged'))
    call wplus#gitgutter#refresh(l:bufnr)
endfunction

function! wplus#gitgutter#stage_hunk() abort
    call s:apply_hunk('stage')
endfunction

function! wplus#gitgutter#revert_hunk() abort
    call s:apply_hunk('revert')
endfunction

" ── setup ─────────────────────────────────────────────────────────────────

function! wplus#gitgutter#setup() abort
    call s:define_signs()

    augroup wplus_gitgutter
        autocmd!
        autocmd BufFilePost * call <SID>clear_diff(str2nr(expand('<abuf>')))
        autocmd BufReadPost,BufWritePost,BufFilePost,InsertLeave *
            \ call wplus#gitgutter#refresh(bufnr('%'))
        autocmd BufDelete * call s:on_buf_delete()
        autocmd VimLeavePre * call s:cleanup_jobs()
    augroup END

    command! WplusGitStageHunk call wplus#gitgutter#stage_hunk()
    command! WplusGitRevertHunk call wplus#gitgutter#revert_hunk()

    nnoremap <silent> ]h :call wplus#gitgutter#next_hunk()<CR>
    nnoremap <silent> [h :call wplus#gitgutter#prev_hunk()<CR>
    nnoremap <silent> <leader>hp :call wplus#gitgutter#preview_hunk()<CR>
    nnoremap <silent> <leader>hs :call wplus#gitgutter#stage_hunk()<CR>
    nnoremap <silent> <leader>hr :call wplus#gitgutter#revert_hunk()<CR>
endfunction

function! s:on_buf_delete() abort
    let l:bufnr = str2nr(expand('<abuf>'))
    for l:k in [l:bufnr, 'branch_' . l:bufnr]
        if has_key(s:pending, l:k)
            let l:job = remove(s:pending, l:k)
            try
                call job_stop(l:job)
            catch
                call wplus#log#log('debug', 'gitgutter', 'job_stop failed: ' . v:exception)
            endtry
        endif
    endfor
endfunction

function! s:cleanup_jobs() abort
    let l:jobs = values(s:pending)
    let s:pending = {}
    for l:job in l:jobs
        try
            call job_stop(l:job)
        catch
            call wplus#log#log('debug', 'gitgutter', 'cleanup job_stop failed: ' . v:exception)
        endtry
    endfor
endfunction
