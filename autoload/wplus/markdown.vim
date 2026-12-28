" wplus/markdown.vim — Hybrid Markdown browser preview (Zero-dep + optional pandoc/cmark/python3)

if exists('g:autoloaded_wplus_markdown') | finish | endif
let g:autoloaded_wplus_markdown = 1

let g:wplus_markdown_scroll_sync = get(g:, 'wplus_markdown_scroll_sync', 1)

let s:state = {
    \ 'active': 0,
    \ 'bufnr': -1,
    \ 'mode': '',
    \ 'html_path': '',
    \ 'tmp_dir': '',
    \ 'version': 0,
    \ 'job': v:null,
    \ 'timer': -1,
    \ 'scroll_timer': -1,
    \ 'base_dir': '',
    \ 'opened': 0,
    \ }

let s:test_opener = v:null

function! s:resolve_backend() abort
    let l:cfg = get(g:, 'wplus_markdown_backend', 'auto')
    if l:cfg ==# 'vim'
        return 'vim'
    elseif l:cfg ==# 'pandoc' && executable('pandoc')
        return 'pandoc'
    elseif l:cfg ==# 'cmark' && executable('cmark')
        return 'cmark'
    elseif l:cfg ==# 'auto'
        if executable('pandoc')
            return 'pandoc'
        elseif executable('cmark')
            return 'cmark'
        endif
    endif
    return 'vim'
endfunction

function! s:convert_body(lines, backend) abort
    if a:backend ==# 'pandoc' && executable('pandoc')
        let l:out = system('pandoc -f gfm -t html', join(a:lines, "\n"))
        if v:shell_error == 0
            return l:out
        endif
    elseif a:backend ==# 'cmark' && executable('cmark')
        let l:out = system('cmark', join(a:lines, "\n"))
        if v:shell_error == 0
            return l:out
        endif
    endif
    return wplus#markdown#to_html(a:lines)
endfunction

function! s:css() abort
    return join([
        \ ':root { color-scheme: light dark; --bg: #ffffff; --fg: #1f2328; --muted: #656d76; --border: #d0d7de; --code-bg: #f6f8fa; --link: #0969da; }',
        \ '@media (prefers-color-scheme: dark) { :root[data-theme="auto"] { --bg: #0d1117; --fg: #e6edf3; --muted: #8b949e; --border: #30363d; --code-bg: #161b22; --link: #58a6ff; } }',
        \ ':root[data-theme="dark"] { --bg: #0d1117; --fg: #e6edf3; --muted: #8b949e; --border: #30363d; --code-bg: #161b22; --link: #58a6ff; }',
        \ 'body { margin: 0; padding: 32px 24px 64px; background: var(--bg); color: var(--fg); font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif; line-height: 1.6; }',
        \ '.markdown-body { max-width: 880px; margin: 0 auto; }',
        \ 'h1, h2, h3, h4, h5, h6 { margin-top: 1.4em; margin-bottom: 0.6em; font-weight: 600; line-height: 1.25; }',
        \ 'h1, h2 { padding-bottom: 0.3em; border-bottom: 1px solid var(--border); }',
        \ 'a { color: var(--link); text-decoration: none; } a:hover { text-decoration: underline; }',
        \ 'code { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size: 0.9em; background: var(--code-bg); padding: 0.15em 0.35em; border-radius: 4px; }',
        \ 'pre { background: var(--code-bg); padding: 14px 16px; border-radius: 6px; overflow-x: auto; border: 1px solid var(--border); }',
        \ 'pre code { background: none; padding: 0; font-size: 0.88em; }',
        \ 'blockquote { margin: 1em 0; padding: 0.2em 1em; color: var(--muted); border-left: 4px solid var(--border); }',
        \ 'table { border-collapse: collapse; width: 100%; margin: 1em 0; }',
        \ 'th, td { border: 1px solid var(--border); padding: 6px 12px; }',
        \ 'th { background: var(--code-bg); font-weight: 600; }',
        \ 'hr { border: 0; border-top: 1px solid var(--border); margin: 1.8em 0; }',
        \ 'img { max-width: 100%; height: auto; }',
        \ '.task-item { list-style: none; margin-left: -1.2em; }',
        \ ], "\n")
