" test/test_lsp_python_venv.vim — Test Python project root & virtualenv LSP integration

function! s:make_fake_venv(base, name) abort
    let l:venv = a:base . '/' . a:name
    let l:bin_dir = l:venv . (has('win32') ? '/Scripts' : '/bin')
    call mkdir(l:bin_dir, 'p')
    let l:py = l:bin_dir . (has('win32') ? '/python.exe' : '/python')
    call writefile(['#!/bin/sh', 'exit 0'], l:py)
    if exists('*setfperm')
        call setfperm(l:py, 'rwxr-xr-x')
    endif
    return [l:venv, l:py]
endfunction

function! Test_root_detects_python_markers() abort
    call wplus#root#setup()
    call wplus#root#clear_cache()

    let l:tmp = tempname()
    let l:sub = l:tmp . '/pkg/mod'
    call mkdir(l:sub, 'p')
    call writefile(['[project]', 'name = "demo"'], l:tmp . '/pyproject.toml')
    call writefile(['print("hi")'], l:sub . '/app.py')

    try
        execute 'edit! ' . fnameescape(l:sub . '/app.py')
        call assert_equal(resolve(l:tmp), resolve(wplus#root#find_root()),
            \ 'pyproject.toml should mark the Python project root')
    finally
        bwipeout!
        call wplus#root#clear_cache()
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_lsp_find_python_venv_from_project_root() abort
    call wplus#lsp#setup()
    let l:orig_venv = $VIRTUAL_ENV
    let l:orig_conda = $CONDA_PREFIX
    let l:has_opt = exists('g:wplus_python_venv')
    let l:orig_opt = l:has_opt ? g:wplus_python_venv : ''

    let $VIRTUAL_ENV = ''
    let $CONDA_PREFIX = ''
    let g:wplus_python_venv = ''

    let l:tmp1 = tempname()
    let l:tmp2 = tempname()
    let l:tmp3 = tempname()
    call mkdir(l:tmp1, 'p')
    call mkdir(l:tmp2, 'p')
    call mkdir(l:tmp3, 'p')

    try
        let [l:venv1, l:py1] = s:make_fake_venv(l:tmp1, '.venv')
        call assert_equal(l:venv1, wplus#lsp#_test_find_python_venv(l:tmp1),
            \ 'Should detect .venv under project root')

        let [l:venv2, l:py2] = s:make_fake_venv(l:tmp2, 'venv')
        call assert_equal(l:venv2, wplus#lsp#_test_find_python_venv(l:tmp2),
            \ 'Should detect venv under project root')

        call assert_equal('', wplus#lsp#_test_find_python_venv(l:tmp3),
            \ 'Should return empty string when no virtualenv exists')
    finally
        let $VIRTUAL_ENV = l:orig_venv
        let $CONDA_PREFIX = l:orig_conda
        if l:has_opt
            let g:wplus_python_venv = l:orig_opt
        else
            unlet! g:wplus_python_venv
        endif
        call delete(l:tmp1, 'rf')
        call delete(l:tmp2, 'rf')
        call delete(l:tmp3, 'rf')
    endtry
endfunction

function! Test_lsp_find_python_venv_respects_env_and_option() abort
    call wplus#lsp#setup()
    let l:orig_venv = $VIRTUAL_ENV
    let l:orig_conda = $CONDA_PREFIX
    let l:has_opt = exists('g:wplus_python_venv')
    let l:orig_opt = l:has_opt ? g:wplus_python_venv : ''

    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    try
        let [l:proj_venv, l:proj_py] = s:make_fake_venv(l:tmp, '.venv')
        let [l:env_venv, l:env_py] = s:make_fake_venv(l:tmp, 'active_env')
        let [l:opt_venv, l:opt_py] = s:make_fake_venv(l:tmp, 'custom_opt_env')

        let $CONDA_PREFIX = ''
        let $VIRTUAL_ENV = l:env_venv
        let g:wplus_python_venv = ''
        call assert_equal(l:env_venv, wplus#lsp#_test_find_python_venv(l:tmp),
            \ 'Active $VIRTUAL_ENV should take precedence over .venv')

        let g:wplus_python_venv = l:opt_venv
        call assert_equal(l:opt_venv, wplus#lsp#_test_find_python_venv(l:tmp),
            \ 'Explicit g:wplus_python_venv should take precedence over $VIRTUAL_ENV')
    finally
        let $VIRTUAL_ENV = l:orig_venv
        let $CONDA_PREFIX = l:orig_conda
        if l:has_opt
            let g:wplus_python_venv = l:orig_opt
        else
            unlet! g:wplus_python_venv
        endif
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_lsp_build_server_env_for_python() abort
    call wplus#lsp#setup()
    let l:orig_venv = $VIRTUAL_ENV
    let l:orig_conda = $CONDA_PREFIX
    let l:has_opt = exists('g:wplus_python_venv')
    let l:orig_opt = l:has_opt ? g:wplus_python_venv : ''

    let $VIRTUAL_ENV = ''
    let $CONDA_PREFIX = ''
    let g:wplus_python_venv = ''

    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    try
        let [l:venv, l:py] = s:make_fake_venv(l:tmp, '.venv')
        let l:env = wplus#lsp#_test_build_server_env('python', l:tmp)
        call assert_equal(l:venv, get(l:env, 'VIRTUAL_ENV', ''),
            \ 'Server env should set VIRTUAL_ENV to detected venv')
        let l:expected_bin = l:venv . (has('win32') ? '/Scripts' : '/bin')
        call assert_true(stridx(get(l:env, 'PATH', ''), l:expected_bin) == 0,
            \ 'Server env PATH should prepend the venv bin directory')

        call assert_equal({}, wplus#lsp#_test_build_server_env('go', l:tmp),
            \ 'Non-python filetypes should not get Python venv env overrides')
    finally
        let $VIRTUAL_ENV = l:orig_venv
        let $CONDA_PREFIX = l:orig_conda
        if l:has_opt
            let g:wplus_python_venv = l:orig_opt
        else
            unlet! g:wplus_python_venv
        endif
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_lsp_workspace_configuration_response_for_python() abort
    call wplus#lsp#setup()
    let l:py = '/tmp/proj/.venv/bin/python'
    let l:items = [
        \ {'section': 'python'},
        \ {'section': 'python.pythonPath'},
        \ {'section': 'other'},
        \ ]
    let l:res = wplus#lsp#_test_workspace_configuration_items('python', l:py, l:items)
    call assert_equal([{'pythonPath': l:py}, l:py, {}], l:res,
        \ 'workspace/configuration should return pythonPath for python sections')
endfunction
