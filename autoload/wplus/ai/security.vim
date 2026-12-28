" wplus/ai/security.vim — Credential blocking and text sanitization

if exists('g:autoloaded_wplus_ai_security') | finish | endif
let g:autoloaded_wplus_ai_security = 1

" Remove control characters before AI output is displayed or inserted. Keep
" newline and tab because they are meaningful in source code. AI output is
" untrusted input and must never be allowed to contain terminal/Vim controls.
function! wplus#ai#security#sanitize_text(content) abort
    let l:out = []
    for l:ch in split(a:content, '\m\zs')
        let l:n = char2nr(l:ch)
        if l:n == 9 || l:n == 10 || (l:n > 31 && l:n != 127)
            call add(l:out, l:ch)
        endif
    endfor
    return join(l:out, '')
endfunction

function! wplus#ai#security#clean_suggest_content(content) abort
    let l:txt = wplus#ai#security#sanitize_text(a:content)
    " Remove completed <think>...</think> and <thought>...</thought> tags
    let l:txt = substitute(l:txt, '\m<\%(think\|thought\)\_.\{-}</\%(think\|thought\)>', '', 'g')
    " Remove unclosed <think> or <thought> tags to the end
    let l:txt = substitute(l:txt, '\m<\%(think\|thought\)\_.*$', '', 'g')
    " Remove markdown code blocks
    let l:txt = substitute(l:txt, '\m```.*\n', '', 'g')
    let l:txt = substitute(l:txt, '\m```', '', 'g')
    " Chat models occasionally echo the prompt markers.
    let l:txt = substitute(l:txt, '\m\C<CURSOR>\|</\=CODE>', '', 'g')
    " Keep all response whitespace. A leading newline is often the actual
    " insertion point (for example when completing the next indented line),
    " and indentation must survive acceptance. Use trim() only for checks.
    " Some completion models emit the FIM/decorator marker by itself when
    " there is not enough context. It is not useful ghost text and can cause
    " the same one-character suggestion to be rendered repeatedly.
    if trim(l:txt) ==# '@' || empty(trim(l:txt))
        return ''
    endif
    return l:txt
endfunction

" Normalize chat-model output against the exact text surrounding the cursor.
" Chat fallback models often echo the current line or the first suffix line;
" leaving that echo in a ghost suggestion makes acceptance duplicate code.
function! wplus#ai#security#trim_suggest_content(content, suffix, prefix) abort
    let l:txt = wplus#ai#security#clean_suggest_content(a:content)
    if empty(l:txt)
        return ''
    endif

    let l:prefix_tail = matchstr(a:prefix, '\m[^\n]*$')
    let l:prefix_indent = matchstr(l:prefix_tail, '\m^\s*')
    let l:prefix_code = substitute(l:prefix_tail, '\m^\s*', '', '')
    if !empty(l:prefix_code) && strpart(l:txt, 0, strlen(l:prefix_indent . l:prefix_code)) ==# l:prefix_indent . l:prefix_code
        let l:txt = strpart(l:txt, strlen(l:prefix_indent . l:prefix_code))
    elseif !empty(l:prefix_code) && strpart(l:txt, 0, strlen(l:prefix_code)) ==# l:prefix_code
        let l:txt = strpart(l:txt, strlen(l:prefix_code))
    elseif !empty(trim(l:prefix_tail)) && strpart(l:txt, 0, strlen(l:prefix_tail)) ==# l:prefix_tail
        let l:txt = strpart(l:txt, strlen(l:prefix_tail))
    endif

    if empty(trim(l:txt))
        return ''
    endif

    let l:suffix_lines = split(a:suffix, '\m\n', 1)
    let l:first_suffix = ''
    for l:line in l:suffix_lines
        if !empty(trim(l:line))
            let l:first_suffix = trim(l:line)
            break
        endif
    endfor
    if !empty(l:first_suffix)
        let l:lines = split(l:txt, '\m\n', 1)
        for l:i in range(0, len(l:lines) - 1)
            if trim(l:lines[l:i]) ==# l:first_suffix
                let l:lines = l:i > 0 ? l:lines[: l:i - 1] : []
                break
            endif
        endfor
        let l:txt = join(l:lines, "\n")
    endif
    return s:trim_suffix_overlap(l:txt, get(l:suffix_lines, 0, ''))