endfunction

function! wplus#markdown#render_document(lines, ...) abort
    let l:opts = a:0 > 0 && type(a:1) == v:t_dict ? a:1 : {}
    let l:title = wplus#markdown#render#escape_html(get(l:opts, 'title', 'Markdown Preview'))
    let l:theme = get(l:opts, 'theme', get(g:, 'wplus_markdown_theme', 'auto'))
    if index(['auto', 'light', 'dark'], l:theme) < 0
        let l:theme = 'auto'
    endif
    let l:base_href = get(l:opts, 'base_href', '')
    let l:live = get(l:opts, 'live', 0)
    let l:scroll_sync = get(l:opts, 'scroll_sync', get(g:, 'wplus_markdown_scroll_sync', 1))
    let l:backend = get(l:opts, 'backend', s:resolve_backend())

    let l:body = s:convert_body(a:lines, l:backend)
    let l:base_tag = empty(l:base_href) ? '' : printf("\n  <base href=\"%s\">", wplus#markdown#render#escape_html(l:base_href))
    let l:live_js = ''
    if l:live
        let l:scroll_block = ''
        if l:scroll_sync
            let l:scroll_block = join([
                \ '    fetch("/scroll", {cache:"no-store"}).then(function(r){ return r.ok ? r.text() : ""; }).then(function(s){',
                \ '      s = s.trim();',
                \ '      if (!s || s === lastScroll) return;',
                \ '      var ratio = parseFloat(s);',
                \ '      if (isNaN(ratio) || ratio < 0 || ratio > 1) return;',
                \ '      lastScroll = s;',
                \ '      var maxY = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);',
                \ '      window.scrollTo({top: Math.round(ratio * maxY), behavior: "smooth"});',
                \ '    }).catch(function(){});',
                \ ], "\n")
        endif
        let l:live_js = join([
            \ '<script>',
            \ '(function(){',
            \ '  var cur = null;',
            \ '  var lastScroll = null;',
            \ '  var key = "wplus_md_scroll_" + location.pathname;',
            \ '  var saved = sessionStorage.getItem(key);',
            \ '  if (saved !== null) { window.scrollTo(0, parseInt(saved, 10) || 0); }',
            \ '  setInterval(function(){',
            \ '    fetch("/version", {cache:"no-store"}).then(function(r){ return r.text(); }).then(function(v){',
            \ '      v = v.trim();',
            \ '      if (cur === null) { cur = v; return; }',
            \ '      if (v !== cur) { sessionStorage.setItem(key, String(window.scrollY)); location.reload(); }',
            \ '    }).catch(function(){});',
            \ l:scroll_block,
            \ '  }, 600);',
            \ '})();',
            \ '</script>',
            \ ], "\n")
    endif

    return printf(
        \ "<!DOCTYPE html>\n<html lang=\"en\" data-theme=\"%s\">\n<head>\n  <meta charset=\"utf-8\">\n  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n  <title>%s</title>%s\n  <style>\n%s\n  </style>\n</head>\n<body>\n  <main class=\"markdown-body\">\n%s\n  </main>\n%s\n</body>\n</html>\n",
        \ l:theme, l:title, l:base_tag, s:css(), l:body, l:live_js)
endfunction

function! s:on_opener_exit(err_lines, job, status) abort
    try
        if a:status != 0
            let l:detail = empty(a:err_lines) ? ('exit ' . a:status) : trim(join(a:err_lines, ' '))
            call wplus#util#warn_msg('markdown', 'Failed to open browser: ' . l:detail)
        endif
    catch
        call wplus#util#log_exception('markdown', 'browser exit handler failed', v:exception)
    endtry
endfunction

function! s:open_browser(target) abort
    if type(s:test_opener) == v:t_func
        call s:test_opener(a:target)
        return
    endif
    let l:cmd = wplus#markdown#browser_command(a:target)
    if !executable(l:cmd[0])
        call wplus#util#error_msg('markdown', 'Browser opener not found: ' . l:cmd[0])
        return
    endif
    let l:err = []
    let l:job = job_start(l:cmd, {
        \ 'stoponexit': '',
        \ 'err_cb': {ch, msg -> add(l:err, msg)},
        \ 'exit_cb': function('s:on_opener_exit', [l:err]),
        \ })
    if job_status(l:job) ==# 'fail'
        call wplus#util#error_msg('markdown', 'Failed to start browser opener: ' . l:cmd[0])
    endif
endfunction

function! s:write_preview_files() abort
    if !s:state.active || !bufexists(s:state.bufnr)
        return
    endif
    let l:lines = getbufline(s:state.bufnr, 1, '$')
    let l:name = bufname(s:state.bufnr)
    let l:title = empty(l:name) ? 'Markdown Preview' : fnamemodify(l:name, ':t')
    let l:base_href = ''
    if s:state.mode ==# 'static' && !empty(s:state.base_dir)
        let l:base_href = 'file://' . substitute(s:state.base_dir, '\m\\', '/', 'g') . '/'
    endif
    let l:doc = wplus#markdown#render_document(l:lines, {
        \ 'title': l:title,
        \ 'base_href': l:base_href,
        \ 'live': s:state.mode ==# 'live',
        \ })
    call writefile(split(l:doc, "\\m\n", 1), s:state.html_path)
    let s:state.version += 1
    if s:state.mode ==# 'live' && !empty(s:state.tmp_dir)
        call writefile([string(s:state.version)], s:state.tmp_dir . '/version.txt')
        call s:write_scroll_file()
    endif
