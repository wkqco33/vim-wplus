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

function! s:escape_html(text) abort
    let l:s = substitute(a:text, '\m&', '\&amp;', 'g')
    let l:s = substitute(l:s, '\m<', '\&lt;', 'g')
    let l:s = substitute(l:s, '\m>', '\&gt;', 'g')
    let l:s = substitute(l:s, '\m"', '\&quot;', 'g')
    return l:s
endfunction

function! s:sanitize_url(url) abort
    let l:trimmed = trim(a:url)
    let l:normalized = substitute(l:trimmed, '[\x00-\x20]', '', 'g')
    if l:normalized =~? '\v^(javascript|vbscript|data):'
        return '#'
    endif
    return l:trimmed
endfunction

function! s:slugify(text) abort
    let l:chars = []
    for l:ch in split(tolower(a:text), '\zs')
        let l:nr = char2nr(l:ch)
        if (l:nr >= 97 && l:nr <= 122)
            \ || (l:nr >= 48 && l:nr <= 57)
            \ || (l:nr >= 0xAC00 && l:nr <= 0xD7A3)
            \ || l:ch ==# ' ' || l:ch ==# '_' || l:ch ==# '-'
            call add(l:chars, l:ch)
        endif
    endfor
    let l:s = substitute(trim(join(l:chars, '')), '\v\s+', '-', 'g')
    return empty(l:s) ? 'section' : l:s
endfunction