endfunction

" A single-line insertion often ends with the closing text that already
" follows the cursor (`foo(|)` -> `a, b)`). Accepting it would duplicate the
" closer, so drop the longest tail of the insertion that is a prefix of the
" rest of the current line.
function! s:trim_suffix_overlap(txt, line_suffix) abort
    if empty(a:line_suffix) || a:txt =~# '\m\n'
        return a:txt
    endif
    let l:max = min([strlen(a:txt), strlen(a:line_suffix)])
    let l:unbalanced = s:bracket_balance(a:txt) < 0
    for l:n in range(l:max, 1, -1)
        let l:tail = strpart(a:txt, strlen(a:txt) - l:n)
        if l:tail !=# strpart(a:line_suffix, 0, l:n)
            continue
        endif
        " `str(|)` + `len(users)`: the insertion's own `)` closes its own `(`,
        " so a closing bracket is only a duplicate when the insertion has
        " more closers than openers.
        if l:tail =~# '\m[])}]' && !l:unbalanced
            continue
        endif
        return strpart(a:txt, 0, strlen(a:txt) - l:n)
    endfor
    return a:txt
endfunction

" Openers minus closers over (), [] and {}.
function! s:bracket_balance(text) abort
    let l:opens = strlen(substitute(a:text, '\m[^([{]', '', 'g'))
    let l:closes = strlen(substitute(a:text, '\m[^])}]', '', 'g'))
    return l:opens - l:closes
endfunction

function! wplus#ai#security#clean_commit_message(content) abort
    let l:txt = wplus#ai#security#sanitize_text(a:content)
    " Remove completed <think>...</think> and <thought>...</thought> tags
    let l:txt = substitute(l:txt, '\m<\%(think\|thought\)\_.\{-}</\%(think\|thought\)>', '', 'g')
    " Remove unclosed <think> or <thought> tags to the end
    let l:txt = substitute(l:txt, '\m<\%(think\|thought\)\_.*$', '', 'g')
    " Remove markdown code blocks (e.g. ```gitcommit ... ```)
    let l:txt = substitute(l:txt, '\v^```%(gitcommit|text|markdown)?\s*\n', '', 'g')
    let l:txt = substitute(l:txt, '\v\n```\s*$', '', 'g')
    let l:txt = substitute(l:txt, '\m```', '', 'g')
    return trim(l:txt)
endfunction

let s:CREDENTIAL_KEY_RE = '\v\c["'']?%(api[_-]?key|secret[_-]?key|access[_-]?token|client[_-]?secret|private[_-]?key|password|aws_access_key_id|aws_secret_access_key)["'']?\s*[=:]'
let s:STANDALONE_TOKEN_RE = '\v%(<(AKIA|ASIA)[A-Z0-9]{16}>|<(gh[pousr]|github_pat)_[A-Za-z0-9_+]{20,}|<(glpat|xox[baprs]|sk-ant)-[A-Za-z0-9_-]{20,})'

" Match a file name or path against a single sensitive-file pattern.
" Pure substring patterns (*token*) are skipped: they also match ordinary
" source files such as tokenizer.py and would silently disable AI features.
function! s:matches_secret_file_pattern(text, pattern) abort
    if empty(a:pattern) || a:pattern =~# '\m^\*[^*]*\*$'
        return 0
    endif
    if exists('*glob2regpat')
        return a:text =~? glob2regpat(a:pattern)
    endif
    return tolower(a:text) ==# tolower(a:pattern)
endfunction

" Return true for files or content that should not be sent automatically to an
" AI provider. This is deliberately fail-closed for common credential files
" and strong secret assignments, while avoiding broad matches such as the word
" token in normal prose.
function! wplus#ai#security#is_sensitive_file(filepath) abort
    if !get(g:, 'wplus_ai_block_sensitive_context', 1)
        return 0
    endif
    if get(g:, 'wplus_ai_allow_sensitive_context', 0)
        return 0
    endif
    if empty(a:filepath)
        return 0
    endif
    let l:candidates = [a:filepath]
    let l:resolved = resolve(fnamemodify(a:filepath, ':p'))
    if !empty(l:resolved) && l:resolved !=# a:filepath
        call add(l:candidates, l:resolved)
    endif
    let l:path_patterns = filter(copy(get(g:, 'wplus_ai_sensitive_files', [])), 'stridx(v:val, "/") >= 0')
    for l:cand in l:candidates
        let l:name = fnamemodify(l:cand, ':t')
        if empty(l:name) || l:name ==# 'COMMIT_EDITMSG'
            continue
        endif
        if wplus#ai#security#is_secret_file_name(l:name)
            return 1
        endif
        for l:pattern in l:path_patterns
            if s:matches_secret_file_pattern(l:cand, l:pattern)
                return 1
            endif
        endfor
    endfor
    return 0
