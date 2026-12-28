" wplus/ai/provider.vim — AI provider registry and payload builder

if exists('g:autoloaded_wplus_ai_provider') | finish | endif
let g:autoloaded_wplus_ai_provider = 1

let s:providers = {}
let s:fim_unsupported_models = {}
" Reasoning effort values a provider rejected. Sending them again would keep
" failing, so later payloads omit the field.
let s:rejected_reasoning_efforts = {}

function! wplus#ai#provider#mark_reasoning_effort_rejected(effort) abort
    if !empty(a:effort)
        let s:rejected_reasoning_efforts[tolower(a:effort)] = 1
    endif
endfunction

function! wplus#ai#provider#payload_reasoning_effort(payload) abort
    try
        let l:body = json_decode(a:payload)
    catch /^Vim\%((\a\+)\)\=:E/
        return ''
    endtry
    if type(l:body) != v:t_dict
        return ''
    endif
    let l:effort = get(l:body, 'reasoning_effort', '')
    return type(l:effort) == v:t_string ? l:effort : ''
endfunction

function! wplus#ai#provider#strip_reasoning_effort(payload) abort
    try
        let l:body = json_decode(a:payload)
    catch /^Vim\%((\a\+)\)\=:E/
        return a:payload
    endtry
    if type(l:body) != v:t_dict || !has_key(l:body, 'reasoning_effort')
        return a:payload
    endif
    call remove(l:body, 'reasoning_effort')
    return json_encode(l:body)
endfunction

function! wplus#ai#provider#is_reasoning_effort_error(json) abort
    return wplus#ai#provider#extract_error(a:json) =~? '\mreasoning.\{0,2\}effort'
endfunction

function! wplus#ai#provider#empty_content_reason(json) abort
    " Explain why a provider returned no content instead of only warning.
    if type(a:json) != v:t_dict
        return ''
    endif
    let l:choices = get(a:json, 'choices', v:null)
    let l:choice = type(l:choices) == v:t_list && !empty(l:choices) ? l:choices[0] : {}
    let l:parts = []
    let l:finish = type(l:choice) == v:t_dict ? get(l:choice, 'finish_reason', '') : ''
    if type(l:finish) == v:t_string && !empty(l:finish)
        call add(l:parts, 'finish_reason=' . l:finish)
    endif
    let l:usage = get(a:json, 'usage', {})
    let l:details = type(l:usage) == v:t_dict ? get(l:usage, 'completion_tokens_details', {}) : {}
    let l:reasoning = type(l:details) == v:t_dict ? get(l:details, 'reasoning_tokens', 0) : 0
    if type(l:reasoning) == v:t_number && l:reasoning > 0
        call add(l:parts, 'reasoning_tokens=' . l:reasoning)
    endif
    return empty(l:parts) ? '' : ' (' . join(l:parts, ', ') . ')'
endfunction

function! wplus#ai#provider#_test_clear_reasoning_effort_state() abort
    let s:rejected_reasoning_efforts = {}
endfunction

function! wplus#ai#provider#register(name, dict) abort
    let s:providers[a:name] = a:dict
endfunction

function! wplus#ai#provider#get(name) abort
    if !has_key(s:providers, a:name)
        call wplus#util#error_msg('ai', 'Unknown AI provider: "' . a:name . '". Registered providers: ' . join(keys(s:providers), ', '))
        return {}
    endif
    return s:providers[a:name]
endfunction

function! wplus#ai#provider#get_endpoint(...) abort
    let l:spec = a:0 > 0 ? a:1 : {}
    let l:prov = wplus#ai#provider#get(g:wplus_ai_provider)
    if empty(l:prov) | return '' | endif
    if type(l:prov.endpoint) == v:t_func
        return call(l:prov.endpoint, [l:spec])
    endif
    return l:prov.endpoint
endfunction

function! wplus#ai#provider#get_headers() abort
    let l:prov = wplus#ai#provider#get(g:wplus_ai_provider)
    if empty(l:prov) | return [] | endif
    let l:key = get(g:, 'wplus_ai_api_key', '')
    return call(l:prov.headers, [l:key])
endfunction

function! wplus#ai#provider#extract_content(json) abort
    if type(a:json) != v:t_dict
        return ''
    endif
    if g:wplus_ai_provider ==# 'ollama'
        if has_key(a:json, 'message') && type(a:json.message) == v:t_dict
            let l:c = get(a:json.message, 'content', '')
            return type(l:c) == v:t_string ? l:c : ''
        endif
        return ''
    endif
    let l:prov = wplus#ai#provider#get(g:wplus_ai_provider)
    if empty(l:prov) | return '' | endif
    return call(l:prov.extract, [a:json])
endfunction

function! wplus#ai#provider#extract_error(json) abort
    if type(a:json) != v:t_dict
        return ''
    endif
    if has_key(a:json, 'error')
        if type(a:json.error) == v:t_dict
            return get(a:json.error, 'message', string(a:json.error))
        elseif type(a:json.error) == v:t_string
            return a:json.error
        endif
    endif
    let l:prov = wplus#ai#provider#get(g:wplus_ai_provider)
    if !empty(l:prov) && has_key(l:prov, 'error')
        return call(l:prov.error, [a:json])
    endif
    return ''
