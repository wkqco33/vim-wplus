" wplus/ai/provider/adapters.vim — Provider-specific payload, extract and error helpers

if exists('g:autoloaded_wplus_ai_provider_adapters') | finish | endif
let g:autoloaded_wplus_ai_provider_adapters = 1

function! wplus#ai#provider#adapters#resolve_model(spec) abort
    let l:model = get(a:spec, 'purpose', '') ==# 'suggest'
        \ ? wplus#ai#provider#get_completion_model()
        \ : g:wplus_ai_model
    if !empty(l:model)
        return l:model
    endif
    if g:wplus_ai_provider ==# 'claude'
        return 'claude-3-sonnet-20240229'
    elseif g:wplus_ai_provider ==# 'ollama'
        return 'codellama'
    elseif g:wplus_ai_provider ==# 'gemini'
        return 'gemini-2.0-flash'
    endif
    return 'gpt-3.5-turbo'
endfunction

function! wplus#ai#provider#adapters#uses_max_completion_tokens(spec) abort
    if g:wplus_ai_provider ==# 'claude'
        return v:false
    endif
    let l:model = get(a:spec, 'purpose', '') ==# 'suggest'
        \ ? wplus#ai#provider#get_completion_model()
        \ : g:wplus_ai_model
    let l:model = tolower(l:model)
    return l:model =~# '\m^gpt-5' || l:model =~# '\m^o[134]'
endfunction

function! wplus#ai#provider#adapters#azure_endpoint(spec) abort
    if empty(g:wplus_ai_azure_resource) || empty(g:wplus_ai_azure_deployment)
        call wplus#util#error_msg('ai', 'Azure: resource and deployment must be configured')
        return ''
    endif
    return 'https://' . g:wplus_ai_azure_resource . '.openai.azure.com/openai/deployments/'
                \ . g:wplus_ai_azure_deployment . '/chat/completions'
                \ . '?api-version=' . g:wplus_ai_azure_api_version
endfunction

function! wplus#ai#provider#adapters#ollama_endpoint(spec) abort
    return g:wplus_ai_ollama_host . '/api/chat'
endfunction

function! wplus#ai#provider#adapters#gemini_endpoint(spec) abort
    let l:model = wplus#ai#provider#adapters#resolve_model(a:spec)
    if has_key(g:, 'wplus_ai_gemini_endpoint') && !empty(g:wplus_ai_gemini_endpoint)
        return g:wplus_ai_gemini_endpoint
    endif
    return 'https://generativelanguage.googleapis.com/v1beta/models/' . l:model . ':generateContent'
endfunction