endfunction

function! s:write_scroll_file() abort
    if !s:state.active || s:state.mode !=# 'live' || empty(s:state.tmp_dir)
        return
    endif
    if !bufexists(s:state.bufnr) || !get(g:, 'wplus_markdown_scroll_sync', 1)
        return
    endif
    let l:winid = bufwinid(s:state.bufnr)
    let l:lnum = l:winid != -1 ? line('.', l:winid) : 1
    let l:total = len(getbufline(s:state.bufnr, 1, '$'))
    let l:ratio = wplus#markdown#scroll_ratio(l:lnum, l:total)
    silent! call writefile([l:ratio], s:state.tmp_dir . '/scroll.txt')
endfunction

function! s:python_server_script() abort
    return [
        \ 'import http.server, mimetypes, os, shutil, sys, threading, time, urllib.parse',
        \ 'tmp_dir = sys.argv[1]',
        \ 'base_dir = os.path.realpath(sys.argv[2])',
        \ 'orig_ppid = os.getppid()',
        \ 'def cleanup_exit():',
        \ '    shutil.rmtree(tmp_dir, ignore_errors=True)',
        \ '    os._exit(0)',
        \ 'def watch_stdin():',
        \ '    try:',
        \ '        while sys.stdin.buffer.read(1024): pass',
        \ '    except Exception: pass',
        \ '    cleanup_exit()',
        \ 'def watch_parent():',
        \ '    while True:',
        \ '        time.sleep(1.0)',
        \ '        if os.getppid() != orig_ppid:',
        \ '            cleanup_exit()',
        \ 'class Handler(http.server.BaseHTTPRequestHandler):',
        \ '    def log_message(self, *args): pass',
        \ '    def do_GET(self):',
        \ '        path = urllib.parse.unquote(self.path.split("?", 1)[0])',
        \ '        if path in ("/", "/index.html"):',
        \ '            p = os.path.join(tmp_dir, "index.html")',
        \ '            ct = "text/html; charset=utf-8"',
        \ '        elif path == "/version":',
        \ '            p = os.path.join(tmp_dir, "version.txt")',
        \ '            ct = "text/plain; charset=utf-8"',
        \ '        elif path == "/scroll":',
        \ '            p = os.path.join(tmp_dir, "scroll.txt")',
        \ '            ct = "text/plain; charset=utf-8"',
        \ '        else:',
        \ '            rel = path.lstrip("/")',
        \ '            p = os.path.realpath(os.path.join(base_dir, rel))',
        \ '            if not (p == base_dir or p.startswith(base_dir + os.sep)):',
        \ '                self.send_error(403); return',
        \ '            ct = mimetypes.guess_type(p)[0] or "application/octet-stream"',
        \ '        if not os.path.isfile(p):',
        \ '            self.send_error(404); return',
        \ '        with open(p, "rb") as f: data = f.read()',
        \ '        self.send_response(200)',
        \ '        self.send_header("Content-Type", ct)',
        \ '        self.send_header("Cache-Control", "no-store")',
        \ '        self.send_header("Content-Length", str(len(data)))',
        \ '        self.end_headers()',
        \ '        self.wfile.write(data)',
        \ 'srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)',
        \ 'threading.Thread(target=watch_stdin, daemon=True).start()',
        \ 'threading.Thread(target=watch_parent, daemon=True).start()',
        \ 'print(f"PORT:{srv.server_address[1]}", flush=True)',
        \ 'srv.serve_forever()',
        \ ]
