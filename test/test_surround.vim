" test_surround.vim — delete/change surrounding characters.
"
" The pair table stores what to *insert* (the open-bracket triggers add padding:
" ys( gives "( x )"), but matching against buffer text must use the bare
" one-character delimiters. Conflating the two broke ds/cs on every bracket.

function! s:buf(text, col) abort
    enew!
    setlocal buftype=nofile noswapfile
    call setline(1, a:text)
    call cursor(1, a:col)
endfunction

function! Test_surround_behavior() abort
call wplus#surround#setup()

" ── delete surrounding ────────────────────────────────────────────────────

" cursor on 'bar' inside foo(bar)
call s:buf('foo(bar)', 6)
call feedkeys("ds)", 'x')
call assert_equal('foobar', getline(1), 'ds) removes both parens')

call s:buf('foo(bar)', 6)
call feedkeys("ds(", 'x')
call assert_equal('foobar', getline(1), 'ds( removes both parens')

call s:buf('foo[bar]', 6)
call feedkeys("ds]", 'x')
call assert_equal('foobar', getline(1), 'ds] removes both brackets')

call s:buf('foo{bar}', 6)
call feedkeys("ds}", 'x')
call assert_equal('foobar', getline(1), 'ds} removes both braces')

call s:buf('say "hello" now', 7)
call feedkeys('ds"', 'x')
call assert_equal('say hello now', getline(1), 'ds" removes both quotes')

" ── change surrounding ────────────────────────────────────────────────────
" Regression: this advanced by len(close) where close was the padded ' )',
" consuming one character too many and eating the char after the delimiter.

call s:buf('foo(bar)', 6)
call feedkeys('cs)"', 'x')
call assert_equal('foo"bar"', getline(1), 'cs)" swaps parens for quotes')

call s:buf('say "hello" now', 7)
call feedkeys("cs\"'", 'x')
call assert_equal("say 'hello' now", getline(1), "cs\"' swaps double for single quotes")

call s:buf('foo[bar]', 6)
call feedkeys('cs])', 'x')
call assert_equal('foo(bar)', getline(1), 'cs]) swaps brackets for parens, unpadded')

" A trailing character after the closing delimiter must survive.
call s:buf('foo(bar)X', 6)
call feedkeys('cs)]', 'x')
call assert_equal('foo[bar]X', getline(1), 'cs does not consume the char after the closer')

" ── no-op trigger removed ─────────────────────────────────────────────────
" 't' used to map to ['', ''], so dst/cst silently did nothing. With the entry
" gone it falls through to the [char, char] default rather than misbehaving.

call s:buf('foo(bar)', 6)
let s:before = getline(1)
call feedkeys('dst', 'x')
call assert_equal(s:before, getline(1), 'dst does not corrupt the line')

" ── column-1 delimiter regression ([: -1] slice bug) ──────────────────────
call s:buf('(bar)', 2)
call feedkeys("ds)", 'x')
call assert_equal('bar', getline(1), 'ds) at column 1 removes parens without duplicating line')

call s:buf('(bar)', 2)
call feedkeys('cs)"', 'x')
call assert_equal('"bar"', getline(1), 'cs)" at column 1 swaps parens for quotes without duplicating line')

call s:buf('hello', 1)
call feedkeys("ve\<Space>vs\"", 'x')
call assert_equal('"hello"', getline(1), '<leader>vs" at column 1 surrounds word without duplicating line')

" ── multibyte UTF-8 surrounding ───────────────────────────────────────────
call s:buf('가나다', 1)
call feedkeys("ve\<Space>vs\"", 'x')
call assert_equal('"가나다"', getline(1), '<leader>vs" surrounds multibyte UTF-8 text cleanly')

call s:buf('"가나다"', 4)
call feedkeys('cs"''', 'x')
call assert_equal("'가나다'", getline(1), 'cs swaps quotes around multibyte UTF-8 text cleanly')

call s:buf('"가나다"', 4)
call feedkeys('ds"', 'x')
call assert_equal('가나다', getline(1), 'ds removes quotes around multibyte UTF-8 text cleanly')

" ── ys{motion}{char} and namespaced whole-line surround ───────────────────
call s:buf('hello world', 1)
call feedkeys('ysiw"', 'x')
call assert_equal('"hello" world', getline(1), 'ysiw" surrounds word under cursor')

call s:buf('    hello world', 5)
call feedkeys("\<Space>ys)", 'x')
call assert_equal('    (hello world)', getline(1), '<leader>ys) surrounds entire line preserving indentation')

" ── Edge cases: Esc cancel, opening quote cursor, multiline ysj", nomodifiable ──
call s:buf('hello', 1)
call feedkeys("ysiw\<Esc>", 'x')
call assert_equal('hello', getline(1), 'Pressing Esc during ys must cancel without inserting ^[')

call s:buf('"a" "b"', 5)
call feedkeys('ds"', 'x')
call assert_equal('"a" b', getline(1), 'ds" on opening quote of second string must unwrap second string, not merge')

call s:buf("line1\nline2", 1)
call setline(1, ['line1', 'line2'])
call cursor(1, 1)
call feedkeys('ysj"', 'x')
call assert_equal(['"line1"', '"line2"'], getline(1, '$'), 'ysj" should surround all lines in the linewise motion')

call s:buf('"locked"', 3)
setlocal nomodifiable
call feedkeys('ds"', 'x')
call assert_equal('"locked"', getline(1), 'nomodifiable buffer must skip surround edits without E21')

bwipeout!
endfunction