endfunction

function! wplus#ai#provider#get_completion_model() abort
    return !empty(g:wplus_ai_completion_model) ? g:wplus_ai_completion_model : g:wplus_ai_model
endfunction

function! wplus#ai#provider#use_ollama_fim() abort
    return g:wplus_ai_provider ==# 'ollama' && g:wplus_ai_ollama_fim && !get(s:fim_unsupported_models, wplus#ai#provider#get_completion_model(), 0)
endfunction

" Ollama accepts the suffix field only when the model's template implements
" FIM.  There is no reliable local model-name convention, so capability is
" learned from the first response rather than guessed from the model name.
function! wplus#ai#provider#is_fim_unsupported_error(message) abort
    let l:first = a:message =~? '\m\c\%(does\s\+not\s\+support\|not\s\+support\|unsupported\)\_.\{0,40}\%\(insert\|suffix\|fim\)'
    let l:second = a:message =~? '\m\c\%\(insert\|suffix\|fim\)\_.\{0,40}\%(not\s\+support\|unsupported\|unavailable\)'
    return l:first || l:second
endfunction

function! wplus#ai#provider#mark_fim_unsupported(model) abort
    let s:fim_unsupported_models[a:model] = 1
endfunction

function! wplus#ai#provider#ollama_options(max_tokens, temperature) abort
    let l:opts = {}
    if type(g:wplus_ai_ollama_options) == v:t_dict
        call extend(l:opts, g:wplus_ai_ollama_options)
    endif
    let l:opts.temperature = a:temperature
    if a:max_tokens > 0
        let l:opts.num_predict = a:max_tokens
    endif
    return l:opts
endfunction

function! wplus#ai#provider#build_ollama_fim_payload(prefix, suffix, max_tokens, temperature) abort
    return json_encode({
        \ 'model': wplus#ai#provider#get_completion_model(),
        \ 'think': g:wplus_ai_ollama_think ? v:true : v:false,
        \ 'stream': v:false,
        \ 'keep_alive': g:wplus_ai_ollama_keep_alive,
        \ 'prompt': a:prefix,
        \ 'suffix': a:suffix,
        \ 'options': wplus#ai#provider#ollama_options(a:max_tokens, a:temperature),
        \ })
endfunction

" Estimate the scale of a change set from its `git diff --cached --stat` output
" so the prompt can ask for a single-line summary for small changes but a
" detailed body that reflects the full scope for large ones.
function! wplus#ai#provider#build_request_payload(prompt, ...) abort
    let l:prov = wplus#ai#provider#get(g:wplus_ai_provider)
    if empty(l:prov) | return '' | endif
    let l:max_tokens = a:0 >= 1 && a:1 > 0 ? a:1 : get(g:, 'wplus_ai_max_tokens', 2048)
    let l:temperature = a:0 >= 2 ? a:2 : get(g:, 'wplus_ai_temperature', 0.7)
    let l:purpose = a:0 >= 3 ? a:3 : 'command'
    let l:spec = {
        \ 'system': l:purpose ==# 'suggest' ? 'You are a precise code completion engine. Return only the requested insertion.' : 'You are a helpful code assistant. Provide concise, accurate responses.',
        \ 'user': a:prompt,
        \ 'max_tokens': l:max_tokens,
        \ 'temperature': l:temperature,
        \ 'purpose': l:purpose,
        \ }
    return call(l:prov.payload, [l:spec])
endfunction

function! wplus#ai#provider#build_chat_payload(messages, system, ...) abort
    let l:prov = wplus#ai#provider#get(g:wplus_ai_provider)
    if empty(l:prov) | return '' | endif
    let l:max_tokens = a:0 >= 1 && a:1 > 0 ? a:1 : get(g:, 'wplus_ai_max_tokens', 2048)
    let l:temperature = a:0 >= 2 ? a:2 : get(g:, 'wplus_ai_temperature', 0.7)
    let l:clean_msgs = []
    for l:m in a:messages
        if type(l:m) == v:t_dict && has_key(l:m, 'role') && has_key(l:m, 'content')
            call add(l:clean_msgs, {'role': l:m.role, 'content': l:m.content})
        endif
    endfor
    let l:spec = {
        \ 'system': a:system,
        \ 'messages': l:clean_msgs,
        \ 'user': !empty(l:clean_msgs) ? l:clean_msgs[-1].content : '',
        \ 'max_tokens': l:max_tokens,
        \ 'temperature': l:temperature,
        \ 'purpose': 'command',
        \ }
    return call(l:prov.payload, [l:spec])
endfunction