endfunction

function! s:on_server_stdout(ch, msg) abort
    if !s:state.active || s:state.opened
        return
    endif
    let l:m = matchlist(a:msg, '\vPORT:(\d+)')
    if !empty(l:m)
        let s:state.opened = 1
        call s:open_browser('http://127.0.0.1:' . l:m[1] . '/')
    endif
endfunction

function! s:on_server_exit(err_lines, job, status) abort
    try
        if s:state.active && a:status != 0
            let l:detail = empty(a:err_lines) ? ('exit ' . a:status) : trim(join(a:err_lines, ' '))
            call wplus#util#error_msg('markdown', 'Preview server stopped: ' . l:detail)
            call wplus#markdown#stop()
        endif
    catch
        call wplus#util#log_exception('markdown', 'preview server exit handler failed', v:exception)
    endtry
endfunction

function! s:on_buf_change() abort
    if !s:state.active || !get(g:, 'wplus_markdown_auto_refresh', 1)
        return
    endif
    if s:state.timer != -1
        call timer_stop(s:state.timer)
    endif
    let s:state.timer = timer_start(250, {-> s:debounced_refresh()})
endfunction

function! s:debounced_refresh() abort
    let s:state.timer = -1
    call s:write_preview_files()
endfunction

function! s:on_cursor_move() abort
    if !s:state.active || s:state.mode !=# 'live' || !get(g:, 'wplus_markdown_scroll_sync', 1)
        return
    endif
    if s:state.scroll_timer != -1
        call timer_stop(s:state.scroll_timer)
    endif
    let s:state.scroll_timer = timer_start(120, {-> s:debounced_scroll()})
endfunction

function! s:debounced_scroll() abort
    let s:state.scroll_timer = -1
    call s:write_scroll_file()
endfunction

function! s:register_autocmds(bufnr) abort
    augroup wplus_markdown_preview
        autocmd!
        execute printf('autocmd BufWritePost <buffer=%d> call wplus#markdown#refresh()', a:bufnr)
        if s:state.mode ==# 'live'
            execute printf('autocmd TextChanged,TextChangedI <buffer=%d> call s:on_buf_change()', a:bufnr)
            execute printf('autocmd CursorMoved,CursorMovedI <buffer=%d> call s:on_cursor_move()', a:bufnr)
        endif
        execute printf('autocmd BufUnload,BufWipeout <buffer=%d> call wplus#markdown#stop()', a:bufnr)
    augroup END
endfunction

function! wplus#markdown#is_active() abort
    return s:state.active
endfunction

function! wplus#markdown#is_markdown_buffer() abort
    return index(['markdown', 'pandoc', 'mkd', 'rmd'], &filetype) >= 0
endfunction

