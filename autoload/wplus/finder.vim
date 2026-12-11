" wplus/finder.vim — Minimal fuzzy finder using Vim 9 popup and matchfuzzy()

if exists('g:autoloaded_wplus_finder') | finish | endif
let g:autoloaded_wplus_finder = 1

let g:wplus_finder_width_ratio  = get(g:, 'wplus_finder_width_ratio',  0.7)
let g:wplus_finder_height_ratio = get(g:, 'wplus_finder_height_ratio', 0.4)
let g:wplus_finder_fuzzy_limit  = get(g:, 'wplus_finder_fuzzy_limit', 10000)
let g:wplus_finder_preview      = get(g:, 'wplus_finder_preview', 1)

let s:prompt = '> '
let s:file_request = {}
let s:file_job = v:null
let s:ext_syntax = {
    \ 'c': 'c', 'h': 'c', 'cpp': 'cpp', 'cc': 'cpp', 'hpp': 'cpp',
    \ 'py': 'python', 'go': 'go', 'rs': 'rust', 'js': 'javascript',
    \ 'ts': 'typescript', 'vim': 'vim', 'lua': 'lua', 'sh': 'sh',
    \ 'bash': 'sh', 'zsh': 'zsh', 'md': 'markdown', 'json': 'json',
    \ 'yaml': 'yaml', 'yml': 'yaml', 'dart': 'dart', 'html': 'html',
    \ 'css': 'css', 'toml': 'toml',
    \ }

let s:state = {
    \ 'winid': -1,
    \ 'bufnr': -1,
    \ 'preview_winid': -1,
    \ 'preview_on': 0,
    \ 'items': [],
    \ 'filtered': [],
    \ 'query': '',
    \ 'callback': '',
    \ 'opts': {},
    \ 'selected': 0,
    \ 'width': 0,
    \ 'prev_width': 0,
    \ 'height': 0,
    \ 'prev_line': 1,
    \ 'prev_col': 1,
    \ }

function! s:item_text(item) abort
    return type(a:item) == v:t_dict ? get(a:item, 'text', '') : a:item
endfunction

function! s:can_preview() abort
    return get(s:state.opts, 'preview', g:wplus_finder_preview)
                \ && &columns >= 90 && has('popupwin')
endfunction

function! s:compute_layout(with_preview) abort
    let l:max_w = max([20, &columns - 4])
    let l:max_h = max([6, &lines - 4])
    if a:with_preview
        let l:total_w = min([max([80, float2nr(&columns * 0.85)]), l:max_w])
        let l:height = min([max([12, float2nr(&lines * 0.65)]), l:max_h])
        let l:list_w = max([28, float2nr(l:total_w * 0.45)])
        let l:prev_w = max([24, l:total_w - l:list_w - 4])
        let l:start_line = max([1, (&lines - l:height) / 2])
        let l:start_col = max([1, (&columns - (l:list_w + l:prev_w + 4)) / 2])
        return {
            \ 'line': l:start_line,
            \ 'list_col': l:start_col,
            \ 'list_w': l:list_w,
            \ 'prev_col': l:start_col + l:list_w + 4,
            \ 'prev_w': l:prev_w,
            \ 'height': l:height,
            \ }
    endif
    let l:width = min([max([20, float2nr(&columns * g:wplus_finder_width_ratio)]), l:max_w])
    let l:height = min([max([6, float2nr(&lines * g:wplus_finder_height_ratio)]), l:max_h])
    return {
        \ 'line': max([1, (&lines - l:height) / 2]),
        \ 'list_col': max([1, (&columns - l:width) / 2]),
        \ 'list_w': l:width,
        \ 'prev_col': 1,
        \ 'prev_w': 0,
        \ 'height': l:height,
        \ }
endfunction

function! s:close_popups() abort
    if s:state.preview_winid != -1 && !empty(popup_getpos(s:state.preview_winid))
        silent! call popup_close(s:state.preview_winid)
    endif
    if s:state.winid != -1 && !empty(popup_getpos(s:state.winid))
        silent! call popup_close(s:state.winid)
    endif
endfunction

