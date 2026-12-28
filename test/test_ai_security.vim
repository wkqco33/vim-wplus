" test/test_ai_security.vim — AI sensitive-file/content guards and hover security

let s:test_last_prompt = ''

function! s:capture_prompt(prompt, ...) abort
    let s:test_last_prompt = a:prompt
endfunction

function! Test_ai_blocks_sensitive_context() abort
    call wplus#ai#setup()
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0
    call assert_true(wplus#ai#_test_is_sensitive("api_key = 'abcdefghijklmnop'"), 'Credential-like assignments must be blocked')
    call assert_true(wplus#ai#_test_is_sensitive("-----BEGIN PRIVATE KEY-----\nbase64-secret-material\n-----END PRIVATE KEY-----"), 'Private keys must be blocked')
    let g:wplus_ai_allow_sensitive_context = 1
    call assert_false(wplus#ai#_test_is_sensitive("api_key = 'allowed-by-explicit-override'"), 'Explicit override should be honored')
    let g:wplus_ai_allow_sensitive_context = 0
    call assert_false(wplus#ai#_test_is_sensitive("let g:wplus_ai_api_key = ''               \" API 키 필수 설정"), 'Empty quotes with inline comments must not be blocked')
    call assert_false(wplus#ai#_test_is_sensitive("let g:wplus_ai_api_key = $OPENAI_API_KEY  \" 환경 변수 권장"), 'Environment variable references with comments must not be blocked')
    call assert_false(wplus#ai#_test_is_sensitive("g:wplus_ai_api_key\nAuthorization: Bearer ollama\nsecret-api-key-12345"), 'Documentation/config references must not be blocked')
    unlet! g:wplus_ai_allow_sensitive_context
endfunction

function! Test_ai_blocks_common_credential_formats() abort
    call wplus#ai#setup()
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0

    for l:secret in [
        \ 'aws_access_key_id = AKIA1234567890ABCDEF',
        \ 'api_key = ghp_abcdefghijklmnopqrstuvwxyz0123456789',
        \ 'api_key = github_pat_abcdefghijklmnopqrstuvwxyz0123456789',
        \ ]
        call assert_true(wplus#ai#_test_is_sensitive(l:secret), 'Credential format must be blocked: ' . l:secret)
    endfor
endfunction

function! Test_ai_allows_safe_secret_references_when_protection_is_enabled() abort
    call wplus#ai#setup()
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0

    call assert_false(wplus#ai#_test_is_sensitive("let g:wplus_ai_api_key = ''"), 'Empty values are not secrets')
    call assert_false(wplus#ai#_test_is_sensitive('api_key = $OPENAI_API_KEY'), 'Environment references are safe')
    call assert_false(wplus#ai#_test_is_sensitive('api_key = config.api_key'), 'Member references are safe')
endfunction

function! Test_ai_is_sensitive_file() abort
    call wplus#ai#setup()
    call assert_true(wplus#ai#security#is_sensitive_file('.env'), '.env must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('.env.prod'), '.env.* must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('server.key'), '*.key must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('cert.pem'), '*.pem must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('id_rsa.key'), 'key file must be recognized as sensitive')
    call assert_true(wplus#ai#security#is_sensitive_file('path/to/.env.local'), 'relative path to sensitive file must be detected')
    call assert_false(wplus#ai#security#is_sensitive_file('main.rs'), 'normal source files must not be blocked')
    call assert_false(wplus#ai#security#is_sensitive_file('config.go'), 'config.go must not be blocked')
    call assert_false(wplus#ai#security#is_sensitive_file('tokenizer.py'),
        \ 'Source files with token in the name must not be blocked by substring patterns')
    call assert_false(wplus#ai#security#is_sensitive_file('secrets.py'),
        \ 'Source files with secret in the name must not be blocked by substring patterns')
    call assert_false(wplus#ai#security#is_sensitive_file('credentials.py'),
        \ 'Source files with credential in the name must not be blocked by substring patterns')
    call assert_true(wplus#ai#security#is_sensitive_file('id_rsa'),
        \ 'Built-in private key names must still be blocked')
endfunction

function! Test_ai_commit_blocks_staged_sensitive_file() abort
    call wplus#ai#setup()
    let s:test_last_prompt = ''
    call wplus#ai#_test_set_send_interceptor(function('s:capture_prompt'))

    " Paths with spaces or separators must be checked as file paths, not parsed
    " from the human-readable `git diff --stat` layout.
    let l:paths = ['src/main.rs', 'config with | delimiter/.env']
    call wplus#ai#_test_on_commit_paths_done('/dummy', l:paths)
    call assert_equal('', s:test_last_prompt, 'AI request must be blocked when staged changes contain sensitive files')

    call wplus#ai#_test_clear_send_interceptor()
endfunction

function! Test_ai_security_blocks_quoted_json_literals_and_symlinks() abort
    call wplus#ai#setup()
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0

    " Quoted JSON/YAML/TOML keys and quoted secrets with dots/underscores/brackets
    call assert_true(wplus#ai#_test_is_sensitive('{"api_key": "abcdefghijklmnop"}'),
        \ 'JSON quoted api_key assignment must be blocked')
    call assert_true(wplus#ai#_test_is_sensitive("'password': 'MySecret[2026]!'"),
        \ 'Single-quoted key and bracketed password literal must be blocked')
    let l:jwt_like = 'eyJ' . repeat('a', 12) . '.' . repeat('b', 12) . '.' . repeat('c', 12)
    call assert_true(wplus#ai#_test_is_sensitive('access_token = "' . l:jwt_like . '"'),
        \ 'Quoted JWT-shaped literal with dots must not be mistaken for member access')
    call assert_true(wplus#ai#_test_is_sensitive('secret_key = "sk_live_' . repeat('x', 16) . '"'),
        \ 'Quoted snake_case-shaped secret literal must be blocked')

    " Truncated private key (missing END line) and PGP private key
    call assert_true(wplus#ai#_test_is_sensitive("-----BEGIN RSA PRIVATE KEY-----\nMIIEowIBAAKCAQEA"),
        \ 'Truncated private key header without END footer must still be blocked')
    call assert_true(wplus#ai#_test_is_sensitive("-----BEGIN PGP PRIVATE KEY BLOCK-----\nVersion: GnuPG"),
        \ 'PGP private key header must be blocked')

    " Standalone token without assignment keyword
    call assert_true(wplus#ai#_test_is_sensitive('export const t = "ghp_' . repeat('a', 24) . '"'),
        \ 'Standalone GitHub token must be blocked even without api_key keyword')

    " Case-insensitive sensitive filenames and symlink resolution
    call assert_true(wplus#ai#security#is_sensitive_file('.ENV.LOCAL'),
        \ 'Uppercase .ENV.LOCAL must be detected as sensitive')
    if has('unix')
        let l:dir = tempname()
        call mkdir(l:dir, 'p')
        let l:target = l:dir . '/.env'
        let l:link = l:dir . '/notes.txt'
        call writefile(['OK=1'], l:target)
        call system('ln -s ' . shellescape(l:target) . ' ' . shellescape(l:link))
        try
            call assert_true(wplus#ai#security#is_sensitive_file(l:link),
                \ 'Symlink pointing to .env must be blocked')
        finally
            call delete(l:dir, 'rf')
        endtry
    endif
endfunction

function! Test_ai_hover_guard_allows_source_files_but_blocks_secrets() abort
    call wplus#ai#setup()
    let l:saved_name = bufname('%')
    let l:saved_patterns = copy(g:wplus_ai_sensitive_files)
    let l:saved_block = get(g:, 'wplus_ai_block_sensitive_context', 1)
    let l:saved_allow = get(g:, 'wplus_ai_allow_sensitive_context', 0)
    let g:wplus_ai_block_sensitive_context = 1
    let g:wplus_ai_allow_sensitive_context = 0
    try
        execute 'file ' . fnameescape(tempname() . '/tokenizer.py')
        call assert_false(wplus#ai#security#reject_sensitive('["Read the file."]', 'hover'),
            \ 'Hover translation must not be blocked by a source file name')
        call assert_false(wplus#ai#security#reject_sensitive('["Read the file."]'),
            \ 'Default AI requests must not be blocked by a source file name')
        call assert_true(wplus#ai#security#reject_sensitive('["api_key = ''abcdefghijklmnop''"]', 'hover'),
            \ 'Credential-like hover prose must stay blocked')
        execute 'file ' . fnameescape(tempname() . '/.env')
        call assert_true(wplus#ai#security#reject_sensitive('["Read the file."]', 'hover'),
            \ 'Secret file names must still block hover translation')
        call assert_true(wplus#ai#security#reject_sensitive('["Read the file."]'),
            \ 'Default requests keep the broader file path guard')
        call add(g:wplus_ai_sensitive_files, '*.sql')
        execute 'file ' . fnameescape(tempname() . '/schema.sql')
        call assert_true(wplus#ai#security#reject_sensitive('["Read the file."]', 'hover'),
            \ 'User extension patterns must still block hover translation')
    finally
        let g:wplus_ai_sensitive_files = l:saved_patterns
        let g:wplus_ai_block_sensitive_context = l:saved_block
        let g:wplus_ai_allow_sensitive_context = l:saved_allow
        if empty(l:saved_name)
            0file
        else
            execute 'file ' . fnameescape(l:saved_name)
        endif
    endtry
endfunction