function! wplus#markdown#preview(...) abort
    let l:force = a:0 > 0 ? a:1 : 0
    if !l:force && !wplus#markdown#is_markdown_buffer()
        call wplus#util#warn_msg('markdown', 'Not a markdown buffer (use :WmdPreview! to force)')
        return
    endif

    call wplus#markdown#stop()

    let l:bufnr = bufnr('%')
    let l:fname = expand('%:p')
    let l:base_dir = empty(l:fname) ? getcwd() : fnamemodify(l:fname, ':h')
    let l:use_live = get(g:, 'wplus_markdown_live', 1) && executable('python3') && type(s:test_opener) != v:t_func

    let s:state.active = 1
    let s:state.bufnr = l:bufnr
    let s:state.base_dir = l:base_dir
    let s:state.version = 0
    let s:state.opened = 0

    if l:use_live
        let s:state.mode = 'live'
        let s:state.tmp_dir = tempname()
        call mkdir(s:state.tmp_dir, 'p', 0700)
        let s:state.html_path = s:state.tmp_dir . '/index.html'
        let l:srv_path = s:state.tmp_dir . '/server.py'
        call writefile(s:python_server_script(), l:srv_path)
        call s:write_preview_files()
        call s:register_autocmds(l:bufnr)
        let l:srv_err = []
        let s:state.job = job_start(['python3', '-u', l:srv_path, s:state.tmp_dir, l:base_dir], {
            \ 'out_cb': function('s:on_server_stdout'),
            \ 'err_cb': {ch, msg -> add(l:srv_err, msg)},
            \ 'exit_cb': function('s:on_server_exit', [l:srv_err]),
            \ })
        if job_status(s:state.job) ==# 'fail'
            call wplus#util#error_msg('markdown', 'Failed to start markdown preview server')
            call wplus#markdown#stop()
        endif
    else
        let s:state.mode = 'static'
        let s:state.tmp_dir = ''
        let s:state.html_path = tempname() . '.html'
        call s:write_preview_files()
        call s:register_autocmds(l:bufnr)
        let s:state.opened = 1
        call s:open_browser('file://' . substitute(s:state.html_path, '\m\\', '/', 'g'))
    endif
endfunction

function! wplus#markdown#refresh() abort
    if !s:state.active
        call wplus#util#warn_msg('markdown', 'No active markdown preview')
        return
    endif
    call s:write_preview_files()
endfunction

function! wplus#markdown#stop() abort
    if s:state.timer != -1
        call timer_stop(s:state.timer)
        let s:state.timer = -1
    endif
    if s:state.scroll_timer != -1
        call timer_stop(s:state.scroll_timer)
        let s:state.scroll_timer = -1
    endif
    if type(s:state.job) == v:t_job
        silent! call job_stop(s:state.job)
        let s:state.job = v:null
    endif
    augroup wplus_markdown_preview
        autocmd!
    augroup END
    if !empty(s:state.tmp_dir) && isdirectory(s:state.tmp_dir)
        silent! call delete(s:state.tmp_dir, 'rf')
    elseif !empty(s:state.html_path) && filereadable(s:state.html_path)
        silent! call delete(s:state.html_path)
    endif
    let s:state.active = 0
    let s:state.bufnr = -1
    let s:state.mode = ''
    let s:state.html_path = ''
    let s:state.tmp_dir = ''
    let s:state.opened = 0
endfunction

function! wplus#markdown#setup() abort
    command! -bang -bar WmdPreview call wplus#markdown#preview(<bang>0)
    command! -bar WmdPreviewStop call wplus#markdown#stop()
    command! -bar WmdPreviewRefresh call wplus#markdown#refresh()

    if !hasmapto('WmdPreview', 'n')
        nnoremap <silent> <leader>mp :WmdPreview<CR>
    endif

    augroup wplus_markdown_lifecycle
        autocmd!
        autocmd VimLeavePre * call wplus#markdown#stop()
    augroup END
endfunction

" ── Test helpers ──────────────────────────────────────────────────────────
function! wplus#markdown#_test_set_opener(fn) abort
    let s:test_opener = a:fn
endfunction

function! wplus#markdown#_test_resolve_backend() abort
    return s:resolve_backend()
endfunction

function! wplus#markdown#_test_server_script() abort
    return s:python_server_script()
endfunction

function! wplus#markdown#to_html(lines) abort
    return wplus#markdown#render#to_html(a:lines)
endfunction

function! wplus#markdown#scroll_ratio(lnum, total) abort
    return wplus#markdown#render#scroll_ratio(a:lnum, a:total)
endfunction

function! wplus#markdown#browser_command(target) abort
    return wplus#markdown#render#browser_command(a:target)
endfunction