function! wplus#finder#open(items, callback, title, ...) abort
    call s:close_popups()
    call s:cleanup_state()

    let s:state.opts = a:0 >= 1 && type(a:1) == v:t_dict ? copy(a:1) : {}
    let s:state.items = a:items
    let s:state.filtered = copy(a:items)
    let s:state.query = ''
    let s:state.callback = a:callback
    let s:state.selected = 0

    let l:preview_on = s:can_preview() ? 1 : 0
    let l:lay = s:compute_layout(l:preview_on)
    let s:state.preview_on = l:preview_on
    let s:state.width = l:lay.list_w
    let s:state.prev_width = l:lay.prev_w
    let s:state.height = l:lay.height
    let s:state.prev_line = l:lay.line
    let s:state.prev_col = l:lay.prev_col

    let s:state.winid = popup_create([], {
        \ 'title': ' ' . a:title . (l:preview_on ? ' (C-o preview, C-d/u scroll) ' : ' '),
        \ 'line': l:lay.line,
        \ 'col': l:lay.list_col,
        \ 'minwidth': l:lay.list_w,
        \ 'maxwidth': l:lay.list_w,
        \ 'minheight': l:lay.height,
        \ 'maxheight': l:lay.height,
        \ 'border': [1,1,1,1],
        \ 'padding': [0,1,0,1],
        \ 'filter': 'wplus#finder#filter',
        \ 'mapping': 0,
        \ 'cursorline': 1,
        \ })
    let s:state.bufnr = winbufnr(s:state.winid)
    call win_execute(s:state.winid, 'syntax match Title /^' . s:prompt . '.*/')
    if l:preview_on
        call s:open_preview_popup()
    endif
    call s:update_display()
endfunction

function! s:open_preview_popup() abort
    if s:state.preview_winid != -1 && !empty(popup_getpos(s:state.preview_winid))
        return
    endif
    let s:state.preview_winid = popup_create([], {
        \ 'title': ' Preview ',
        \ 'line': s:state.prev_line,
        \ 'col': s:state.prev_col,
        \ 'minwidth': s:state.prev_width,
        \ 'maxwidth': s:state.prev_width,
        \ 'minheight': s:state.height,
        \ 'maxheight': s:state.height,
        \ 'border': [1,1,1,1],
        \ 'padding': [0,1,0,1],
        \ 'cursorline': 1,
        \ 'wrap': 0,
        \ })
endfunction

function! s:toggle_preview() abort
    if s:state.winid == -1 || empty(popup_getpos(s:state.winid))
        return
    endif
    if s:state.preview_winid != -1
        if !empty(popup_getpos(s:state.preview_winid))
            silent! call popup_close(s:state.preview_winid)
        endif
        let s:state.preview_winid = -1
        let s:state.preview_on = 0
        let l:lay = s:compute_layout(0)
        let s:state.width = l:lay.list_w
        let s:state.height = l:lay.height
        call popup_setoptions(s:state.winid, {
            \ 'line': l:lay.line, 'col': l:lay.list_col,
            \ 'minwidth': l:lay.list_w, 'maxwidth': l:lay.list_w,
            \ 'minheight': l:lay.height, 'maxheight': l:lay.height,
            \ })
    elseif &columns >= 90
        let l:lay = s:compute_layout(1)
        let s:state.preview_on = 1
        let s:state.width = l:lay.list_w
        let s:state.prev_width = l:lay.prev_w
        let s:state.height = l:lay.height
        let s:state.prev_line = l:lay.line
        let s:state.prev_col = l:lay.prev_col
        call popup_setoptions(s:state.winid, {
            \ 'line': l:lay.line, 'col': l:lay.list_col,
            \ 'minwidth': l:lay.list_w, 'maxwidth': l:lay.list_w,
            \ 'minheight': l:lay.height, 'maxheight': l:lay.height,
            \ })
        call s:open_preview_popup()
        call s:update_preview()
    endif
endfunction

