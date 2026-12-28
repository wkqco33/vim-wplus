" wplus/ai/http.vim — Async curl execution and transport management

if exists('g:autoloaded_wplus_ai_http') | finish | endif
let g:autoloaded_wplus_ai_http = 1

let s:command_requests = {}
let s:suggest_job = v:null
let s:suggest_request = {}
let s:suggest_curl_config = ''
let s:last_suggest_blocked = 0

function! s:channel_key(channel) abort
    return wplus#util#channel_key(a:channel)
endfunction

" Store headers in a private curl config file instead of argv. This prevents
" API keys from appearing in /proc/<pid>/cmdline and process listings.
function! wplus#ai#http#write_curl_config(headers) abort
    let l:file = tempname()
    let l:lines = []
    for l:header in a:headers
        " curl config syntax accepts one header per line. Escape backslashes
        " and quotes so provider values cannot change the config structure.
        let l:value = substitute(substitute(l:header, '\m\\', '\\\\', 'g'), '\m"', '\\"', 'g')
        call add(l:lines, 'header = "' . l:value . '"')
    endfor
    if writefile([], l:file) != 0
        return ''
    endif
    if !exists('*setfperm') || !setfperm(l:file, 'rw-------')
        silent! call delete(l:file)
        return ''
    endif
    if writefile(l:lines, l:file) != 0
        silent! call delete(l:file)
        return ''
    endif
    return l:file
endfunction

function! wplus#ai#http#build_curl_command(endpoint, headers, ...) abort
    let l:timeout = a:0 >= 1 ? a:1 : g:wplus_ai_timeout
    let l:config = wplus#ai#http#write_curl_config(a:headers)
    if empty(l:config)
        return {'cmd': [], 'config': ''}
    endif
    return {'cmd': ['curl', '-s', '-S', '--max-time', string(l:timeout),
                \ '--config', l:config, '-X', 'POST', '-d', '@-', a:endpoint],
                \ 'config': l:config}
endfunction

function! wplus#ai#http#cleanup_curl_config(file) abort
    if !empty(a:file)
        silent! call delete(a:file)
    endif
endfunction

" Send payload over stdin in chunks safely and close channel (prevents E631 pipe buffer overflow)
function! wplus#ai#http#write_payload_stdin(job, payload) abort
    let l:ch = job_getchannel(a:job)
    if type(l:ch) != v:t_channel || ch_status(l:ch) !=# 'open'
        return
    endif
    let l:len = len(a:payload)
    let l:chunk_size = 4096
    let l:offset = 0
    while l:offset < l:len
        let l:end = min([l:offset + l:chunk_size - 1, l:len - 1])
        let l:chunk = a:payload[l:offset : l:end]
        let l:retries = 0
        let l:written = 0
        while l:retries < 50
            if ch_status(l:ch) !=# 'open'
                break
            endif
            try
                call ch_sendraw(l:ch, l:chunk)
                let l:written = 1
                break
            catch /E631/
                let l:retries += 1
                execute 'sleep 2m'
            endtry
        endwhile
        if !l:written
            call wplus#util#error_msg('ai', 'channel write failed: pipe buffer full or process closed stdin')
            break
        endif
        let l:offset += l:chunk_size
    endwhile
    if ch_status(l:ch) ==# 'open'
        call ch_close_in(l:ch)
    endif
endfunction

function! s:invoke_callback(module, context, Callback, args) abort
    if type(a:Callback) != v:t_func
        return
    endif
    try
        call call(a:Callback, a:args)
    catch
        call wplus#util#log_exception(a:module, a:context, v:exception)
        call wplus#util#warn_msg(a:module, a:context . ': ' . v:exception)
    endtry
endfunction

function! s:notify_failure(req, message, ...) abort
    call s:invoke_callback('ai', 'error handler failed', get(a:req, 'on_error', v:null), [a:message])
    if a:0 >= 1 && a:1
        call wplus#util#warn_msg('ai', a:message)
    else
        call wplus#util#error_msg('ai', a:message)
    endif