function! wplus#ai#provider#adapters#build_claude_payload(spec) abort
    let l:model = wplus#ai#provider#adapters#resolve_model(a:spec)
    let l:msgs = []
    if has_key(a:spec, 'messages') && type(a:spec.messages) == v:t_list
        for l:m in a:spec.messages
            call add(l:msgs, {'role': l:m.role ==# 'assistant' ? 'assistant' : 'user', 'content': l:m.content})
        endfor
    else
        call add(l:msgs, {'role': 'user', 'content': a:spec.user})
    endif
    let l:body = {
        \ 'model': l:model,
        \ 'max_tokens': a:spec.max_tokens,
        \ 'messages': l:msgs,
        \ 'temperature': a:spec.temperature,
        \ }
    if !empty(a:spec.system)
        let l:body.system = a:spec.system
    endif
    return json_encode(l:body)
endfunction

function! wplus#ai#provider#adapters#build_ollama_payload_spec(spec) abort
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
        \ 'model': wplus#ai#provider#adapters#resolve_model(a:spec),
        \ 'think': g:wplus_ai_ollama_think ? v:true : v:false,
        \ 'stream': v:false,
        \ 'keep_alive': g:wplus_ai_ollama_keep_alive,
        \ 'messages': l:msgs,
        \ 'options': wplus#ai#provider#ollama_options(a:spec.max_tokens, a:spec.temperature),
        \ }
    return json_encode(l:body)
endfunction

function! wplus#ai#provider#adapters#extract_openai(json) abort
    if type(a:json) != v:t_dict | return '' | endif
    if has_key(a:json, 'choices') && type(a:json.choices) == v:t_list && len(a:json.choices) > 0
        let l:choice = a:json.choices[0]
        if type(l:choice) != v:t_dict | return '' | endif
        let l:message = get(l:choice, 'message', {})
        if type(l:message) != v:t_dict | return '' | endif
        let l:content = get(l:message, 'content', '')
        if type(l:content) == v:t_string
            return l:content
        elseif type(l:content) == v:t_list
            " OpenAI-compatible gateways may return content parts.
            let l:text = []
            for l:part in l:content
                if type(l:part) == v:t_dict && type(get(l:part, 'text', v:null)) == v:t_string
                    call add(l:text, l:part.text)
                endif
            endfor
            return join(l:text, '')
        elseif type(l:content) == v:t_dict && type(get(l:content, 'text', v:null)) == v:t_string
            return l:content.text
        endif
    endif
    return ''
endfunction

function! wplus#ai#provider#adapters#extract_claude(json) abort
    if type(a:json) != v:t_dict | return '' | endif
    if has_key(a:json, 'content') && type(a:json.content) == v:t_list && len(a:json.content) > 0
        let l:parts = []
        for l:item in a:json.content
            if type(l:item) == v:t_dict && type(get(l:item, 'text', v:null)) == v:t_string
                call add(l:parts, l:item.text)
            endif
        endfor
        return join(l:parts, '')
    endif
    return ''
endfunction

function! wplus#ai#provider#adapters#extract_ollama(json) abort
    if type(a:json) != v:t_dict | return '' | endif
    if has_key(a:json, 'message') && type(a:json.message) == v:t_dict
        let l:c = get(a:json.message, 'content', '')
        return type(l:c) == v:t_string ? l:c : ''
    endif
    return ''
endfunction

function! wplus#ai#provider#adapters#error_openai(json) abort
    if has_key(a:json, 'error')
        if type(a:json.error) == v:t_dict
            return get(a:json.error, 'message', string(a:json.error))
        elseif type(a:json.error) == v:t_string
            return a:json.error
        endif
    endif
    return ''
endfunction

function! wplus#ai#provider#adapters#error_claude(json) abort
    if has_key(a:json, 'error')
        let l:err = a:json.error
        if type(l:err) == v:t_dict
            return get(l:err, 'message', string(l:err))
        endif
    endif
    return ''
endfunction

function! wplus#ai#provider#adapters#error_ollama(json) abort
    return get(a:json, 'error', '')
endfunction

function! wplus#ai#provider#adapters#build_gemini_payload(spec) abort
    let l:contents = []
    if has_key(a:spec, 'messages') && type(a:spec.messages) == v:t_list
        for l:m in a:spec.messages
            let l:role = l:m.role ==# 'assistant' ? 'model' : 'user'
            call add(l:contents, {'role': l:role, 'parts': [{'text': l:m.content}]})
        endfor
    else
        call add(l:contents, {'role': 'user', 'parts': [{'text': a:spec.user}]})
    endif
    let l:body = {
        \ 'contents': l:contents,
        \ 'generationConfig': {
        \   'temperature': a:spec.temperature,
        \   'maxOutputTokens': a:spec.max_tokens,
        \ },
        \ }
    if !empty(a:spec.system)
        let l:body.systemInstruction = {'parts': [{'text': a:spec.system}]}
    endif
    return json_encode(l:body)
endfunction

function! wplus#ai#provider#adapters#extract_gemini(json) abort
    if type(a:json) != v:t_dict | return '' | endif
    if has_key(a:json, 'candidates') && type(a:json.candidates) == v:t_list && len(a:json.candidates) > 0
        let l:candidate = a:json.candidates[0]
        if type(l:candidate) != v:t_dict | return '' | endif
        let l:content = get(l:candidate, 'content', {})
        if type(l:content) != v:t_dict | return '' | endif
        let l:parts = get(l:content, 'parts', [])
        if type(l:parts) == v:t_list && len(l:parts) > 0
            let l:text = []
            for l:part in l:parts
                if type(l:part) == v:t_dict && type(get(l:part, 'text', v:null)) == v:t_string
                    call add(l:text, l:part.text)
                endif
            endfor
            return join(l:text, '')
        endif
    endif
    return ''
endfunction

function! wplus#ai#provider#adapters#error_gemini(json) abort
    if has_key(a:json, 'error')
        if type(a:json.error) == v:t_dict
            return get(a:json.error, 'message', string(a:json.error))
        elseif type(a:json.error) == v:t_string
            return a:json.error
        endif
    endif
    return ''
endfunction
