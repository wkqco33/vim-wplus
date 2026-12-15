" Preserve the original hover lines and track only prose spans for translation.

let s:documentation_servers = ['vscode-html-language-server', 'vscode-css-language-server',
    \ 'vscode-json-language-server', 'yaml-language-server', 'marksman']
let s:inline_markup = '\m\[[^][]*\](\%([^()[:space:]]\|([^()[:space:]]*)\)\+)\|`\+'
let s:bash_help_inline_markup = "\\m`[^`']\\+'\\|" . s:inline_markup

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

function! s:prose_spans(line, row, bash_help) abort
    let l:indent = a:bash_help ? 4 : 0
    if strpart(a:line, l:indent) =~# '\v^( {4}| *\t)' | return [] | endif
    " Some servers escape final punctuation in prose. Keep it in the popup.
    let l:punctuation = match(a:line, '\m\%(\\[.!?]\)\+[ \t]*$')
    let l:line = l:punctuation < 0 ? a:line : strpart(a:line, 0, l:punctuation)
    if l:line =~# '\m\\' && stridx(l:line, '`') >= 0 | return v:null | endif

    let l:body = strpart(l:line, l:indent)
    let l:prefix = matchstr(l:body, '\m^ \{0,3}\%(#\{1,6}\|[-+*]\|[0-9]\+[.)]\)\s\+')
    let l:start = l:indent + strlen(l:prefix)
    " Preserve block quotes, images, indented list code, and encoded syntax tokens.
    let l:skip = l:line =~# '\m^ *>\|!\[\|&[lg]t;'
        \ || l:prefix =~# '\m \{5,}$\|\t'
        \ || strpart(l:line, l:start) =~# '\v^(\s*\k+\s*\(|\s*%(class|def|fn|func|let|const|var|type)\s)'
    let l:spans = []
    let l:pattern = a:bash_help ? s:bash_help_inline_markup : s:inline_markup
    while 1
        let [l:markup, l:open, l:after] = matchstrpos(l:line, l:pattern, l:start)
        let l:end = l:open < 0 ? strlen(l:line) : l:open
        let l:skip = l:skip || strpart(l:line, l:start, l:end - l:start) =~# '\m[][<>|\\]'
        if !l:skip
            call s:add_span(l:line, a:row, l:start, l:end, l:spans)
        endif
        if l:open < 0 | return l:skip ? [] : l:spans | endif
        if l:markup[0] ==# '[' || l:markup[-1:] ==# "'"
            let l:start = l:after
            continue
        endif
        " A closing run must have exactly as many backticks as the opening run.
        let l:close = '\m`\@<!' . l:markup . '`\@!'
        let l:start = matchend(l:line, l:close, l:after)
        if l:start < 0
            return v:null
        endif
    endwhile
endfunction

function! s:markdown_spans(lines, offset, has_context) abort
    let l:spans = []
    let l:fence = ''
    let l:has_context = a:has_context
    let l:row = a:offset - 1
    for l:line in a:lines
        let l:row += 1
        if !empty(l:fence)
            if l:line =~# l:fence
                let l:fence = ''
                let l:has_context = 1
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
            let l:line_spans = s:prose_spans(l:line, l:row, 0)
            if l:line_spans is v:null | return [] | endif
            call extend(l:spans, l:line_spans)
        endif
    endfor
    return empty(l:fence) && l:has_context ? l:spans : []
endfunction

function! s:bash_help_spans(lines, offset) abort
    " The server uses a man fence for both Bash help and system man pages.
    if len(a:lines) < 4 || a:lines[-1] !=# '```' || a:lines[1] !~# '\m^\(\S\+\): \1\%(\s\|$\)'
        return []
    endif
    let l:spans = []
    let l:in_prose = 1
    for l:row in range(2, len(a:lines) - 2)
        let l:line = a:lines[l:row]
        if l:line =~# '\m^    [A-Z][A-Za-z ]*:$'
            " Resume at the exit-status description after options or examples.
            let l:in_prose = l:line ==# '    Exit Status:'
        elseif l:in_prose && l:line =~# '\m^    \S'
            let l:line_spans = s:prose_spans(l:line, a:offset + l:row, 1)
            if l:line_spans is v:null | return [] | endif
            call extend(l:spans, l:line_spans)
        endif
    endfor
    return l:spans