endfunction

function! s:dispatch_command_request(payload, OnContent, purpose, OnError, ...) abort
    let l:retried = a:0 ? a:1 : 0
    if empty(a:payload)
        return ''
    endif
    if strlen(a:payload) > g:wplus_ai_request_max_bytes
        call wplus#util#error_msg('ai', 'request exceeds g:wplus_ai_request_max_bytes')
        return ''
    endif
    let l:endpoint = wplus#ai#provider#get_endpoint()
    let l:headers = wplus#ai#provider#get_headers()
    if empty(l:endpoint) || empty(l:headers) | return '' | endif

    let l:request_id = reltimestr(reltime())
    let l:transport = wplus#ai#http#build_curl_command(l:endpoint, l:headers, g:wplus_ai_timeout)
    if empty(l:transport.cmd)
        call wplus#util#error_msg('ai', 'failed to create private curl config')
        return ''
    endif

    let s:command_requests[l:request_id] = {
        \ 'job': v:null,
        \ 'on_content': a:OnContent,
        \ 'payload': a:payload,
        \ 'purpose': a:purpose,
        \ 'retried': l:retried,
        \ 'on_error': a:OnError,
        \ 'response_buffer': '',
        \ 'error_buffer': '',
        \ 'curl_config': l:transport.config,
        \ }

    let l:job = job_start(l:transport.cmd, {
        \ 'in_mode': 'raw',
        \ 'out_cb': function('s:on_response', [l:request_id]),
        \ 'close_cb': function('s:on_response_complete', [l:request_id]),
        \ 'err_cb': function('s:on_error', [l:request_id])
        \ })
    if type(l:job) != v:t_job || job_status(l:job) ==# 'fail'
        call remove(s:command_requests, l:request_id)
        call wplus#ai#http#cleanup_curl_config(l:transport.config)
        call wplus#util#error_msg('ai', 'failed to start request')
        return ''
    endif

    let s:command_requests[l:request_id].job = l:job
    call wplus#ai#http#write_payload_stdin(l:job, a:payload)
    if a:purpose !=# 'hover'
        call wplus#util#info_msg('ai', 'sending request...')
    endif
    silent! redrawstatus
    return l:request_id
endfunction

function! wplus#ai#http#send_request(prompt, OnContent, ...) abort
    let l:purpose = a:0 >= 3 ? a:3 : 'command'
    if l:purpose ==# 'hover' && !executable('curl')
        return ''
    endif
    if g:wplus_ai_provider !=# 'ollama' && empty(g:wplus_ai_api_key)
        call wplus#util#error_msg('ai', 'API key not configured (g:wplus_ai_api_key)')
        return
    endif

    if wplus#ai#security#reject_sensitive(a:prompt, l:purpose)
        return
    endif

    let l:model = l:purpose ==# 'suggest' ? wplus#ai#provider#get_completion_model() : g:wplus_ai_model
    if empty(l:model)
        call wplus#util#error_msg('ai', l:purpose ==# 'suggest' ? 'completion model not configured' : 'model not configured (g:wplus_ai_model)')
        return
    endif

    let l:max_tokens = a:0 >= 1 && a:1 > 0 ? a:1 : get(g:, 'wplus_ai_max_tokens', 2048)
    let l:temperature = a:0 >= 2 ? a:2 : get(g:, 'wplus_ai_temperature', 0.7)
    let l:payload = wplus#ai#provider#build_request_payload(a:prompt, l:max_tokens, l:temperature, l:purpose)
    return s:dispatch_command_request(l:payload, a:OnContent, l:purpose, v:null)
endfunction