function! wplus#finder#filter(winid, key) abort
    if s:state.winid == -1 || (a:winid != 0 && a:winid != s:state.winid)
        return 0
    endif
    if a:key ==# "\<Esc>" || a:key ==# "\<C-c>"
        call s:close_popups()
        call s:cleanup_state()
        return 1
    elseif a:key ==# "\<C-o>"
        call s:toggle_preview()
        call s:update_display()
        return 1
    elseif a:key ==# "\<C-d>"
        call s:scroll_preview(1)
        return 1
    elseif a:key ==# "\<C-u>"
        call s:scroll_preview(-1)
        return 1
    elseif a:key ==# "\<CR>" || a:key ==# "\<C-v>" || a:key ==# "\<C-s>" || a:key ==# "\<C-t>"
        let l:res = get(s:state.filtered, s:state.selected, '')
        let l:Callback = s:state.callback
        call s:close_popups()
        call s:cleanup_state()
        if !empty(l:res)
            if type(l:Callback) == v:t_func
                call call(l:Callback, [l:res])
            else
                let l:path = type(l:res) == v:t_dict ? get(l:res, 'file', '') : l:res
                if !empty(l:path)
                    if a:key ==# "\<C-v>"
                        let l:cmd = 'vsplit'
                    elseif a:key ==# "\<C-s>"
                        let l:cmd = 'split'
                    elseif a:key ==# "\<C-t>"
                        let l:cmd = 'tabedit'
                    else
                        let l:cmd = l:Callback
                    endif
                    if l:cmd !=# 'tabedit'
                        call wplus#util#goto_edit_window()
                    endif
                    execute l:cmd . ' ' . fnameescape(l:path)
                    if type(l:res) == v:t_dict && get(l:res, 'lnum', 0) > 0
                        call cursor(l:res.lnum, max([1, get(l:res, 'col', 1)]))
                        normal! zz
                    endif
                endif
            endif
        endif
        return 1
    elseif a:key ==# "\<C-n>" || a:key ==# "\<Down>" || a:key ==# "\<C-j>"
        let s:state.selected = max([0, min([s:state.selected + 1, len(s:state.filtered) - 1])])
    elseif a:key ==# "\<C-p>" || a:key ==# "\<Up>" || a:key ==# "\<C-k>"
        let s:state.selected = max([s:state.selected - 1, 0])
    elseif a:key ==# "\<BS>" || a:key ==# "\<C-h>"
        if !empty(s:state.query)
            let s:state.query = strcharpart(s:state.query, 0, strchars(s:state.query) - 1)
            call s:filter_items()
        else
            return 1
        endif
    elseif strchars(a:key) == 1 && char2nr(a:key) >= 32
        let s:state.query .= a:key
        call s:filter_items()
    else
        return 1
    endif

    call s:update_display()
    return 1
endfunction

function! s:filter_items() abort
    if empty(s:state.query)
        let s:state.filtered = copy(s:state.items)
    elseif !empty(s:state.items) && type(s:state.items[0]) == v:t_dict
        let s:state.filtered = matchfuzzy(s:state.items, s:state.query,
            \ {'key': 'text', 'limit': g:wplus_finder_fuzzy_limit})
    else
        " Use matchfuzzy with limit for large result sets
        let s:state.filtered = matchfuzzy(s:state.items, s:state.query, {'limit': g:wplus_finder_fuzzy_limit})
    endif
    let s:state.selected = 0
endfunction

function! s:get_visible_items() abort
    let l:max_items = max([s:state.height - 2, 1])
    let l:count = len(s:state.filtered)
    if l:count <= l:max_items
        return {'items': copy(s:state.filtered), 'offset': 0}
    endif

    let l:offset = min([
        \ max([s:state.selected - float2nr(l:max_items / 2), 0]),
        \ l:count - l:max_items,
        \ ])
    return {'items': s:state.filtered[l:offset : l:offset + l:max_items - 1], 'offset': l:offset}
endfunction

function! s:resolve_preview_target(item) abort
    if empty(a:item) | return {} | endif
    let l:Resolve = get(s:state.opts, 'resolve', '')
    if type(l:Resolve) == v:t_func
        return call(l:Resolve, [a:item])
    endif
    if type(a:item) == v:t_dict && has_key(a:item, 'file')
        return {'file': a:item.file, 'lnum': get(a:item, 'lnum', 1)}
    endif
    if type(a:item) == v:t_string && filereadable(a:item)
        return {'file': a:item, 'lnum': 1}
    endif
    return {}
endfunction

function! s:detect_preview_syntax(path) abort
    let l:buf = bufnr(a:path)
    if l:buf != -1
        let l:syn = getbufvar(l:buf, '&syntax', '')
        if !empty(l:syn) | return l:syn | endif
    endif
    let l:ext = tolower(fnamemodify(a:path, ':e'))
    return get(s:ext_syntax, l:ext, '')