endfunction

function! s:bash_comment_spans(lines, offset) abort
    " Bash Language Server puts declaration comments in a literal text fence.
    if len(a:lines) < 5 || a:lines[1] !=# '' || a:lines[2] !=# '```txt' || a:lines[-1] !=# '```'
        return []
    endif
    " The server can include a shebang with its leading hash removed.
    let l:start = a:lines[3] =~# '\m^!\S' ? 4 : 3
    return s:markdown_spans(a:lines[l:start : -2], a:offset + l:start, 1)
endfunction

function! wplus#lsp#hover#content(contents, translate, filetype, server) abort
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
            let l:offset = len(l:content.lines)
            " The JSON server also returns schema descriptions as MarkedString arrays.
            let l:documentation = l:dict ? index(s:documentation_servers, a:server) >= 0
                \ : a:server ==# 'vscode-json-language-server' && type(a:contents) == v:t_list
            let l:bash_symbol = l:dict && a:filetype =~# '\m^\%(sh\|bash\|shellscript\)$'
                \ && get(l:lines, 0, '') =~# '\m^\%(Function\|Variable\|Keyword\): \*\*.\+\*\* - \*defined \%(on line [0-9]\+\|in .\+\)\*$'
            if l:bash_symbol
                let l:spans = s:bash_comment_spans(l:lines, l:offset)
            elseif l:dict && a:server ==# 'bash-language-server' && get(l:lines, 0, '') =~# '\m^``` *man$'
                let l:spans = s:bash_help_spans(l:lines, l:offset)
            else
                let l:spans = s:markdown_spans(l:lines, l:offset, l:has_typed_code || l:documentation)
            endif
            call extend(l:content.spans, l:spans)
        endif
        call extend(l:content.lines, l:lines)
    endfor
    return l:content
endfunction

" Some models wrap the JSON in a Markdown fence or add a sentence before it,
" so fall back to the bracketed span before giving up.
function! s:decode_translations(response) abort
    try
        let l:parsed = json_decode(a:response)
    catch /^Vim\%((\a\+)\)\=:E/
        let l:parsed = v:null
    endtry
    if type(l:parsed) == v:t_list || type(l:parsed) == v:t_dict
        return l:parsed
    endif
    for [l:open, l:close] in [['[', ']'], ['{', '}']]
        let l:start = stridx(a:response, l:open)
        let l:end = strridx(a:response, l:close)
        if l:start < 0 || l:end <= l:start | continue | endif
        try
            let l:parsed = json_decode(strpart(a:response, l:start, l:end - l:start + 1))
        catch /^Vim\%((\a\+)\)\=:E/
            continue
        endtry
        if type(l:parsed) == v:t_list || type(l:parsed) == v:t_dict
            return l:parsed
        endif
    endfor
    return v:null
endfunction

" Models drift on the number of array items, so the request asks for an index
" keyed object. An array reply is still accepted when it matches exactly.
function! s:replacements(translated, spans) abort
    if type(a:translated) == v:t_list
        return len(a:translated) == len(a:spans) ? a:translated : []
    endif
    let l:out = []
    for l:i in range(len(a:spans))
        let l:value = get(a:translated, string(l:i), v:null)
        if type(l:value) != v:t_string
            return []
        endif
        call add(l:out, l:value)
    endfor
    return l:out
endfunction

function! wplus#lsp#hover#apply(lines, spans, offset, response) abort
    let l:translated = s:decode_translations(a:response)
    if type(l:translated) != v:t_list && type(l:translated) != v:t_dict
        return []
    endif
    let l:translated = s:replacements(l:translated, a:spans)
    if len(l:translated) != len(a:spans)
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