function! wplus#ai#http#send_chat_request(messages, system, OnContent, ...) abort
    if !executable('curl')
        call wplus#util#error_msg('ai', 'curl is required but not found in PATH')
        return ''
    endif
    if g:wplus_ai_provider !=# 'ollama' && empty(g:wplus_ai_api_key)
        call wplus#util#error_msg('ai', 'API key not configured (g:wplus_ai_api_key)')
        return ''
    endif
    if empty(g:wplus_ai_model)
        call wplus#util#error_msg('ai', 'model not configured (g:wplus_ai_model)')
        return ''
    endif

    let l:texts = [a:system]
    for l:m in a:messages
        call add(l:texts, get(l:m, 'content', ''))
    endfor
    if wplus#ai#security#is_sensitive_content(join(l:texts, "\n"))
        call wplus#util#warn_msg('ai', 'request blocked: sensitive file or credential-like content detected')
        return ''
    endif

    let l:max_tokens = a:0 >= 1 && a:1 > 0 ? a:1 : get(g:, 'wplus_ai_max_tokens', 2048)
    let l:temperature = a:0 >= 2 ? a:2 : get(g:, 'wplus_ai_temperature', 0.7)
    let l:on_error = a:0 >= 3 ? a:3 : v:null
    let l:payload = wplus#ai#provider#build_chat_payload(a:messages, a:system, l:max_tokens, l:temperature)
    return s:dispatch_command_request(l:payload, a:OnContent, 'command', l:on_error)
endfunction

function! s:on_response(request_id, channel, msg) abort
    if !has_key(s:command_requests, a:request_id)
        return
    endif
    let l:req = s:command_requests[a:request_id]
    let l:req.response_buffer .= a:msg . "\n"
    if strlen(l:req.response_buffer) > g:wplus_ai_response_max_bytes
        call s:notify_failure(l:req, 'response exceeded g:wplus_ai_response_max_bytes')
        if type(l:req.job) == v:t_job
            silent! call job_stop(l:req.job)
        endif
        call wplus#ai#http#cleanup_curl_config(l:req.curl_config)
        call remove(s:command_requests, a:request_id)
        silent! redrawstatus
    endif
endfunction

function! s:on_error(request_id, channel, msg) abort
    if has_key(s:command_requests, a:request_id)
        let s:command_requests[a:request_id].error_buffer .= a:msg . "\n"
    endif
endfunction

function! s:on_response_complete(request_id, channel) abort
    try
        call s:dispatch_command_response(a:request_id)
    catch
        call wplus#util#log_exception('ai', 'response handler failed', v:exception)
        call wplus#util#warn_msg('ai', 'response handler failed: ' . v:exception)
    endtry
endfunction

