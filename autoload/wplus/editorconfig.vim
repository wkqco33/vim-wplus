" wplus/editorconfig.vim — Lightweight built-in .editorconfig parser and applier

if exists('g:autoloaded_wplus_editorconfig') | finish | endif
let g:autoloaded_wplus_editorconfig = 1

function! wplus#editorconfig#parse(lines) abort
    let l:root = 0
    let l:sections = []
    let l:cur = {}

    for l:raw in a:lines
        let l:line = trim(l:raw)
        if empty(l:line) || l:line[0] ==# '#' || l:line[0] ==# ';'
            continue
        endif
        if l:line =~# '\m^\[.\+\]$'
            if !empty(l:cur)
                call add(l:sections, l:cur)
            endif
            let l:cur = {'glob': l:line[1:-2], 'props': {}}
            continue
        endif
        let l:eq = stridx(l:line, '=')
        if l:eq <= 0
            continue
        endif
        let l:k = tolower(trim(strpart(l:line, 0, l:eq)))
        let l:v = tolower(trim(strpart(l:line, l:eq + 1)))
        if empty(l:cur)
            if l:k ==# 'root' && l:v ==# 'true'
                let l:root = 1
            endif
        else
            let l:cur.props[l:k] = l:v
        endif
    endfor

    if !empty(l:cur)
        call add(l:sections, l:cur)
    endif
    return {'root': l:root, 'sections': l:sections}
endfunction

function! s:glob_to_regex(pat) abort
    let l:out = ''
    let l:i = 0
    let l:len = strlen(a:pat)
    while l:i < l:len
        let l:c = a:pat[l:i]
        if l:c ==# '*'
            if l:i + 2 < l:len && a:pat[l:i : l:i + 2] ==# '**/'
                let l:out .= '\%(.*/\)\?'
                let l:i += 3
                continue
            elseif l:i + 1 < l:len && a:pat[l:i + 1] ==# '*'
                let l:out .= '.*'
                let l:i += 2
                continue
            endif
            let l:out .= '[^/]*'
        elseif l:c ==# '?'
            let l:out .= '[^/]'
        elseif l:c ==# '{'
            let l:close = stridx(a:pat, '}', l:i + 1)
            if l:close > l:i
                let l:inner = strpart(a:pat, l:i + 1, l:close - l:i - 1)
                let l:alts = map(split(l:inner, '\m,', 1), 's:glob_to_regex(v:val)')
                let l:out .= '\%(' . join(l:alts, '\|') . '\)'
                let l:i = l:close + 1
                continue
            endif
            let l:out .= '\{'
        elseif l:c ==# '['
            let l:close = stridx(a:pat, ']', l:i + 1)
            if l:close > l:i
                let l:cls = strpart(a:pat, l:i + 1, l:close - l:i - 1)
                if !empty(l:cls) && l:cls[0] ==# '!'
                    let l:cls = '^' . strpart(l:cls, 1)
                endif
                let l:out .= '[' . l:cls . ']'
                let l:i = l:close + 1
                continue
            endif
            let l:out .= '\['
        elseif stridx('.^$+\~()', l:c) >= 0
            let l:out .= '\' . l:c
        else
            let l:out .= l:c
        endif
        let l:i += 1
    endwhile
    return l:out
endfunction

function! wplus#editorconfig#match(glob, relpath) abort
    if empty(a:glob) || empty(a:relpath) | return 0 | endif
    let l:pat = substitute(a:glob, '\m^/', '', '')
    let l:rel = substitute(substitute(a:relpath, '\m\\', '/', 'g'), '\m^/', '', '')
    let l:target = stridx(l:pat, '/') >= 0 ? l:rel : fnamemodify(l:rel, ':t')
    let l:regex = '\m^' . s:glob_to_regex(l:pat) . '$'
    return l:target =~# l:regex
endfunction