endfunction

function! s:scroll_preview(dir) abort
    if s:state.preview_winid == -1 || empty(popup_getpos(s:state.preview_winid))
        return
    endif
    let l:cmd = a:dir > 0 ? "normal! \<C-d>" : "normal! \<C-u>"
    silent! call win_execute(s:state.preview_winid, l:cmd)
endfunction

function! s:update_preview() abort
    if s:state.preview_winid == -1 || empty(popup_getpos(s:state.preview_winid))
        return
    endif
    let l:item = get(s:state.filtered, s:state.selected, '')
    let l:target = s:resolve_preview_target(l:item)
    let l:file = get(l:target, 'file', '')
    let l:lnum = max([1, get(l:target, 'lnum', 1)])

    call win_execute(s:state.preview_winid, 'call clearmatches()')
    if empty(l:file) || !filereadable(l:file)
        call popup_setoptions(s:state.preview_winid, {'title': ' Preview '})
        call popup_settext(s:state.preview_winid, ['  (No preview available)'])
        return
    endif
    if getfsize(l:file) > 524288
        call popup_setoptions(s:state.preview_winid, {'title': ' ' . fnamemodify(l:file, ':t') . ' '})
        call popup_settext(s:state.preview_winid, ['  (File too large for preview)'])
        return
    endif

    let l:start = max([1, l:lnum - 40])
    let l:end = l:start + 199
    try
        let l:lines = readfile(l:file, '', l:end)
    catch
        call popup_settext(s:state.preview_winid, ['  (Unreadable file)'])
        return
    endtry
    let l:slice = l:lines[l:start - 1 :]
    " readfile() in text mode converts NUL bytes inside a line into "\n"
    if !empty(filter(copy(l:slice[:10]), 'stridx(v:val, "\n") >= 0'))
        call popup_settext(s:state.preview_winid, ['  (Binary file)'])
        return
    endif
    if empty(l:slice)
        let l:slice = ['  (Empty file)']
    endif

    call popup_setoptions(s:state.preview_winid, {'title': ' ' . fnamemodify(l:file, ':t') . ' '})
    call popup_settext(s:state.preview_winid, l:slice)
    let l:syn = s:detect_preview_syntax(l:file)
    if !empty(l:syn)
        silent! call win_execute(s:state.preview_winid, 'setlocal syntax=' . l:syn)
    else
        silent! call win_execute(s:state.preview_winid, 'setlocal syntax=OFF')
    endif
    let l:rel = max([1, min([l:lnum - l:start + 1, len(l:slice)])])
    call win_execute(s:state.preview_winid, 'call cursor(' . l:rel . ', 1) | normal! zz')
    if get(l:target, 'lnum', 0) > 1 || (type(l:item) == v:t_dict && get(l:item, 'lnum', 0) > 0)
        silent! call win_execute(s:state.preview_winid, 'call matchaddpos("Search", [' . l:rel . '])')
    endif
endfunction

function! s:update_display() abort
    if s:state.winid == -1 || empty(popup_getpos(s:state.winid))
        return
    endif
    let l:visible = s:get_visible_items()
    let l:display = [s:prompt . s:state.query, repeat('─', max([s:state.width - 2, 1]))]
    call extend(l:display, map(copy(l:visible.items), 's:item_text(v:val)'))
    call popup_settext(s:state.winid, l:display)
    let l:cursor = len(l:visible.items) > 0 ? (s:state.selected - l:visible.offset + 3) : 1
    call win_execute(s:state.winid, 'execute ' . l:cursor)
    if s:state.preview_winid != -1
        call s:update_preview()
    endif
    redraw
endfunction

function! s:cleanup_state() abort
    " Clear state to free memory
    let s:state.items = []
    let s:state.filtered = []
    let s:state.query = ''
    let s:state.callback = ''
    let s:state.opts = {}
    let s:state.selected = 0
    let s:state.winid = -1
    let s:state.bufnr = -1
    let s:state.preview_winid = -1
    let s:state.preview_on = 0
    let s:state.prev_width = 0
endfunction

" ── Sources ────────────────────────────────────────────────────────────────