function! s:dispatch_command_response(request_id) abort
    if !has_key(s:command_requests, a:request_id)
        return
    endif
    let l:req = remove(s:command_requests, a:request_id)
    call wplus#ai#http#cleanup_curl_config(l:req.curl_config)
    silent! redrawstatus

    if !empty(l:req.error_buffer) && empty(l:req.response_buffer)
        call s:notify_failure(l:req, 'request error: ' . trim(l:req.error_buffer))
        return
    endif

    try
        let l:json = json_decode(l:req.response_buffer)
    catch
        call s:notify_failure(l:req, 'failed to parse JSON response: ' . v:exception)
        return
    endtry
    if type(l:json) != v:t_dict
        if !empty(l:req.error_buffer)
            call s:notify_failure(l:req, 'request error: ' . trim(l:req.error_buffer))
        else
            call s:notify_failure(l:req, 'invalid JSON response: expected object')
        endif
        return
    endif

    let l:content = wplus#ai#provider#extract_content(l:json)
    if empty(l:content)
        " Providers that reject reasoning_effort get one retry without it, then
        " the value is remembered so later requests omit it.
        if !get(l:req, 'retried', 0) && wplus#ai#provider#is_reasoning_effort_error(l:json)
            let l:effort = wplus#ai#provider#payload_reasoning_effort(get(l:req, 'payload', ''))
            if !empty(l:effort)
                call wplus#ai#provider#mark_reasoning_effort_rejected(l:effort)
                let l:retry_id = s:dispatch_command_request(
                    \ wplus#ai#provider#strip_reasoning_effort(l:req.payload),
                    \ l:req.on_content, get(l:req, 'purpose', 'command'),
                    \ get(l:req, 'on_error', v:null), 1)
                if !empty(l:retry_id)
                    return
                endif
            endif
        endif
        let l:err = wplus#ai#provider#extract_error(l:json)
        if !empty(l:err)
            call s:notify_failure(l:req, 'API Error: ' . l:err)
        else
            call s:notify_failure(l:req, 'No content returned from AI'
                \ . wplus#ai#provider#empty_content_reason(l:json), 1)
        endif
        return
    endif

    let l:cleaned = wplus#ai#security#sanitize_text(l:content)
    call s:invoke_callback('ai', 'response callback failed', l:req.on_content, [l:cleaned])
endfunction

function! s:suggest_ready() abort
    if g:wplus_ai_provider !=# 'ollama' && empty(g:wplus_ai_api_key)
        return 0
    endif
    return !empty(wplus#ai#provider#get_completion_model())
endfunction

function! wplus#ai#http#send_suggest_request(prefix, suffix, prompt, OnComplete) abort
    let s:last_suggest_blocked = 0
    if !s:suggest_ready()
        return 0
    endif

    let l:fim = wplus#ai#provider#use_ollama_fim()
    if l:fim
        if wplus#ai#security#is_sensitive(a:prefix . "\n" . a:suffix)
            let s:last_suggest_blocked = 1
            return 0
        endif
        let l:endpoint = g:wplus_ai_ollama_host . '/api/generate'
        let l:headers = ['Content-Type: application/json', 'Authorization: Bearer ollama']
        let l:payload = wplus#ai#provider#build_suggest_payload(a:prefix, a:suffix)
    else
        if wplus#ai#security#is_sensitive(a:prefix . "\n" . a:suffix . "\n" . a:prompt)
            let s:last_suggest_blocked = 1
            return 0
        endif
        let l:endpoint = wplus#ai#provider#get_endpoint({'purpose': 'suggest'})
        let l:headers = wplus#ai#provider#get_headers()
        if empty(l:headers) | return 0 | endif
        let l:payload = wplus#ai#provider#build_suggest_payload(a:prefix, a:suffix)
    endif

    if empty(l:payload) || strlen(l:payload) > g:wplus_ai_request_max_bytes
        return 0
    endif

    if type(s:suggest_job) == v:t_job
        silent! call job_stop(s:suggest_job)
        let s:suggest_job = v:null
    endif
    call wplus#ai#http#cleanup_curl_config(s:suggest_curl_config)

    let l:request_id = reltimestr(reltime())
    let l:transport = wplus#ai#http#build_curl_command(l:endpoint, l:headers, g:wplus_ai_suggest_timeout)
    if empty(l:transport.cmd)
        return 0
    endif
    let s:suggest_curl_config = l:transport.config

    let s:suggest_request = {
        \ 'id': l:request_id,
        \ 'model': wplus#ai#provider#get_completion_model(),
        \ 'line': line('.'),
        \ 'col': col('.'),
        \ 'bufnr': bufnr('%'),
        \ 'changedtick': b:changedtick,
        \ 'prefix': a:prefix,
        \ 'suffix': a:suffix,
        \ 'response_buffer': '',
        \ 'error_buffer': '',
        \ 'fim': l:fim,
        \ 'on_complete': a:OnComplete,
        \ }

    let l:job = job_start(l:transport.cmd, {
        \ 'in_mode': 'raw',
        \ 'out_cb': function('s:on_suggest_response', [l:request_id]),
        \ 'close_cb': function('s:on_suggest_response_complete', [l:request_id]),
        \ 'err_cb': function('s:on_suggest_error', [l:request_id])
        \ })
    if type(l:job) == v:t_job
        let s:suggest_job = l:job
        call wplus#ai#http#write_payload_stdin(l:job, l:payload)
        return 1
    else
        let l:request = copy(s:suggest_request)
        let s:suggest_request = {}
        call wplus#ai#http#cleanup_curl_config(s:suggest_curl_config)
        call s:invoke_callback('ai', 'suggest error handler failed', l:request.on_complete,
                    \ [l:request, {'error': {'message': 'failed to start suggestion request'}}])
        return 0
    endif
endfunction

function! s:on_suggest_response(request_id, channel, msg) abort
    if empty(s:suggest_request) || s:suggest_request.id !=# a:request_id
        return
    endif
    let s:suggest_request.response_buffer .= a:msg . "\n"
    if strlen(s:suggest_request.response_buffer) > g:wplus_ai_response_max_bytes
        if type(s:suggest_job) == v:t_job
            silent! call job_stop(s:suggest_job)
            let s:suggest_job = v:null
        endif
        let s:suggest_request.response_buffer = ''
        let s:suggest_request.error_buffer = 'suggestion response exceeded g:wplus_ai_response_max_bytes'
    endif
endfunction

function! s:on_suggest_error(request_id, channel, msg) abort
    if !empty(s:suggest_request) && s:suggest_request.id ==# a:request_id
        let s:suggest_request.error_buffer .= a:msg . "\n"
    endif
endfunction

function! s:on_suggest_response_complete(request_id, channel) abort
    try
        call s:dispatch_suggest_response(a:request_id)
    catch
        call wplus#util#log_exception('ai', 'suggest handler failed', v:exception)
        call wplus#util#warn_msg('ai', 'suggest handler failed: ' . v:exception)
    endtry
endfunction

function! s:dispatch_suggest_response(request_id) abort
    if empty(s:suggest_request) || s:suggest_request.id !=# a:request_id
        return
    endif
    let l:request = copy(s:suggest_request)
    let s:suggest_request = {}
    let s:suggest_job = v:null
    call wplus#ai#http#cleanup_curl_config(s:suggest_curl_config)

    if !empty(l:request.error_buffer) && empty(l:request.response_buffer)
        let l:json = {'error': {'message': trim(l:request.error_buffer)}}
    else
        try
            let l:json = json_decode(l:request.response_buffer)
        catch
            let l:json = {'error': {'message': 'invalid suggestion response: ' . v:exception}}
        endtry
        if type(l:json) != v:t_dict
            let l:msg = !empty(l:request.error_buffer) ? trim(l:request.error_buffer) : 'invalid suggestion response: expected object'
            let l:json = {'error': {'message': l:msg}}
        endif
    endif

    call s:invoke_callback('ai', 'suggest callback failed', l:request.on_complete, [l:request, l:json])
endfunction

function! wplus#ai#http#_test_suggest_ready() abort
    return s:suggest_ready()
endfunction

function! wplus#ai#http#_test_suggest_blocked() abort
    return s:last_suggest_blocked
endfunction

function! wplus#ai#http#cancel_suggest() abort
    if type(s:suggest_job) == v:t_job
        silent! call job_stop(s:suggest_job)
    endif
    let s:suggest_job = v:null
    let s:suggest_request = {}
    call wplus#ai#http#cleanup_curl_config(s:suggest_curl_config)
endfunction

function! wplus#ai#http#cancel_request(request_id) abort
    if !has_key(s:command_requests, a:request_id) | return | endif
    let l:req = remove(s:command_requests, a:request_id)
    if type(l:req.job) == v:t_job
        silent! call job_stop(l:req.job)
    endif
    call wplus#ai#http#cleanup_curl_config(l:req.curl_config)
    silent! redrawstatus
endfunction

function! wplus#ai#http#cancel_all() abort
    for [l:req_id, l:req] in items(s:command_requests)
        if type(l:req.job) == v:t_job
            silent! call job_stop(l:req.job)
        endif
        call wplus#ai#http#cleanup_curl_config(l:req.curl_config)
    endfor
    let s:command_requests = {}
    silent! redrawstatus

    if type(s:suggest_job) == v:t_job
        silent! call job_stop(s:suggest_job)
        let s:suggest_job = v:null
    endif
    let s:suggest_request = {}
    call wplus#ai#http#cleanup_curl_config(s:suggest_curl_config)
endfunction

function! wplus#ai#http#is_busy() abort
    return !empty(s:command_requests)
endfunction