function! wplus#editorconfig#resolve(filepath) abort
    let l:abs = fnamemodify(a:filepath, ':p')
    if empty(l:abs) | return {} | endif
    let l:layers = []
    let l:dir = fnamemodify(l:abs, ':h')
    let l:prev = ''
    while l:dir !=# l:prev
        let l:ec = l:dir . '/.editorconfig'
        if filereadable(l:ec)
            let l:parsed = wplus#editorconfig#parse(readfile(l:ec))
            call insert(l:layers, {'dir': l:dir, 'sections': l:parsed.sections})
            if l:parsed.root
                break
            endif
        endif
        let l:prev = l:dir
        let l:dir = fnamemodify(l:dir, ':h')
    endwhile

    let l:props = {}
    for l:layer in l:layers
        let l:rel = wplus#util#relpath(l:layer.dir, l:abs)
        for l:sec in l:layer.sections
            if wplus#editorconfig#match(l:sec.glob, l:rel)
                call extend(l:props, l:sec.props, 'force')
            endif
        endfor
    endfor
    return l:props
endfunction

function! wplus#editorconfig#apply(...) abort
    let l:buf = a:0 >= 1 && a:1 > 0 ? a:1 : bufnr('%')
    if l:buf != bufnr('%') || &buftype !=# '' || get(b:, 'wplus_largefile', 0)
        return
    endif
    let l:file = expand('%:p')
    if empty(l:file) | return | endif

    let l:props = wplus#editorconfig#resolve(l:file)
    if empty(l:props) | return | endif

    if has_key(l:props, 'tab_width')
        let l:tw = str2nr(l:props.tab_width)
        if l:tw > 0
            let &l:tabstop = l:tw
        endif
    endif
    if has_key(l:props, 'indent_style')
        if l:props.indent_style ==# 'space'
            setlocal expandtab
        elseif l:props.indent_style ==# 'tab'
            setlocal noexpandtab
        endif
    endif
    if has_key(l:props, 'indent_size')
        if l:props.indent_size ==# 'tab'
            let &l:shiftwidth = &l:tabstop
            let &l:softtabstop = &l:tabstop
        else
            let l:sz = str2nr(l:props.indent_size)
            if l:sz > 0
                let &l:shiftwidth = l:sz
                let &l:softtabstop = l:sz
                if !has_key(l:props, 'tab_width') && get(l:props, 'indent_style', '') ==# 'tab'
                    let &l:tabstop = l:sz
                endif
            endif
        endif
    endif
    if has_key(l:props, 'end_of_line') && &modifiable
        let l:ff = {'lf': 'unix', 'crlf': 'dos', 'cr': 'mac'}
        if has_key(l:ff, l:props.end_of_line) && &l:fileformat !=# l:ff[l:props.end_of_line]
            let &l:fileformat = l:ff[l:props.end_of_line]
        endif
    endif
    if has_key(l:props, 'max_line_length')
        let l:ml = l:props.max_line_length ==# 'off' ? 0 : str2nr(l:props.max_line_length)
        if l:ml >= 0
            let &l:textwidth = l:ml
        endif
    endif
    if has_key(l:props, 'insert_final_newline')
        if l:props.insert_final_newline ==# 'true'
            setlocal fixendofline
        elseif l:props.insert_final_newline ==# 'false'
            setlocal nofixendofline
        endif
    endif
    if has_key(l:props, 'trim_trailing_whitespace')
        let b:wplus_ec_trim_trailing = (l:props.trim_trailing_whitespace ==# 'true') ? 1 : 0
    endif
endfunction

function! s:trim_trailing() abort
    if !get(b:, 'wplus_ec_trim_trailing', 0) || !&modifiable || get(b:, 'wplus_largefile', 0)
        return
    endif
    let l:view = winsaveview()
    silent! keeppatterns %s/\m\s\+$//e
    call winrestview(l:view)
endfunction

function! wplus#editorconfig#setup() abort
    command! WeditorconfigReload call wplus#editorconfig#apply()

    augroup WplusEditorConfig
        autocmd!
        autocmd BufReadPost,BufNewFile * call wplus#editorconfig#apply()
        autocmd BufWritePre * call s:trim_trailing()
    augroup END
endfunction