function! s:reasoning_effort(spec) abort
    let l:purpose = get(a:spec, 'purpose', '')
    if l:purpose ==# 'hover'
        " Hover translation is tiny and latency sensitive. Reasoning models spend
        " the whole token budget on reasoning and return no content, so ask for no
        " reasoning by default (g:wplus_ai_hover_reasoning_effort).
        let l:effort = get(g:, 'wplus_ai_hover_reasoning_effort',
            \ get(g:, 'wplus_ai_openai_reasoning_effort', 'none'))
    elseif l:purpose ==# 'suggest'
        let l:effort = get(g:, 'wplus_ai_suggest_reasoning_effort', get(g:, 'wplus_ai_openai_reasoning_effort', ''))
    else
        let l:effort = get(g:, 'wplus_ai_openai_reasoning_effort', '')
    endif
    if !empty(l:effort) && has_key(s:rejected_reasoning_efforts, tolower(l:effort))
        return ''
    endif
    return l:effort
endfunction

function! s:build_openai_payload(spec) abort
    let l:model = wplus#ai#provider#adapters#resolve_model(a:spec)
    let l:msgs = []
    if !empty(a:spec.system)
        call add(l:msgs, {'role': 'system', 'content': a:spec.system})
    endif
    if has_key(a:spec, 'messages') && type(a:spec.messages) == v:t_list
        call extend(l:msgs, a:spec.messages)
    else
        call add(l:msgs, {'role': 'user', 'content': a:spec.user})
    endif
    let l:body = {
        \ 'model': l:model,
        \ 'messages': l:msgs,
        \ 'temperature': a:spec.temperature,
        \ }
    if wplus#ai#provider#adapters#uses_max_completion_tokens(a:spec)
        let l:body.max_completion_tokens = a:spec.max_tokens
    else
        let l:body.max_tokens = a:spec.max_tokens
    endif
    let l:effort = s:reasoning_effort(a:spec)
    if !empty(l:effort)
        let l:body.reasoning_effort = l:effort
    endif
    return json_encode(l:body)
endfunction

" Register default providers
call wplus#ai#provider#register('openai', {
    \ 'needs_key': 1,
    \ 'endpoint': {spec -> get(g:, 'wplus_ai_endpoint', get(g:, 'wplus_ai_openai_endpoint', 'https://api.openai.com/v1/chat/completions'))},
    \ 'headers': {key -> ['Content-Type: application/json', 'Authorization: Bearer ' . key]},
    \ 'payload': function('s:build_openai_payload'),
    \ 'extract': function('wplus#ai#provider#adapters#extract_openai'),
    \ 'error': function('wplus#ai#provider#adapters#error_openai'),
    \ })

call wplus#ai#provider#register('claude', {
    \ 'needs_key': 1,
    \ 'endpoint': {spec -> 'https://api.anthropic.com/v1/messages'},
    \ 'headers': {key -> ['Content-Type: application/json', 'x-api-key: ' . key, 'anthropic-version: 2023-06-01']},
    \ 'payload': function('wplus#ai#provider#adapters#build_claude_payload'),
    \ 'extract': function('wplus#ai#provider#adapters#extract_claude'),
    \ 'error': function('wplus#ai#provider#adapters#error_claude'),
    \ })

call wplus#ai#provider#register('azure', {
    \ 'needs_key': 1,
    \ 'endpoint': function('wplus#ai#provider#adapters#azure_endpoint'),
    \ 'headers': {key -> ['Content-Type: application/json', 'api-key: ' . key]},
    \ 'payload': function('s:build_openai_payload'),
    \ 'extract': function('wplus#ai#provider#adapters#extract_openai'),
    \ 'error': function('wplus#ai#provider#adapters#error_openai'),
    \ })

call wplus#ai#provider#register('ollama', {
    \ 'needs_key': 0,
    \ 'endpoint': function('wplus#ai#provider#adapters#ollama_endpoint'),
    \ 'headers': {key -> ['Content-Type: application/json', 'Authorization: Bearer ollama']},
    \ 'payload': function('wplus#ai#provider#adapters#build_ollama_payload_spec'),
    \ 'extract': function('wplus#ai#provider#adapters#extract_ollama'),
    \ 'error': function('wplus#ai#provider#adapters#error_ollama'),
    \ })

call wplus#ai#provider#register('gemini', {
    \ 'needs_key': 1,
    \ 'endpoint': function('wplus#ai#provider#adapters#gemini_endpoint'),
    \ 'headers': {key -> ['Content-Type: application/json', 'x-goog-api-key: ' . key]},
    \ 'payload': function('wplus#ai#provider#adapters#build_gemini_payload'),
    \ 'extract': function('wplus#ai#provider#adapters#extract_gemini'),
    \ 'error': function('wplus#ai#provider#adapters#error_gemini'),
    \ })


function! wplus#ai#provider#build_suggest_payload(prefix, suffix) abort
    return wplus#ai#prompt#build_suggest_payload(a:prefix, a:suffix)
endfunction

function! wplus#ai#provider#build_commit_prompt(stat, diff) abort
    return wplus#ai#prompt#build_commit_prompt(a:stat, a:diff)
endfunction
