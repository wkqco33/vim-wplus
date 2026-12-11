" Preserve the original hover lines and track only prose spans for translation.

function! s:add_span(line, row, start, end, spans) abort
    let l:text = strpart(a:line, a:start, a:end - a:start)
    let l:prose = trim(l:text)
    if l:prose =~# '\v[A-Za-z]{2}'
        call add(a:spans, {
            \ 'row': a:row,
            \ 'start': a:start + strlen(l:text) - strlen(trim(l:text, " \t", 1)),
            \ 'length': strlen(l:prose),
            \ 'text': l:prose,
            \ })
    endif
endfunction

function! s:prose_spans(line, row) abort
    " Keep indented code, compound Markdown, and apparent declarations intact.
    let l:skip = a:line =~# '\v^( *([#>*+-]|\d+[.)])\s|\s*\k+\s*\(|\s*%(class|def|fn|func|let|const|var|type)\s)'
        \ || a:line =~# '\m[][<>|\\]'
    if a:line =~# '\v^( {4}| *\t)' | return [] | endif
    if a:line =~# '\m\\' && stridx(a:line, '`') >= 0 | return v:null | endif
    let l:spans = []
    let l:start = 0
    while 1
        let [l:ticks, l:open, l:after] = matchstrpos(a:line, '\m`\+', l:start)
        if l:open < 0
            call s:add_span(a:line, a:row, l:start, strlen(a:line), l:spans)
            return l:skip ? [] : l:spans
        endif
        call s:add_span(a:line, a:row, l:start, l:open, l:spans)
        " A closing run must have exactly as many backticks as the opening run.
        let l:close = '\m`\@<!' . l:ticks . '`\@!'
        let l:start = matchend(a:line, l:close, l:after)
        if l:start < 0
            return v:null
        endif
    endwhile
endfunction

function! s:markdown_spans(lines, offset, has_typed_code) abort
    let l:spans = []
    let l:fence = ''
    let l:has_code = a:has_typed_code
    let l:row = a:offset - 1
    for l:line in a:lines
        let l:row += 1
        if !empty(l:fence)
            if l:line =~# l:fence
                let l:fence = ''
                let l:has_code = 1
            endif
            continue
        endif
        let l:marker = matchstr(l:line, '\v^ {0,3}\zs(`{3,}|\~{3,})')
        if !empty(l:marker)
            let l:fence = '\m^ \{0,3}' . escape(l:marker, '~') . '\+' . '\s*$'
        elseif l:line =~# '\v^\s*(>|[-+*]\s|\d+[.)]\s).*%(`{3,}|\~{3,})'
            \ || l:line =~# '\v^\s*\<%([A-Za-z/!?])'
            " Block HTML and nested fences may span lines without inline delimiters.
            return []
        else
            let l:line_spans = s:prose_spans(l:line, l:row)
            if l:line_spans is v:null | return [] | endif
            call extend(l:spans, l:line_spans)
        endif
    endfor
    return empty(l:fence) && l:has_code ? l:spans : []
endfunction

function! wplus#lsp#hover#content(contents, translate) abort
    let l:items = type(a:contents) == v:t_list ? a:contents : [a:contents]
    let l:has_typed_code = a:translate && type(a:contents) == v:t_list
        \ && !empty(filter(copy(l:items), 'type(v:val) == v:t_dict && type(get(v:val, "language", v:null)) == v:t_string && !empty(v:val.language) && type(get(v:val, "value", v:null)) == v:t_string && !empty(trim(v:val.value))'))
    let l:content = {'lines': [], 'spans': []}
    for l:item in l:items
        let l:dict = type(l:item) == v:t_dict
        let l:value = l:dict ? get(l:item, 'value', v:null) : l:item
        if type(l:value) != v:t_string | continue | endif
        let l:lines = split(l:value, "\n")
        let l:markdown = !l:dict || (get(l:item, 'kind', '') is# 'markdown' && !has_key(l:item, 'language'))
        if a:translate && l:markdown
            call extend(l:content.spans, s:markdown_spans(l:lines, len(l:content.lines), l:has_typed_code))
        endif
        call extend(l:content.lines, l:lines)
    endfor
    return l:content
endfunction

function! wplus#lsp#hover#apply(lines, spans, offset, response) abort
    try
        let l:translated = json_decode(a:response)
    catch /^Vim\%((\a\+)\)\=:E/
        return []
    endtry
    if type(l:translated) != v:t_list || len(l:translated) != len(a:spans)
        return []
    endif
    let l:lines = copy(a:lines)
    for l:i in reverse(range(len(a:spans)))
        let l:replacement = l:translated[l:i]
        if type(l:replacement) != v:t_string || empty(trim(l:replacement)) || l:replacement =~# '\m[[:cntrl:]]'
            return []
        endif
        let l:span = a:spans[l:i]
        let l:row = l:span.row + a:offset
        let l:line = l:lines[l:row]
        let l:lines[l:row] = strpart(l:line, 0, l:span.start) . trim(l:replacement)
            \ . strpart(l:line, l:span.start + l:span.length)
    endfor
    return l:lines
endfunction