endfunction

function! wplus#ai#security#is_sensitive_content(text) abort
    if !get(g:, 'wplus_ai_block_sensitive_context', 1)
        return 0
    endif
    if get(g:, 'wplus_ai_allow_sensitive_context', 0)
        return 0
    endif
    for l:line in split(a:text, "\\m\n", 1)
        " Match private key envelopes even when truncated or PGP-armored
        if l:line =~? '\v-----BEGIN\s+%(RSA |EC |OPENSSH |DSA |PGP )?PRIVATE KEY'
            return 1
        endif
        if l:line =~? '\m\cauthorization:\s*bearer\s\+\S\{16,}' || l:line =~? '\m\cbearer\s\+[A-Za-z0-9._~-]\{16,}'
            return 1
        endif
        if l:line =~# s:STANDALONE_TOKEN_RE && l:line !~? '\myour-\|example\|placeholder\|not-a-real-key'
            return 1
        endif
        " Check credential keyword assignments (api_key, secret_key, password, aws credentials)
        if l:line =~? s:CREDENTIAL_KEY_RE
            let l:extracted = s:extract_credential_rhs_value(l:line)
            if s:value_is_literal_secret(l:extracted.value, l:extracted.quoted)
                return 1
            endif
        endif
    endfor
    return 0
endfunction

function! wplus#ai#security#is_sensitive_source(filepath, text) abort
    if !get(g:, 'wplus_ai_block_sensitive_context', 1)
        return 0
    endif
    if get(g:, 'wplus_ai_allow_sensitive_context', 0)
        return 0
    endif
    if wplus#ai#security#is_sensitive_file(a:filepath)
        return 1
    endif
    return wplus#ai#security#is_sensitive_content(a:text)
endfunction

function! wplus#ai#security#is_sensitive(text) abort
    return wplus#ai#security#is_sensitive_source(expand('%:p'), a:text)
endfunction

" Secret file names that must never be sent to an AI provider. Extension and
" exact-name patterns only: substring patterns such as *token* also match
" ordinary sources (tokenizer.py) and would silently disable features.
let s:secret_file_patterns = ['.env', '.env.*', '*.pem', '*.key', '*.p12', '*.pfx', '*.p8',
    \ '*.kdbx', '*.keystore', '*.jks', '.netrc', '.pgpass',
    \ 'id_rsa*', 'id_ecdsa*', 'id_ed25519*']

" Match a file name against the built-in secret names plus the user's
" g:wplus_ai_sensitive_files. Pure substring patterns (*token*) are skipped
" because they also match ordinary sources such as tokenizer.py.
function! wplus#ai#security#is_secret_file_name(name) abort
    let l:patterns = copy(s:secret_file_patterns) + get(g:, 'wplus_ai_sensitive_files', [])
    for l:pattern in l:patterns
        if s:matches_secret_file_pattern(a:name, l:pattern)
            return 1
        endif
    endfor
    return 0
endfunction

" Guard for LSP hover translation. Only the hover prose is sent, so a source
" file whose name merely contains a secret keyword (tokenizer.py, secrets.py)
" still gets translated while secret files and credential-like prose stay
" blocked.
function! wplus#ai#security#is_sensitive_hover(text) abort
    if !get(g:, 'wplus_ai_block_sensitive_context', 1)
        return 0
    endif
    if get(g:, 'wplus_ai_allow_sensitive_context', 0)
        return 0
    endif
    if wplus#ai#security#is_sensitive_content(a:text)
        return 1
    endif
    let l:path = expand('%:p')
    if empty(l:path)
        return 0
    endif
    return wplus#ai#security#is_secret_file_name(fnamemodify(l:path, ':t'))
endfunction

