" wplus/ai/prompt.vim — AI prompt and suggest/commit payload assembly

if exists('g:autoloaded_wplus_ai_prompt') | finish | endif
let g:autoloaded_wplus_ai_prompt = 1

function! wplus#ai#prompt#build_suggest_payload(prefix, suffix) abort
    if wplus#ai#provider#use_ollama_fim()
        let l:bundle = wplus#ai#project_context#build_bundle(a:prefix, a:suffix, line('.'))
        let l:fim_prefix = wplus#ai#project_context#format_fim_prefix(a:prefix, l:bundle, &filetype)
        return wplus#ai#provider#build_ollama_fim_payload(l:fim_prefix, a:suffix, g:wplus_ai_suggest_max_tokens, g:wplus_ai_suggest_temperature)
    endif
    let l:prov = wplus#ai#provider#get(g:wplus_ai_provider)
    if empty(l:prov) | return '' | endif

    " build_bundle() runs extract_symbols() before get_scope() so get_scope()
    " reuses the populated context cache entry.
    let l:bundle = wplus#ai#project_context#build_bundle(a:prefix, a:suffix, line('.'))
    let l:max_lines = get(g:, 'wplus_ai_suggest_max_lines', 5)

    let l:language = empty(&filetype) ? 'plain text' : &filetype
    let l:prompt = "Complete the code at <CURSOR>.\n"
        \ . "Language: " . l:language . "\n"
    if !empty(l:bundle.path)
        let l:prompt .= "File: " . l:bundle.path . "\n"
    endif
    if !empty(l:bundle.scope)
        let l:prompt .= "Enclosing scope: " . l:bundle.scope . "\n"
    endif
    if !empty(l:bundle.symbols)
        let l:prompt .= "Symbols defined nearby: " . join(l:bundle.symbols[:39], ', ') . "\n"
    endif
    if !empty(l:bundle.header)
        let l:prompt .= "\n<FILE_HEADER>\n" . l:bundle.header . "\n</FILE_HEADER>\n"
    endif
    if !empty(get(l:bundle, 'repo_map', ''))
        let l:prompt .= "\n<PROJECT_MAP>\n" . l:bundle.repo_map . "\n</PROJECT_MAP>\n"
    endif
    if !empty(l:bundle.diagnostics)
        let l:prompt .= "\nDiagnostics nearby:\n" . l:bundle.diagnostics . "\n"
    endif
    if !empty(l:bundle.recent_edits)
        let l:prompt .= "\n<RECENT_EDITS>\n" . l:bundle.recent_edits . "\n</RECENT_EDITS>\n"
    endif
    if !empty(l:bundle.snippets)
        let l:prompt .= "\n<RELATED_CONTEXT>\n" . l:bundle.snippets . "\n</RELATED_CONTEXT>\n"
    endif
    " The marker is placed inline, exactly between prefix and suffix. Putting
    " it on its own line told the model the cursor was at the start of a new
    " line, so mid-line completions (`if user.|`) were answered as new lines.
    let l:prompt .= "\n<CODE>\n" . a:prefix . '<CURSOR>' . a:suffix . "\n</CODE>\n\n"
        \ . "Rules:\n"
        \ . "- Output ONLY the text that replaces <CURSOR>; it is inserted verbatim.\n"
        \ . "- If <CURSOR> is in the middle of a line, continue that line from the exact cursor position.\n"
        \ . "- The text after <CURSOR> already exists. Do not repeat the prefix or the suffix.\n"
        \ . "- At most " . l:max_lines . " lines. Keep indentation consistent with the surrounding code.\n"
        \ . "- Prefer identifiers and APIs defined in the project context.\n"
        \ . "- No markdown fences, no explanations, no markers.\n"

    if get(g:, 'wplus_ai_suggest_debug', 0)
        call wplus#log#log('debug', 'ai', printf(
            \ 'suggest bundle path=%s map=%d header=%d diag=%d recent=%d snippets=%d symbols=%d',
            \ get(l:bundle, 'path', ''), strlen(get(l:bundle, 'repo_map', '')),
            \ strlen(get(l:bundle, 'header', '')), strlen(get(l:bundle, 'diagnostics', '')),
            \ strlen(get(l:bundle, 'recent_edits', '')), strlen(get(l:bundle, 'snippets', '')),
            \ len(get(l:bundle, 'symbols', []))))
    endif

    let l:spec = {
        \ 'system': 'You are a precise code completion engine for ' . l:language . '. Return only a short insertion at the cursor. Never explain your answer.',
        \ 'user': l:prompt,
        \ 'max_tokens': g:wplus_ai_suggest_max_tokens,
        \ 'temperature': g:wplus_ai_suggest_temperature,
        \ 'purpose': 'suggest',
        \ }
    return call(l:prov.payload, [l:spec])
endfunction

function! wplus#ai#prompt#build_commit_prompt(stat, diff) abort
    if !empty(get(g:, 'wplus_ai_commit_prompt', ''))
        let l:p = g:wplus_ai_commit_prompt
        let l:p = substitute(l:p, '\m{stat}', escape(a:stat, '\&~'), 'g')
        let l:p = substitute(l:p, '\m{diff}', escape(a:diff, '\&~'), 'g')
        return l:p
    endif

    let l:scale = s:commit_scale(a:stat)
    let l:prompt = "You are an expert software developer writing a Git commit message in Korean.\n"
        \ . "Based on the staged changes below, write a commit message following the Conventional Commits convention.\n\n"
        \ . "### Requirements:\n"
        \ . "1. First line: '<type>(<scope>): <summary>' (e.g. feat(ai): ..., fix(auth): ..., refactor(core): ...). Max 50 chars in Korean.\n"
        \ . "2. Do NOT output markdown code fences (no ```), no <thinking> tags, and no meta-commentary. Output ONLY the raw commit message.\n"

    if l:scale ==# 'large'
        let l:prompt .= "3. The changes are extensive. After the summary line, leave one blank line and write a body with short bullets that cover the main changes grouped by area or module. You may reference the main files or modules involved. Make sure the body reflects the full scope of the changes, not just the first file.\n"
    elseif l:scale ==# 'medium'
        let l:prompt .= "3. If the changes span multiple areas, leave one blank line and add a short body (2-4 bullets) covering the main changes.\n"
    else
        let l:prompt .= "3. Keep it concise: prefer a single-line summary; add a brief body only when context is needed.\n"
    endif

    let l:prompt .= "\n### Changed Files (Diff Stat):\n" . a:stat . "\n\n### Diff:\n" . a:diff
    return l:prompt
endfunction

function! s:commit_scale(stat) abort
    let l:files = 0
    for l:line in split(a:stat, "\\m\n")
        " File stat lines look like ' path | 10 +++++-----'; the summary line
        " ('N files changed, ...') has no '|' and is not counted.
        if l:line =~# '\v^\s*\S.*\|'
            let l:files += 1
        endif
    endfor
    let l:total = 0
    let l:m = matchlist(a:stat, '\v(\d+) insertions\?(\+)')
    if !empty(l:m) | let l:total += str2nr(l:m[1]) | endif
    let l:m = matchlist(a:stat, '\v(\d+) deletions\?(\-)')
    if !empty(l:m) | let l:total += str2nr(l:m[1]) | endif
    if l:files >= 5 || l:total >= 200
        return 'large'
    elseif l:files >= 2 || l:total >= 30
        return 'medium'
    endif
    return 'small'
endfunction