function! s:on_file_job_output(request, channel, lines) abort
    if a:request isnot s:file_request
        return
    endif
    let l:limit = 50000
    if len(a:request.items) >= l:limit
        return
    endif
    if type(a:lines) == v:t_list
        let l:rem = l:limit - len(a:request.items)
        call extend(a:request.items, a:lines[: l:rem - 1])
    else
        call add(a:request.items, a:lines)
    endif
    if len(a:request.items) >= l:limit && type(s:file_job) == v:t_job && job_status(s:file_job) ==# 'run'
        silent! call job_stop(s:file_job)
    endif
endfunction

function! s:finish_file_request(request) abort
    " Exit may arrive before the channel has delivered all output.
    if a:request isnot s:file_request || !a:request.closed || a:request.status is v:null
        return
    endif
    let s:file_request = {}
    let s:file_job = v:null
    if a:request.status != 0
        call wplus#util#warn_msg('finder', 'file search failed (exit ' . a:request.status . ')')
        return
    endif
    call wplus#finder#open(filter(a:request.items, '!empty(v:val)'), 'edit', 'Find Files')
endfunction

function! s:on_file_job_close(request, channel) abort
    let a:request.closed = 1
    call s:finish_file_request(a:request)
endfunction

function! s:on_file_job_exit(request, job, status) abort
    let a:request.status = a:status
    call s:finish_file_request(a:request)
endfunction

function! wplus#finder#files() abort
    let l:previous = s:file_job
    let s:file_request = {}
    let s:file_job = v:null
    if type(l:previous) == v:t_job && job_status(l:previous) ==# 'run'
        call job_stop(l:previous)
    endif
    if executable('rg')
        let l:cmd = ['rg', '--files']
    elseif executable('git')
        let l:cmd = ['git', 'ls-files']
    else
        let l:items = glob('**/*', 0, 1)
        call filter(l:items, '!isdirectory(v:val)')
        call wplus#finder#open(l:items, 'edit', 'Find Files')
        return
    endif
    let l:request = {'items': [], 'closed': 0, 'status': v:null}
    let s:file_request = l:request
    let s:file_job = job_start(l:cmd, {
        \ 'out_mode': 'nl',
        \ 'out_cb': function('s:on_file_job_output', [l:request]),
        \ 'close_cb': function('s:on_file_job_close', [l:request]),
        \ 'exit_cb': function('s:on_file_job_exit', [l:request]),
        \ })
    if job_status(s:file_job) ==# 'fail'
        let s:file_request = {}
        let s:file_job = v:null
        call wplus#util#error_msg('finder', 'failed to start file search')
    endif
endfunction

function! wplus#finder#buffers() abort
    let l:bufs = filter(getbufinfo({'buflisted':1}), 'v:val.name != ""')
    let l:items = map(l:bufs, 'fnamemodify(v:val.name, ":.")')
    call wplus#finder#open(l:items, 'buffer', 'Find Buffers')
endfunction

function! wplus#finder#mru() abort
    let l:items = filter(copy(v:oldfiles), 'filereadable(v:val) && v:val !~# "lsp.log$"')
    let l:items = map(l:items, 'fnamemodify(v:val, ":.")')
    call wplus#finder#open(l:items, 'edit', 'Recent Files')
endfunction

function! wplus#finder#setup() abort
    augroup WplusFinder
        autocmd!
        autocmd VimLeavePre * if type(s:file_job) == v:t_job | silent! call job_stop(s:file_job) | endif
    augroup END

    command! WfindFiles   call wplus#finder#files()
    command! WfindBuffers call wplus#finder#buffers()
    command! WfindMRU     call wplus#finder#mru()

    " These live under the <leader>f "find" prefix rather than on bare
    " <leader>p / <leader>b / <leader>m. A complete mapping that is also the
    " prefix of a longer one costs a full 'timeoutlen' wait on every press, and
    " each of those three collided with a longer mapping from another module
    " (bufdelete/blame, project, marks).
    nnoremap <silent> <leader>ff :WfindFiles<CR>
    nnoremap <silent> <leader>fb :WfindBuffers<CR>
    nnoremap <silent> <leader>fr :WfindMRU<CR>
endfunction

function! wplus#finder#_test_state() abort
    return {
        \ 'winid': s:state.winid,
        \ 'preview_winid': s:state.preview_winid,
        \ 'preview_on': s:state.preview_on,
        \ }
endfunction