" Extract only the right-hand side value after an assignment keyword, stripping
" surrounding quotes, inline comments, and delimiters.
function! s:extract_credential_rhs_value(line) abort
    let l:parts = matchlist(a:line, s:CREDENTIAL_KEY_RE . '\s*(.*)')
    if empty(l:parts) || empty(l:parts[1])
        return {'value': '', 'quoted': 0}
    endif
    let l:raw = trim(l:parts[1])

    " Single-quoted literal: 'secret_value' [optional comment]
    let l:sq = matchlist(l:raw, "\\m^'\\([^']*\\)'")
    if !empty(l:sq)
        return {'value': l:sq[1], 'quoted': 1}
    endif

    " Double-quoted literal: "secret_value" [optional comment]
    let l:dq = matchlist(l:raw, '\m^"\([^"]*\)"')
    if !empty(l:dq)
        return {'value': l:dq[1], 'quoted': 1}
    endif

    " Unquoted identifier / expression / reference: strip trailing inline comments & punctuation
    let l:val = substitute(l:raw, '\m\s*#.*$', '', '')
    let l:val = substitute(l:val, '\m\s*//.*$', '', '')
    let l:val = substitute(l:val, '\m\s*".*$', '', '')
    let l:val = substitute(l:val, '\m[,;]\s*$', '', '')
    return {'value': trim(l:val), 'quoted': 0}
endfunction

" Return true only when the right-hand side of a credential assignment is a
" literal secret value rather than a reference to a secret/config stored
" elsewhere. References (dotted member access, subscript/env lookups, function
" calls, shell variables, documented placeholders) are common in real code and
" must not be treated as leaked secrets.
function! s:value_is_literal_secret(value, quoted) abort
    if strlen(a:value) < 12
        return 0
    endif
    " Documented / example / placeholder values.
    if a:value =~? '\myour-\|example\|placeholder\|secret-api-key\|not-a-real-key\|allowed-by-explicit-override\|sk-\.\.\.'
        return 0
    endif
    " Credential formats must be checked before treating snake_case or
    " uppercase identifiers as references. Several real tokens use exactly
    " those shapes (for example AWS access-key IDs and GitHub PATs).
    if a:value =~# '\m^AKIA[A-Z0-9]\{16}$' || a:value =~# '\m^ASIA[A-Z0-9]\{16}$'
                \ || a:value =~? '\m^gh[pousr]_[A-Za-z0-9_]\{20,}$'
                \ || a:value =~? '\m^github_pat_[A-Za-z0-9_+]\{20,}$'
                \ || a:value =~? '\m^glpat-[A-Za-z0-9_-]\{20,}$'
                \ || a:value =~? '\m^xox[baprs]-[A-Za-z0-9-]\{20,}$'
        return 1
    endif
    " Shell / environment variable references ($VAR).
    if a:value =~# '\m^\$'
        return 0
    endif
    if !a:quoted
        " Variable/function references: dotted member access (cfg.password,
        " settings.API_KEY), subscript/env lookups (os.environ["X"]), and function
        " calls (get_password_from_vault(), secrets.token_hex(32)).
        if a:value =~# '\m\.' || a:value =~# '\m\[' || a:value =~# '\m\c^[a-z_][a-z0-9_]*(\s*'
            return 0
        endif
        " A bare identifier that looks like a variable/constant name (snake_case or
        " ALL_CAPS) is a reference, not a literal secret. Genuine literals almost
        " always contain mixed case/digits/symbols or a leading non-letter.
        if a:value =~# '\m^[A-Za-z_][A-Za-z0-9_]*$'
            if a:value =~# '\m_' || a:value =~# '\m^[A-Z][A-Z0-9]*$'
                return 0
            endif
        endif
    endif
    return 1
endfunction

" Reject a request that would send sensitive data. Hover translation sends
" only LSP prose, so it uses the narrower hover guard instead of the file path
" substring match that also hits ordinary source files.
function! wplus#ai#security#reject_sensitive(text, ...) abort
    let l:purpose = a:0 ? a:1 : ''
    let l:sensitive = l:purpose ==# 'hover'
        \ ? wplus#ai#security#is_sensitive_hover(a:text)
        \ : wplus#ai#security#is_sensitive(a:text)
    if l:sensitive
        call wplus#util#warn_msg('ai', 'request blocked: sensitive file or credential-like content detected')
        return 1
    endif
    return 0
endfunction
