" test/test_markdown.vim — Hybrid Markdown browser preview tests

function! Test_markdown_setup_and_commands() abort
    call wplus#markdown#setup()
    call assert_equal(2, exists(':WmdPreview'))
    call assert_equal(2, exists(':WmdPreviewStop'))
    call assert_equal(2, exists(':WmdPreviewRefresh'))
    call assert_match('WmdPreview', maparg(g:mapleader . 'mp', 'n'))
endfunction

function! Test_markdown_to_html_blocks_and_inline() abort
    let l:lines = [
        \ '# Hello World',
        \ '',
        \ 'Paragraph with **bold**, *italic*, ~~strike~~, and `code <tag>`.',
        \ '',
        \ '```python',
        \ 'print("<script>xss</script>")',
        \ '```',
        \ '',
        \ '> Quoted line',
        \ '',
        \ '- [x] Done task',
        \ '- [ ] Open task',
        \ '',
        \ '1. First',
        \ '2. Second',
        \ '',
        \ '| Name | Score |',
        \ '| :--- | ---: |',
        \ '| Alice | 100 |',
        \ '',
        \ '---',
        \ ]
    let l:html = wplus#markdown#to_html(l:lines)

    call assert_match('<h1[^>]*>Hello World</h1>', l:html)
    call assert_match('<strong>bold</strong>', l:html)
    call assert_match('<em>italic</em>', l:html)
    call assert_match('<del>strike</del>', l:html)
    call assert_match('<code>code &lt;tag&gt;</code>', l:html)
    call assert_match('<pre><code class="language-python">', l:html)
    call assert_match('&lt;script&gt;xss&lt;/script&gt;', l:html)
    call assert_match('<blockquote>', l:html)
    call assert_match('type="checkbox" disabled checked', l:html)
    call assert_match('type="checkbox" disabled>', l:html)
    call assert_match('<ol>', l:html)
    call assert_match('<table>', l:html)
    call assert_match('style="text-align:right"', l:html)
    call assert_match('<hr>', l:html)
endfunction

function! Test_markdown_links_and_xss_sanitization() abort
    let l:lines = [
        \ '[Safe](https://example.com/a?x=1&y=2)',
        \ '[Unsafe](javascript:alert(1))',
        \ '![Alt text](images/pic.png)',
        \ '<script>alert(1)</script>',
        \ ]
    let l:html = wplus#markdown#to_html(l:lines)

    call assert_match('<a href="https://example.com/a?x=1&amp;y=2"', l:html)
    call assert_notmatch('javascript:', l:html)
    call assert_match('<img src="images/pic.png" alt="Alt text">', l:html)
    call assert_notmatch('<script>', l:html)
    call assert_match('&lt;script&gt;alert(1)&lt;/script&gt;', l:html)
endfunction

function! Test_markdown_render_document_static_and_live() abort
    let l:doc_static = wplus#markdown#render_document(['# Title'], {
        \ 'title': 'My <Doc>',
        \ 'base_href': 'file:///tmp/docs/',
        \ 'live': 0,
        \ 'theme': 'dark',
        \ })
    call assert_match('<!DOCTYPE html>', l:doc_static)
    call assert_match('<title>My &lt;Doc&gt;</title>', l:doc_static)
    call assert_match('<base href="file:///tmp/docs/">', l:doc_static)
    call assert_match('data-theme="dark"', l:doc_static)
    call assert_notmatch('/version', l:doc_static)

    let l:doc_live = wplus#markdown#render_document(['# Title'], {
        \ 'title': 'Live Doc',
        \ 'live': 1,
        \ 'theme': 'light',
        \ })
    call assert_match('/version', l:doc_live)
    call assert_match('data-theme="light"', l:doc_live)
endfunction

function! Test_markdown_static_preview_writes_html_and_stops() abort
    call wplus#markdown#setup()
    let l:opened = []
    call wplus#markdown#_test_set_opener(function('add', [l:opened]))

    let l:save_live = get(g:, 'wplus_markdown_live', 1)
    let l:save_backend = get(g:, 'wplus_markdown_backend', 'auto')
    let g:wplus_markdown_live = 0
    let g:wplus_markdown_backend = 'vim'

    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=markdown
    call setline(1, ['# Static Preview', '', 'Hello **vim-wplus**'])

    WmdPreview

    call assert_equal(1, len(l:opened))
    let l:target = l:opened[0]
    call assert_match('^file://.*\.html$', l:target)
    let l:path = substitute(l:target, '^file://', '', '')
    call assert_true(filereadable(l:path), 'Generated HTML file should exist')
    let l:content = join(readfile(l:path), "\n")
    call assert_match('<h1[^>]*>Static Preview</h1>', l:content)
    call assert_match('<strong>vim-wplus</strong>', l:content)

    WmdPreviewStop
    call assert_false(filereadable(l:path), 'Temp HTML file should be cleaned up on stop')

    let g:wplus_markdown_live = l:save_live
    let g:wplus_markdown_backend = l:save_backend
    call wplus#markdown#_test_set_opener(v:null)
    bwipeout!
endfunction

function! Test_markdown_requires_markdown_filetype_unless_bang() abort
    call wplus#markdown#setup()
    let l:opened = []
    call wplus#markdown#_test_set_opener(function('add', [l:opened]))

    let l:save_live = get(g:, 'wplus_markdown_live', 1)
    let g:wplus_markdown_live = 0

    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=python
    call setline(1, ['# Not markdown'])

    WmdPreview
    call assert_equal(0, len(l:opened), 'Should not open non-markdown buffer without bang')

    WmdPreview!
    call assert_equal(1, len(l:opened), 'Bang should force preview on non-markdown buffer')

    WmdPreviewStop
    let g:wplus_markdown_live = l:save_live
    call wplus#markdown#_test_set_opener(v:null)
    bwipeout!
