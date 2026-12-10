# AGENTS.md — vim-wplus Guidelines

Development guidelines for **vim-wplus**. All features and bug fixes follow **TDD (Red-Green-Refactor)**.

## 1. Core Principles

1. **Zero External Dependencies**: Plugin loading, shared UI, and the test runner must work with **Vim 9.1+ built-ins** (`+job +channel +popupwin +signs`). Document optional external tools (Git, LSP servers, formatters) in `SETUP.md`.
2. **Keymap Hygiene**:
   - Never override native Vim keys globally (`.`, `<C-a>`, `<C-x>`, `<Tab>`, etc.).
   - Never create prefix shadows (a shorter map must not prefix a longer map and trigger `timeoutlen` delay; use 2+ char namespaces like `<leader>ff`, `<leader>fb`).
   - All keymap changes must pass `autoload/wplus/health.vim` checks.
3. **Fail-Closed Security & Privacy**:
   - AI requests must block `.env` files, private keys, and literal secrets (`api_key = '...'`).
   - Safe references (`$ENV_VAR`, `cfg.key`, `''`, placeholders) must pass without false positives.

## 2. TDD Workflow & Verification Gates

1. **RED**: Add a failing test in `test/test_<feature>.vim` and confirm it fails:
   ```bash
   ./test/run.sh <feature>   # e.g. ./test/run.sh ai_providers
   ```
2. **GREEN**: Implement the minimal change in `autoload/wplus/<module>.vim` and confirm it passes `./test/run.sh <feature>`.
3. **REFACTOR & VERIFY**: Run the full gates before finishing:
   ```bash
   ./test/run.sh                                          # full suite
   ./test/run.sh keymaps health                           # keymap conflicts & unregistered options
   vim -Nu NONE -i NONE -n -es -S test/load_check.vim -c 'qa!'  # load + setup() check (check load_errors.txt)
   vint --style autoload plugin                           # lint (rules in .vintrc.yaml)
   ```
   - Also run `bash test/test_harness.sh` if modifying `test/run.sh`, `bash test/test_install.sh` if modifying `install.sh` or `.vimrc.example`, and `vim -Nu test/vimrc -i NONE -n -c 'WplusHealth'` to inspect the interactive health report.

## 3. Testing Rules & Patterns

`test/run.sh` runs each `test/test_*.vim` in an isolated Vim process with `test/vimrc`, invokes every top-level `Test_*()` function, and fails if `v:errors` is non-empty or Vim exits early.

```vim
function! Test_my_feature_behavior() abort
    call wplus#my_module#setup()
    enew!
    setlocal buftype=nofile bufhidden=wipe noswapfile

    call setline(1, ['line 1', 'line 2'])
    call assert_equal('expected', wplus#my_module#do_something())

    bwipeout!
endfunction
```

- **Top-level `Test_*` signature**: `test/run.sh` discovers tests via `^function! \(Test_[A-Za-z0-9_]*\)()`, so `Test_*` functions must start at column 0 with `function! Test_...() abort` and take no arguments.
- **No network I/O**: Never send real HTTP requests; validate constructed payload dicts/JSON via `json_decode()`.
- **Test observable behavior**: Prefer asserting public/observable behavior so tests survive refactors. Only when `s:` internals must be unit-tested or mocked directly, expose a `wplus#<module>#_test_<func>()` bridge at the bottom of the module.
- **Clean up state**: `bwipeout!` created buffers, close opened popups, and restore modified options/mappings.

## 4. Module / Option / Keymap Checklist

- **New `g:wplus_*` option**:
  - Register it in `s:known_options` inside `autoload/wplus/health.vim` (unregistered options trigger `:WplusHealth` warnings).
  - Add bounds/type validation in `s:validate_config()` in `plugin/wplus.vim` if numeric.
  - Sync default and description in `.vimrc.example` and `docs/config.md`.
- **Keymap changes**:
  - Verify no prefix shadows (`wplus#health#shadowed_maps()`).
  - Update `doc/wplus.txt`, `.vimrc.example`, and `docs/keymaps.md`, and ensure `:WplusKeys` reflects registered keys.
- **New module**:
  - Register it in `s:modules` (load order) inside `plugin/wplus.vim`.

## 5. Action Search & Popup UI

- Search by action name and alias; display live keymaps resolved for the current window and mode. Snapshot source data on popup open and filter while typing.
- Process input only while the popup has focus. Keep search characters separate from navigation keys, support keyboard search/select/cancel, and restore the original cursor/window on `Esc`.
- Execute only explicit project commands/functions—never evaluate query or user-keymap strings as targets. Recheck target window, buffer, and availability right before execution, following existing input/preview/confirmation flows.
- Keep cmdline-fill behavior in keymap/command reference views; show `Enter` action hints in executable views and display text reasons for unavailable actions.
- Cover search, execution target, cancel, and unavailable states in automated tests (using test doubles for external calls); manually verify narrow terminal windows and keyboard flow when changing popup behavior.

## 6. Vimscript Conventions

- Always add `abort` to every function: `function! s:my_func(arg1) abort`.
- Always use explicit scope prefixes: `l:` (local), `a:` (arg), `s:` (script), `g:` (global), `b:` (buffer), `w:`/`t:`/`v:`.
- Always specify regex mode (`\v`, `\m`, `\c`, `\C`) so patterns are independent of user `&magic` and `&ignorecase`.
- Keep `autoload/` and `plugin/` clean under `vint --style autoload plugin` (`.vintrc.yaml`).
