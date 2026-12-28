" wplus/surround.vim — bracket/quote manipulation (replaces vim-surround)
" Mappings:
"   ys{motion}{char}  — surround motion with char
"   <leader>ys{char}  — surround current line
"   cs{old}{char}     — change surrounding
"   ds{char}          — delete surrounding
"   <leader>vs{char}  — surround Visual selection

if exists('g:autoloaded_wplus_surround') | finish | endif
let g:autoloaded_wplus_surround = 1

" Pair table: trigger char → [open, close] as *inserted*.
"
" The opening-bracket triggers insert padding ( ys( → "( x )" ) while the
" closing-bracket triggers do not ( ys) → "(x)" ). That padding must never reach
" the matching code -- use s:bare_pair() there. 't' (HTML tag) used to map to
" ['',''], which made yst/cst/dst silently do nothing; an absent entry at least
" falls through to the [char, char] default.
let s:pairs = {
    \ '(':  ['( ', ' )'],  ')':  ['(',  ')'],
    \ '[':  ['[ ', ' ]'],  ']':  ['[',  ']'],
    \ '{':  ['{ ', ' }'],  '}':  ['{',  '}'],
    \ '<':  ['<',  '>'],   '>':  ['<',  '>'],
    \ '"':  ['"',  '"'],
    \ "'":  ["'",  "'"],
    \ '`':  ['`',  '`'],
    \ }

" ── helpers ───────────────────────────────────────────────────────────────

function! s:get_pair(char) abort
    return get(s:pairs, a:char, [a:char, a:char])
endfunction

