" test/test_lsp_csharp.vim — Test C# LSP config, languageId mapping, and root detection

function! Test_lsp_csharp_default_server_config() abort
    call wplus#lsp#setup()
    call assert_true(has_key(g:wplus_lsp_servers, 'cs'), 'g:wplus_lsp_servers must include cs')
    let l:cfg = g:wplus_lsp_servers['cs']
    call assert_equal(v:t_list, type(l:cfg), 'cs config must be a candidate list')
    call assert_equal(3, len(l:cfg), 'cs config must include csharp-ls and omnisharp fallbacks')
    call assert_equal(['csharp-ls'], l:cfg[0].cmd)
    call assert_equal(['omnisharp', '--languageserver'], l:cfg[1].cmd)
    call assert_equal(['OmniSharp', '--languageserver'], l:cfg[2].cmd)

    let l:resolved = wplus#lsp#_test_resolve_server_config('cs', '/proj')
    call assert_false(empty(l:resolved), 'Resolved cs server command must not be empty')
endfunction

function! Test_lsp_csharp_language_id_mapping() abort
    call wplus#lsp#setup()
    call assert_equal('csharp', wplus#lsp#_test_language_id('cs'), 'cs filetype must map to csharp languageId')
    call assert_equal('go', wplus#lsp#_test_language_id('go'), 'Non-mapped filetypes must pass through unchanged')
    call assert_equal('python', wplus#lsp#_test_language_id('python'), 'python filetype must pass through unchanged')
endfunction

function! Test_lsp_csharp_root_detection_csproj_only() abort
    call wplus#root#setup()
    call wplus#root#clear_cache()

    let l:tmp = tempname()
    call mkdir(l:tmp, 'p')
    try
        call writefile(['<Project Sdk="Microsoft.NET.Sdk"></Project>'], l:tmp . '/App.csproj')
        let l:src = l:tmp . '/Program.cs'
        call writefile(['Console.WriteLine("hello");'], l:src)

        execute 'edit! ' . fnameescape(l:src)
        call wplus#root#clear_cache()
        call assert_equal(resolve(l:tmp), resolve(wplus#root#find_root()),
            \ 'Directory with .csproj should be detected as root when no .git or .sln exists')
    finally
        silent! bwipeout!
        call wplus#root#clear_cache()
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_lsp_csharp_root_detection_sln_prefers_solution_over_csproj() abort
    call wplus#root#setup()
    call wplus#root#clear_cache()

    let l:tmp = tempname()
    let l:app_dir = l:tmp . '/src/App'
    call mkdir(l:app_dir, 'p')
    try
        call writefile(['Microsoft Visual Studio Solution File'], l:tmp . '/MySol.sln')
        call writefile(['<Project Sdk="Microsoft.NET.Sdk"></Project>'], l:app_dir . '/App.csproj')
        let l:src = l:app_dir . '/Program.cs'
        call writefile(['Console.WriteLine("hello");'], l:src)

        execute 'edit! ' . fnameescape(l:src)
        call wplus#root#clear_cache()
        call assert_equal(resolve(l:tmp), resolve(wplus#root#find_root()),
            \ 'Enclosing .sln directory must take precedence over nested .csproj')
    finally
        silent! bwipeout!
        call wplus#root#clear_cache()
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_lsp_csharp_root_detection_slnx_prefers_solution_over_csproj() abort
    call wplus#root#setup()
    call wplus#root#clear_cache()

    let l:tmp = tempname()
    let l:app_dir = l:tmp . '/src/App'
    call mkdir(l:app_dir, 'p')
    try
        call writefile(['<Solution></Solution>'], l:tmp . '/MySol.slnx')
        call writefile(['<Project Sdk="Microsoft.NET.Sdk"></Project>'], l:app_dir . '/App.csproj')
        let l:src = l:app_dir . '/Program.cs'
        call writefile(['Console.WriteLine("hello");'], l:src)

        execute 'edit! ' . fnameescape(l:src)
        call wplus#root#clear_cache()
        call assert_equal(resolve(l:tmp), resolve(wplus#root#find_root()),
            \ 'Enclosing .slnx directory must take precedence over nested .csproj')
    finally
        silent! bwipeout!
        call wplus#root#clear_cache()
        call delete(l:tmp, 'rf')
    endtry
endfunction

function! Test_lsp_merges_default_servers_with_user_vimrc_config() abort
    let l:had_servers = exists('g:wplus_lsp_servers')
    let l:saved_servers = deepcopy(get(g:, 'wplus_lsp_servers', {}))
    try
        let g:wplus_lsp_servers = {'go': ['custom-gopls'], 'python': []}
        unlet! g:autoloaded_wplus_lsp
        runtime autoload/wplus/lsp.vim
        call wplus#lsp#setup()

        call assert_true(has_key(g:wplus_lsp_servers, 'cs'),
            \ 'Default cs server must be merged when user .vimrc defines g:wplus_lsp_servers without cs')
        call assert_equal(['custom-gopls'], g:wplus_lsp_servers['go'],
            \ 'User override for go must be preserved')
        call assert_equal([], g:wplus_lsp_servers['python'],
            \ 'Explicitly disabled filetype in user config must be preserved')
    finally
        if l:had_servers
            let g:wplus_lsp_servers = l:saved_servers
        else
            unlet! g:wplus_lsp_servers
        endif
        unlet! g:autoloaded_wplus_lsp
        runtime autoload/wplus/lsp.vim
    endtry
endfunction