endfunction

function! Test_markdown_backend_resolution_and_browser_cmd() abort
    let l:save_backend = get(g:, 'wplus_markdown_backend', 'auto')
    let l:save_browser = get(g:, 'wplus_markdown_browser', '')

    let g:wplus_markdown_backend = 'vim'
    call assert_equal('vim', wplus#markdown#_test_resolve_backend())

    let g:wplus_markdown_browser = 'firefox --new-tab'
    let l:cmd = wplus#markdown#browser_command('http://127.0.0.1:8080/')
    call assert_equal(['firefox', '--new-tab', 'http://127.0.0.1:8080/'], l:cmd)

    let g:wplus_markdown_backend = l:save_backend
    let g:wplus_markdown_browser = l:save_browser
endfunction

function! Test_markdown_open_browser_job_start_options() abort
    call wplus#markdown#setup()
    let l:save_live = get(g:, 'wplus_markdown_live', 1)
    let l:save_browser = get(g:, 'wplus_markdown_browser', '')
    let g:wplus_markdown_live = 0
    let g:wplus_markdown_browser = 'true'

    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=markdown
    call setline(1, ['# Job Start Test'])

    WmdPreview
    WmdPreviewStop

    let g:wplus_markdown_live = l:save_live
    let g:wplus_markdown_browser = l:save_browser
    bwipeout!
endfunction

function! Test_markdown_actions_palette_entries() abort
    call wplus#markdown#setup()
    call wplus#keys#setup()
    call wplus#markdown#stop()

    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile filetype=markdown
    let l:entries = wplus#keys#actions#entries()
    let l:preview = filter(copy(l:entries), 'v:val.name ==# "WmdPreview"')
    let l:stop = filter(copy(l:entries), 'v:val.name ==# "WmdPreviewStop"')
    call assert_equal(1, len(l:preview), 'WmdPreview should appear in <leader>? action palette')
    call assert_equal('', l:preview[0].reason, 'WmdPreview should be available on markdown buffer')
    call assert_equal('추천', l:preview[0].badge, 'WmdPreview should be recommended on markdown buffer')
    call assert_true(!empty(l:preview[0].keys), 'WmdPreview should display <leader>mp shortcut')
    call assert_equal(1, len(l:stop))
    call assert_equal('No active preview', l:stop[0].reason)

    setlocal filetype=python
    let l:entries_py = wplus#keys#actions#entries()
    let l:preview_py = filter(copy(l:entries_py), 'v:val.name ==# "WmdPreview"')
    call assert_equal('Markdown buffer required', l:preview_py[0].reason)

    bwipeout!
endfunction

function! Test_markdown_server_exits_on_stdin_eof() abort
    if !executable('python3')
        return
    endif
    let l:tmp = tempname()
    call mkdir(l:tmp, 'p', 0700)
    let l:srv = l:tmp . '/server.py'
    call writefile(wplus#markdown#_test_server_script(), l:srv)

    " Start server via sh that immediately closes stdin (< /dev/null -> EOF)
    let l:job = job_start(['python3', '-u', l:srv, l:tmp, l:tmp], {})
    let l:ch = job_getchannel(l:job)
    " Wait briefly for PORT output, then close stdin pipe to simulate Vim crash
    let l:tries = 0
    while l:tries < 20 && job_status(l:job) ==# 'run'
        sleep 50m
        if ch_status(l:ch) ==# 'open'
            break
        endif
        let l:tries += 1
    endwhile
    call ch_close_in(l:ch)

    let l:tries = 0
    while l:tries < 40 && job_status(l:job) ==# 'run'
        sleep 50m
        let l:tries += 1
    endwhile
    let l:status = job_status(l:job)
    if l:status ==# 'run'
        call job_stop(l:job)
    endif
    call assert_equal('dead', l:status, 'Server should exit automatically when stdin closes')
    call assert_false(isdirectory(l:tmp), 'Server should clean up tmp_dir on exit')
endfunction

function! Test_markdown_slugify_unicode_and_ascii_headings() abort
    let l:lines = [
        \ '# 변경 이력 (v1.3.2)',
        \ '## Hello_World - Test!',
        \ '### !!!',
        \ ]
    let l:html = wplus#markdown#to_html(l:lines)

    call assert_match('<h1 id="변경-이력-v132">', l:html)
    call assert_match('<h2 id="hello_world---test">', l:html)
    call assert_match('<h3 id="section">', l:html)
endfunction

function! Test_markdown_tilde_indented_fences_and_url_control_chars() abort
    let l:lines = [
        \ '~~~python',
        \ 'print("tilde")',
        \ '~~~',
        \ '',
        \ '  ```js',
        \ '  const x = 1;',
        \ '  ```',
        \ '',
        \ '[xss](java' . "\t" . 'script:alert(1))',
        \ ]
    let l:html = wplus#markdown#to_html(l:lines)

    call assert_match('<pre><code class="language-python">print(&quot;tilde&quot;)</code></pre>', l:html)
    call assert_match('<pre><code class="language-js">  const x = 1;</code></pre>', l:html)
    call assert_match('<a href="#" target="_blank"', l:html)
    call assert_notmatch('javascript:', l:html)
endfunction

function! Test_markdown_server_script_uses_mimetypes() abort
    let l:script = join(wplus#markdown#_test_server_script(), "\n")
    call assert_match('mimetypes', l:script, 'Python server should detect MIME types for svg/css assets')
endfunction