" The delimiters to *match* against buffer text: single characters, with the
" cosmetic padding from s:pairs stripped.
"
" Matching used to run against the padded forms, so searchpairpos() looked for
" the two-character sequence "( " and missed every "foo(bar)", while
" s:change_surround() advanced by len(' )') == 2 and ate one character too many.
function! s:bare_pair(char) abort
    let [l:open, l:close] = s:get_pair(a:char)
    return [trim(l:open), trim(l:close)]
endfunction

function! s:read_char() abort
    let l:c = getcharstr()
    if empty(l:c) || l:c ==# "\<Esc>" || l:c ==# "\<C-c>" || char2nr(l:c) == 128
        return ''
    endif
    return l:c
endfunction

function! s:find_surrounding(char) abort
    " Returns [open_line, open_col, close_line, close_col] (1-indexed) or []
    let [open, close] = s:bare_pair(a:char)
    " For symmetric chars (quotes, backtick) search on current line
    if open ==# close
        let l:line = getline('.')
        let l:col0 = col('.') - 1  " 0-indexed byte offset
        let l:at_ch = matchstr(l:line, '\m.', l:col0)
        if l:at_ch ==# open
            let l:before = strpart(l:line, 0, l:col0)
            let l:cnt = count(split(l:before, '\m\zs'), open)
            if l:cnt % 2 == 0
                " Cursor is on opening quote: find closing quote to the right
                let l:next = stridx(l:line, close, l:col0 + strlen(l:at_ch))
                return l:next != -1 ? [line('.'), l:col0 + 1, line('.'), l:next + 1] : []
            else
                " Cursor is on closing quote: find opening quote to the left
                let l:prev = strridx(l:before, open)
                return l:prev != -1 ? [line('.'), l:prev + 1, line('.'), l:col0 + 1] : []
            endif
        endif
        let l:start = strridx(strpart(l:line, 0, l:col0), open)
        if l:start == -1 | return [] | endif
        let l:end = stridx(l:line, close, l:col0)
        if l:end == -1 | return [] | endif
        return [line('.'), l:start + 1, line('.'), l:end + 1]
    endif
    " Asymmetric pairs: use searchpairpos().
    " \V (very nomagic) so bracket delimiters are matched literally -- escaping
    " only \ and / left '[' to open a regex character class, which made ds]/cs]
    " and friends silently find nothing.
    let l:o = '\V' . escape(open, '\')
    let l:c = '\V' . escape(close, '\')
    let open_pos  = searchpairpos(l:o, '', l:c, 'bnW')
    let close_pos = searchpairpos(l:o, '', l:c, 'nW')
    if open_pos == [0, 0] || close_pos == [0, 0] | return [] | endif
    return [open_pos[0], open_pos[1], close_pos[0], close_pos[1]]
endfunction

function! s:char_byte_len(str, byte_idx) abort
    if a:byte_idx < 0 || a:byte_idx >= strlen(a:str)
        return 0
    endif
    return max([1, strlen(matchstr(a:str, '\m.', a:byte_idx))])
endfunction

function! s:delete_surround(char) abort
    let [l:open, l:close] = s:bare_pair(a:char)
    let l:pos = s:find_surrounding(l:open ==# l:close ? l:open : l:open)
    if empty(l:pos) | return | endif
    let [l:ol, l:oc, l:cl, l:cc] = l:pos
    " Delete close first (so positions don't shift)
    let l:cline = getline(l:cl)
    let l:clen = s:char_byte_len(l:cline, l:cc - 1)
    call setline(l:cl, strpart(l:cline, 0, l:cc - 1) . strpart(l:cline, l:cc - 1 + l:clen))
    let l:oline = getline(l:ol)
    let l:olen = s:char_byte_len(l:oline, l:oc - 1)
    call setline(l:ol, strpart(l:oline, 0, l:oc - 1) . strpart(l:oline, l:oc - 1 + l:olen))
endfunction

function! s:change_surround(old, new) abort
    let [l:open, l:close] = s:bare_pair(a:old)
    let [l:nopen, l:nclose] = s:get_pair(a:new)
    let l:pos = s:find_surrounding(l:open ==# l:close ? l:open : l:open)
    if empty(l:pos) | return | endif
    let [l:ol, l:oc, l:cl, l:cc] = l:pos
    " Replace close first so the open position stays valid.
    let l:cline = getline(l:cl)
    let l:clen = s:char_byte_len(l:cline, l:cc - 1)
    call setline(l:cl, strpart(l:cline, 0, l:cc - 1) . l:nclose . strpart(l:cline, l:cc - 1 + l:clen))
    let l:oline = getline(l:ol)
    let l:olen = s:char_byte_len(l:oline, l:oc - 1)
    call setline(l:ol, strpart(l:oline, 0, l:oc - 1) . l:nopen . strpart(l:oline, l:oc - 1 + l:olen))
endfunction

function! s:surround_range(sl, sc, el, ec, char) abort
    " Insert close then open so line numbers don't shift when on same line.
    let [l:open, l:close] = s:get_pair(a:char)
    let l:eline = getline(a:el)
    let l:elen = s:char_byte_len(l:eline, a:ec - 1)
    let l:end_after = a:ec - 1 + l:elen
    call setline(a:el, strpart(l:eline, 0, l:end_after) . l:close . strpart(l:eline, l:end_after))
    let l:sline = getline(a:sl)
    call setline(a:sl, strpart(l:sline, 0, a:sc - 1) . l:open . strpart(l:sline, a:sc - 1))
endfunction

" ── operator (for ys) ─────────────────────────────────────────────────────

let s:pending_char = ''

function! s:surround_line(lnum, char) abort
    let l:line = getline(a:lnum)
    let l:indent = matchstr(l:line, '\m^\s*')
    let [l:open, l:close] = s:get_pair(a:char)
    call setline(a:lnum, l:indent . l:open . trim(l:line) . l:close)
endfunction

function! wplus#surround#operator(type) abort
    if !&modifiable | return | endif
    let l:char = s:pending_char
    let s:pending_char = ''
    if empty(l:char)
        let l:char = s:read_char()
    endif
    if empty(l:char) | return | endif
    if a:type ==# 'line'
        let l:sl = line("'[")
        let l:el = line("']")
        for l:ln in range(l:sl, l:el)
            call s:surround_line(l:ln, l:char)
        endfor
    else
        let [l:sl, l:sc] = [line("'["), col("'[")]
        let [l:el, l:ec] = [line("']"), col("']")]
        call s:surround_range(l:sl, l:sc, l:el, l:ec, l:char)
    endif
    silent! call wplus#repeat#set("\<Plug>WplusSurroundYss" . l:char, v:count1)
endfunction

function! wplus#surround#yss() abort
    if !&modifiable | return | endif
    let l:char = s:read_char()
    if empty(l:char) | return | endif
    call s:surround_line(line('.'), l:char)
    silent! call wplus#repeat#set("\<Plug>WplusSurroundYss" . l:char, v:count1)
endfunction

function! wplus#surround#ys_await() abort
    set operatorfunc=wplus#surround#operator
    return 'g@'
endfunction

" ── visual surround (S) ───────────────────────────────────────────────────

function! wplus#surround#visual(char) abort
    if !&modifiable || empty(a:char) | return | endif
    let [sl, sc] = [line("'<"), col("'<")]
    let [el, ec] = [line("'>"), col("'>")]
    call s:surround_range(sl, sc, el, ec, a:char)
endfunction

function! wplus#surround#visual_await() abort
    if !&modifiable | return | endif
    let l:char = s:read_char()
    if empty(l:char) | return | endif
    call wplus#surround#visual(l:char)
endfunction

" ── delete/change surround ────────────────────────────────────────────────

function! wplus#surround#ds() abort
    if !&modifiable | return | endif
    let l:char = s:read_char()
    if empty(l:char) | return | endif
    call s:delete_surround(l:char)
    silent! call wplus#repeat#set("\<Plug>WplusSurroundDs" . l:char, v:count1)
endfunction

function! wplus#surround#cs() abort
    if !&modifiable | return | endif
    let l:old = s:read_char()
    if empty(l:old) | return | endif
    let l:new = s:read_char()
    if empty(l:new) | return | endif
    call s:change_surround(l:old, l:new)
    silent! call wplus#repeat#set("\<Plug>WplusSurroundCs" . l:old . l:new, v:count1)
endfunction

" ── setup ─────────────────────────────────────────────────────────────────

function! wplus#surround#setup() abort
    " ys{motion}{char}
    nnoremap <silent> ys  :set operatorfunc=wplus#surround#operator<CR>g@
    " Namespaced whole-line / Visual mappings avoid native/prefix collisions.
    nnoremap <silent> <Plug>WplusSurroundYss :<C-u>call wplus#surround#yss()<CR>
    nnoremap <silent> <Plug>WplusSurroundDs  :<C-u>call wplus#surround#ds()<CR>
    nnoremap <silent> <Plug>WplusSurroundCs  :<C-u>call wplus#surround#cs()<CR>
    nnoremap <silent> <leader>ys :<C-u>call wplus#surround#yss()<CR>
    " ds{char}
    nnoremap <silent> ds  :call wplus#surround#ds()<CR>
    " cs{old}{new}
    nnoremap <silent> cs  :call wplus#surround#cs()<CR>
    xnoremap <silent> <leader>vs :<C-u>call wplus#surround#visual_await()<CR>
endfunction