function! s:render_inline(text) abort
    let l:tokens = []
    let l:mark = nr2char(1)
    let l:work = a:text

    " 1. Extract inline code spans first so they are not formatted
    let l:out = ''
    let l:pos = 0
    while l:pos < len(l:work)
        let l:m = matchstrpos(l:work, '\v`([^`]+)`', l:pos)
        if l:m[1] < 0
            let l:out .= strpart(l:work, l:pos)
            break
        endif
        let l:out .= strpart(l:work, l:pos, l:m[1] - l:pos)
        let l:inner = matchstr(l:m[0], '\v^`\zs.*\ze`$')
        let l:idx = len(l:tokens)
        call add(l:tokens, '<code>' . s:escape_html(l:inner) . '</code>')
        let l:out .= l:mark . 'T' . l:idx . l:mark
        let l:pos = l:m[2]
    endwhile

    " 2. Escape remaining raw HTML
    let l:out = s:escape_html(l:out)

    " 3. Extract images: ![alt](url)
    let l:work = l:out
    let l:out = ''
    let l:pos = 0
    while l:pos < len(l:work)
        let l:m = matchstrpos(l:work, '\v!\[([^\]]*)\]\((([^()]|\([^()]*\))+)\)', l:pos)
        if l:m[1] < 0
            let l:out .= strpart(l:work, l:pos)
            break
        endif
        let l:out .= strpart(l:work, l:pos, l:m[1] - l:pos)
        let l:parts = matchlist(l:m[0], '\v^!\[([^\]]*)\]\((.*)\)$')
        let l:alt = get(l:parts, 1, '')
        let l:url = s:sanitize_url(get(l:parts, 2, ''))
        let l:idx = len(l:tokens)
        call add(l:tokens, printf('<img src="%s" alt="%s">', l:url, l:alt))
        let l:out .= l:mark . 'T' . l:idx . l:mark
        let l:pos = l:m[2]
    endwhile

    " 4. Extract links: [label](url)
    let l:work = l:out
    let l:out = ''
    let l:pos = 0
    while l:pos < len(l:work)
        let l:m = matchstrpos(l:work, '\v\[([^\]]+)\]\((([^()]|\([^()]*\))+)\)', l:pos)
        if l:m[1] < 0
            let l:out .= strpart(l:work, l:pos)
            break
        endif
        let l:out .= strpart(l:work, l:pos, l:m[1] - l:pos)
        let l:parts = matchlist(l:m[0], '\v^\[([^\]]+)\]\((.*)\)$')
        let l:label = get(l:parts, 1, '')
        let l:url = s:sanitize_url(get(l:parts, 2, ''))
        let l:idx = len(l:tokens)
        call add(l:tokens, printf('<a href="%s" target="_blank" rel="noopener noreferrer">%s</a>', l:url, l:label))
        let l:out .= l:mark . 'T' . l:idx . l:mark
        let l:pos = l:m[2]
    endwhile

    " 5. Emphasis and strikethrough
    let l:out = substitute(l:out, '\v\*\*\*([^*]+)\*\*\*', '<strong><em>\1</em></strong>', 'g')
    let l:out = substitute(l:out, '\v\*\*([^*]+)\*\*', '<strong>\1</strong>', 'g')
    let l:out = substitute(l:out, '\v__([^_]+)__', '<strong>\1</strong>', 'g')
    let l:out = substitute(l:out, '\v\*([^*]+)\*', '<em>\1</em>', 'g')
    let l:out = substitute(l:out, '\v(^|\s)_([^_]+)_', '\1<em>\2</em>', 'g')
    let l:out = substitute(l:out, '\v\~\~([^~]+)\~\~', '<del>\1</del>', 'g')

    " 6. Restore protected tokens
    let l:i = 0
    while l:i < len(l:tokens)
        let l:out = substitute(l:out, '\V\C' . l:mark . 'T' . l:i . l:mark, escape(l:tokens[l:i], '&\'), 'g')
        let l:i += 1
    endwhile
    return l:out
endfunction

function! s:split_table_row(line) abort
    let l:s = trim(a:line)
    let l:s = substitute(l:s, '\v^\|', '', '')
    let l:s = substitute(l:s, '\v\|$', '', '')
    return map(split(l:s, '\m|', 1), 'trim(v:val)')
endfunction

function! s:parse_table_aligns(line) abort
    let l:cells = s:split_table_row(a:line)
    if empty(l:cells) | return [] | endif
    let l:aligns = []
    for l:c in l:cells
        if l:c !~# '\v^:?-+:?$'
            return []
        endif
        if l:c =~# '\v^:-+:$'
            call add(l:aligns, 'center')
        elseif l:c =~# '\v:-+$'
            call add(l:aligns, 'left')
        elseif l:c =~# '\v-+$' && l:c =~# '\v^:'
            call add(l:aligns, 'left')
        elseif l:c =~# '\v:$'
            call add(l:aligns, 'right')
        else
            call add(l:aligns, '')
        endif
    endfor
    return l:aligns
endfunction

function! s:render_table_cell(tag, text, align) abort
    let l:style = empty(a:align) ? '' : printf(' style="text-align:%s"', a:align)
    return printf('<%s%s>%s</%s>', a:tag, l:style, s:render_inline(a:text), a:tag)
endfunction

function! wplus#markdown#to_html(lines) abort
    let l:html = []
    let l:n = len(a:lines)
    let l:i = 0

    while l:i < l:n
        let l:line = a:lines[l:i]

        " Blank line
        if l:line =~# '\v^\s*$'
            let l:i += 1
            continue
        endif

        " Fenced code block (``` or ~~~)
        if l:line =~# '\v^\s*(`{3,}|\~{3,})'
            let l:fence = matchstr(l:line, '\v^\s*\zs(`{3,}|\~{3,})')
            let l:fence_ch = l:fence[0] ==# '~' ? '\~' : l:fence[0]
            let l:lang = matchstr(l:line, '\v^\s*(`{3,}|\~{3,})\s*\zs\S*')
            let l:code = []
            let l:i += 1
            while l:i < l:n && a:lines[l:i] !~# '\v^\s*' . l:fence_ch . '{' . len(l:fence) . ',}\s*$'
                call add(l:code, s:escape_html(a:lines[l:i]))
                let l:i += 1
            endwhile
            let l:i += 1
            let l:cls = empty(l:lang) ? '' : printf(' class="language-%s"', s:escape_html(l:lang))
            call add(l:html, '<pre><code' . l:cls . '>' . join(l:code, "\n") . '</code></pre>')
            continue
        endif

        " Horizontal rule
        if l:line =~# '\v^\s*([-*_])(\s*\1){2,}\s*$'
            call add(l:html, '<hr>')
            let l:i += 1
            continue
        endif

        " ATX Heading (# .. ######)
        if l:line =~# '\v^\s*#{1,6}\s+'
            let l:m = matchlist(l:line, '\v^\s*(#{1,6})\s+(.*)$')
            let l:lvl = len(l:m[1])
            let l:text = substitute(l:m[2], '\v\s+#+\s*$', '', '')
            let l:id = s:slugify(l:text)
            call add(l:html, printf('<h%d id="%s">%s</h%d>', l:lvl, l:id, s:render_inline(l:text), l:lvl))
            let l:i += 1
            continue
        endif

        " Blockquote
        if l:line =~# '\v^\s*\>'
            let l:quote = []
            while l:i < l:n && a:lines[l:i] =~# '\v^\s*\>'
                call add(l:quote, substitute(a:lines[l:i], '\v^\s*\>\s?', '', ''))
                let l:i += 1
            endwhile
            call add(l:html, '<blockquote>' . wplus#markdown#to_html(l:quote) . '</blockquote>')
            continue
        endif

        " GFM Table
        if l:line =~# '\v\|' && (l:i + 1) < l:n
            let l:aligns = s:parse_table_aligns(a:lines[l:i + 1])
            if !empty(l:aligns)
                let l:headers = s:split_table_row(l:line)
                let l:tbl = ['<table>', '<thead><tr>']
                let l:c = 0
                while l:c < len(l:headers)
                    let l:al = get(l:aligns, l:c, '')
                    call add(l:tbl, s:render_table_cell('th', l:headers[l:c], l:al))
                    let l:c += 1
                endwhile
                call add(l:tbl, '</tr></thead><tbody>')
                let l:i += 2
                while l:i < l:n && a:lines[l:i] =~# '\v\|' && a:lines[l:i] !~# '\v^\s*$'
                    let l:row = s:split_table_row(a:lines[l:i])
                    call add(l:tbl, '<tr>')
                    let l:c = 0
                    while l:c < len(l:headers)
                        let l:al = get(l:aligns, l:c, '')
                        call add(l:tbl, s:render_table_cell('td', get(l:row, l:c, ''), l:al))
                        let l:c += 1
                    endwhile
                    call add(l:tbl, '</tr>')
                    let l:i += 1
                endwhile
                call add(l:tbl, '</tbody></table>')
                call add(l:html, join(l:tbl, ''))
                continue
            endif
        endif

        " Unordered list (including task list)
        if l:line =~# '\v^\s*[-*+]\s+'
            let l:items = ['<ul>']
            while l:i < l:n && a:lines[l:i] =~# '\v^\s*[-*+]\s+'
                let l:body = substitute(a:lines[l:i], '\v^\s*[-*+]\s+', '', '')
                if l:body =~# '\v^\[[xX ]\]\s+'
                    let l:checked = l:body =~# '\v^\[[xX]\]' ? ' checked' : ''
                    let l:task = substitute(l:body, '\v^\[[xX ]\]\s+', '', '')
                    call add(l:items, printf('<li class="task-item"><input type="checkbox" disabled%s> %s</li>',
                        \ l:checked, s:render_inline(l:task)))
                else
                    call add(l:items, '<li>' . s:render_inline(l:body) . '</li>')
                endif
                let l:i += 1
            endwhile
            call add(l:items, '</ul>')
            call add(l:html, join(l:items, "\n"))
            continue
        endif

        " Ordered list
        if l:line =~# '\v^\s*\d+\.\s+'
            let l:items = ['<ol>']
            while l:i < l:n && a:lines[l:i] =~# '\v^\s*\d+\.\s+'
                let l:body = substitute(a:lines[l:i], '\v^\s*\d+\.\s+', '', '')
                call add(l:items, '<li>' . s:render_inline(l:body) . '</li>')
                let l:i += 1
            endwhile
            call add(l:items, '</ol>')
            call add(l:html, join(l:items, "\n"))
            continue
        endif

        " Paragraph (consume consecutive non-block lines)
        let l:para = []
        while l:i < l:n
            let l:cur = a:lines[l:i]
            if l:cur =~# '\v^\s*$'
                \ || l:cur =~# '\v^\s*(`{3,}|\~{3,})'
                \ || l:cur =~# '\v^\s*#{1,6}\s+'
                \ || l:cur =~# '\v^\s*\>'
                \ || l:cur =~# '\v^\s*[-*+]\s+'
                \ || l:cur =~# '\v^\s*\d+\.\s+'
                \ || l:cur =~# '\v^\s*([-*_])(\s*\1){2,}\s*$'
                break
            endif
            call add(l:para, s:render_inline(trim(l:cur)))
            let l:i += 1
        endwhile
        call add(l:html, '<p>' . join(l:para, ' ') . '</p>')
    endwhile

    return join(l:html, "\n")
endfunction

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

function! wplus#markdown#scroll_ratio(lnum, total) abort
    if a:total <= 1
        return '0.0000'
    endif
    let l:clamped = max([1, min([a:lnum, a:total])])
    let l:ratio = (l:clamped - 1.0) / (a:total - 1.0)
    return printf('%.4f', l:ratio)
endfunction

function! wplus#markdown#render_document(lines, ...) abort
    let l:opts = a:0 > 0 && type(a:1) == v:t_dict ? a:1 : {}
    let l:title = s:escape_html(get(l:opts, 'title', 'Markdown Preview'))
    let l:theme = get(l:opts, 'theme', get(g:, 'wplus_markdown_theme', 'auto'))
    if index(['auto', 'light', 'dark'], l:theme) < 0
        let l:theme = 'auto'
    endif
    let l:base_href = get(l:opts, 'base_href', '')
    let l:live = get(l:opts, 'live', 0)
    let l:scroll_sync = get(l:opts, 'scroll_sync', get(g:, 'wplus_markdown_scroll_sync', 1))
    let l:backend = get(l:opts, 'backend', s:resolve_backend())

    let l:body = s:convert_body(a:lines, l:backend)
    let l:base_tag = empty(l:base_href) ? '' : printf("\n  <base href=\"%s\">", s:escape_html(l:base_href))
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

function! wplus#markdown#browser_command(target) abort
    let l:custom = get(g:, 'wplus_markdown_browser', '')
    if type(l:custom) == v:t_list && !empty(l:custom)
        return copy(l:custom) + [a:target]
    elseif type(l:custom) == v:t_string && !empty(l:custom)
        if executable(l:custom)
            return [l:custom, a:target]
        endif
        return split(l:custom, '\v\s+') + [a:target]
    endif
    if has('macunix')
        return ['open', a:target]
    elseif has('win32')
        return ['cmd', '/c', 'start', '', a:target]
    endif
    return ['xdg-open', a:target]
endfunction

function! s:on_opener_exit(err_lines, job, status) abort
    if a:status != 0
        let l:detail = empty(a:err_lines) ? ('exit ' . a:status) : trim(join(a:err_lines, ' '))
        call wplus#util#warn_msg('markdown', 'Failed to open browser: ' . l:detail)
    endif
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
    call writefile(split(l:doc, "\n", 1), s:state.html_path)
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
    if s:state.active && a:status != 0
        let l:detail = empty(a:err_lines) ? ('exit ' . a:status) : trim(join(a:err_lines, ' '))
        call wplus#util#error_msg('markdown', 'Preview server stopped: ' . l:detail)
        call wplus#markdown#stop()
    endif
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
