" wplus/markdown/render.vim — Pure Markdown HTML rendering and preview helpers

if exists('g:autoloaded_wplus_markdown_render') | finish | endif
let g:autoloaded_wplus_markdown_render = 1

function! wplus#markdown#render#escape_html(text) abort
    let l:s = substitute(a:text, '\m&', '\&amp;', 'g')
    let l:s = substitute(l:s, '\m<', '\&lt;', 'g')
    let l:s = substitute(l:s, '\m>', '\&gt;', 'g')
    let l:s = substitute(l:s, '\m"', '\&quot;', 'g')
    return l:s
endfunction

function! wplus#markdown#render#sanitize_url(url) abort
    let l:trimmed = trim(a:url)
    let l:normalized = substitute(l:trimmed, '\m[\x00-\x20]', '', 'g')
    if l:normalized =~? '\v^(javascript|vbscript|data):'
        return '#'
    endif
    return l:trimmed
endfunction

function! wplus#markdown#render#slugify(text) abort
    let l:chars = []
    for l:ch in split(tolower(a:text), '\m\zs')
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

function! wplus#markdown#render#render_inline(text) abort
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
        call add(l:tokens, '<code>' . wplus#markdown#render#escape_html(l:inner) . '</code>')
        let l:out .= l:mark . 'T' . l:idx . l:mark
        let l:pos = l:m[2]
    endwhile

    " 2. Escape remaining raw HTML
    let l:out = wplus#markdown#render#escape_html(l:out)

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
        let l:url = wplus#markdown#render#sanitize_url(get(l:parts, 2, ''))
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
        let l:url = wplus#markdown#render#sanitize_url(get(l:parts, 2, ''))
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

function! wplus#markdown#render#split_table_row(line) abort
    let l:s = trim(a:line)
    let l:s = substitute(l:s, '\v^\|', '', '')
    let l:s = substitute(l:s, '\v\|$', '', '')
    return map(split(l:s, '\m|', 1), 'trim(v:val)')
endfunction

function! wplus#markdown#render#parse_table_aligns(line) abort
    let l:cells = wplus#markdown#render#split_table_row(a:line)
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

function! wplus#markdown#render#render_table_cell(tag, text, align) abort
    let l:style = empty(a:align) ? '' : printf(' style="text-align:%s"', a:align)
    return printf('<%s%s>%s</%s>', a:tag, l:style, wplus#markdown#render#render_inline(a:text), a:tag)
endfunction

function! wplus#markdown#render#to_html(lines) abort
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
                call add(l:code, wplus#markdown#render#escape_html(a:lines[l:i]))
                let l:i += 1
            endwhile
            let l:i += 1
            let l:cls = empty(l:lang) ? '' : printf(' class="language-%s"', wplus#markdown#render#escape_html(l:lang))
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
            let l:id = wplus#markdown#render#slugify(l:text)
            call add(l:html, printf('<h%d id="%s">%s</h%d>', l:lvl, l:id, wplus#markdown#render#render_inline(l:text), l:lvl))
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
            let l:aligns = wplus#markdown#render#parse_table_aligns(a:lines[l:i + 1])
            if !empty(l:aligns)
                let l:headers = wplus#markdown#render#split_table_row(l:line)
                let l:tbl = ['<table>', '<thead><tr>']
                let l:c = 0
                while l:c < len(l:headers)
                    let l:al = get(l:aligns, l:c, '')
                    call add(l:tbl, wplus#markdown#render#render_table_cell('th', l:headers[l:c], l:al))
                    let l:c += 1
                endwhile
                call add(l:tbl, '</tr></thead><tbody>')
                let l:i += 2
                while l:i < l:n && a:lines[l:i] =~# '\v\|' && a:lines[l:i] !~# '\v^\s*$'
                    let l:row = wplus#markdown#render#split_table_row(a:lines[l:i])
                    call add(l:tbl, '<tr>')
                    let l:c = 0
                    while l:c < len(l:headers)
                        let l:al = get(l:aligns, l:c, '')
                        call add(l:tbl, wplus#markdown#render#render_table_cell('td', get(l:row, l:c, ''), l:al))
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
                        \ l:checked, wplus#markdown#render#render_inline(l:task)))
                else
                    call add(l:items, '<li>' . wplus#markdown#render#render_inline(l:body) . '</li>')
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
                call add(l:items, '<li>' . wplus#markdown#render#render_inline(l:body) . '</li>')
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
            call add(l:para, wplus#markdown#render#render_inline(trim(l:cur)))
            let l:i += 1
        endwhile
        call add(l:html, '<p>' . join(l:para, ' ') . '</p>')
    endwhile

    return join(l:html, "\n")
endfunction

function! wplus#markdown#render#scroll_ratio(lnum, total) abort
    if a:total <= 1
        return '0.0000'
    endif
    let l:clamped = max([1, min([a:lnum, a:total])])
    let l:ratio = (l:clamped - 1.0) / (a:total - 1.0)
    return printf('%.4f', l:ratio)
endfunction

function! wplus#markdown#render#browser_command(target) abort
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
