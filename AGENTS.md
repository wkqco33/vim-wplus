# AGENTS.md — vim-wplus

Follow the global agent guidelines. This file defines project-specific rules
for Vim compatibility, user behavior, architecture, and verification.

## Runtime and Vimscript

- Target Vim 9.1+ with `+job +channel +popupwin +signs +textprop`.
  Tests use Bash and Vim's built-in `assert_*` / `v:errors`.
  Optional external tools (git, LSP servers, formatters) are listed in
  [SETUP.md](SETUP.md).
- Keep the existing Vimscript module layout and `g:wplus_*` interfaces.
  Register new user-facing modules in `s:modules` in `plugin/wplus.vim` in
  dependency order.
- Internal implementation modules live under `autoload/wplus/<module>/`
  (`lsp/`, `ai/`, `markdown/`, `explorer/`, `finder/`). Keep public
  `wplus#<module>#*` APIs as thin wrappers when splitting internals.
- Every function must use `abort` and explicit variable scopes. Specify regex
  magic mode (`\m`, `\v`, `\M`, `\V`) and case sensitivity (`\C`, `\c`,
  `=~#`, `=~?`) so user options do not change behavior.
- Keep modules focused and under roughly 500 lines. Separate pure transforms
  from editor, filesystem, network, and buffer I/O. Do not create
  `part1`/`utils2` style files.

## Options and Keymaps

- New `g:wplus_*` options must be registered in `s:known_options` in
  `autoload/wplus/health.vim` and validated in `autoload/wplus/config.vim`
  (`wplus#config#validate()`, table-driven by type/range). Document defaults
  and descriptions in [.vimrc.example](.vimrc.example) and
  [docs/config.md](docs/config.md); update [doc/wplus.txt](doc/wplus.txt)
  for user-visible behavior.
- Preserve native Vim keys (`.`, `<C-a>`, `<C-x>`, `<Tab>`, etc.) by default.
  VS Code/LSP compatibility keymaps must remain opt-in options.
- A complete mapping that prefixes another mapping in the same mode adds a
  `timeoutlen` delay. Use at least two characters after `<leader>` (for
  example `<leader>ff`, `<leader>fb`) and run the keymap checks including
  `wplus#health#shadowed_maps()`.
- Verify keymap changes with `:WplusKeys` and update
  [doc/wplus.txt](doc/wplus.txt), [.vimrc.example](.vimrc.example), and
  [docs/keymaps.md](docs/keymaps.md).

## Search and Palette Popups

- Collect action lists when opening a popup; filter by name and aliases while
  typing and show the active window/mode keymap.
- Handle input only while the popup has focus. Separate search text from
  navigation keys; support keyboard search, select, and cancel. `Esc` must
  restore the original window and cursor position.
- Execute only registered project commands/functions. Revalidate window,
  buffer, and job state immediately before execution and preserve existing
  input/preview/confirmation flows.
- Keep command-line filling behavior in keymap/command reference views.
  Action execution views must show `Enter` guidance and why an action is
  unavailable.

## AI Request Safety

- Block sensitive files (`.env` family, private keys, key/certificate
  extensions, `id_rsa*`) and hardcoded credential-like content before sending.
- Apply filename checks consistently across all AI paths: hover, chat,
  Ghost Text, completion, and context sources. Pure substring patterns such
  as `*token*` are excluded from filename blocking to avoid blocking ordinary
  source files (`tokenizer.py`); content checks still block secrets.
- Allow environment references (`$ENV_VAR`), config references (`cfg.key`),
  empty values, and documented example/placeholder values.
- Never print or log API keys or secret values.

## Tests

Feature additions and bug fixes follow TDD: add an observable failing test,
run `./test/run.sh <name>`, implement, then rerun.

- Declare tests at top level with no indentation:
  `function! Test_example() abort` (letters, digits, underscores only).
  Each test file runs in a fresh Vim process using `test/vimrc`; the runner
  also accepts `function Test_example()` and spacing before `()`.
- The runner accepts names, paths, or globs and multiple targets:
  `./test/run.sh pairs config`, `./test/run.sh test/test_lsp_*.vim`.
  `--list` lists tests, `--timings` prints per-file seconds, and `--quiet`
  prints only failures plus the summary.
- Failures are reported per `Test_*` function with the file name; a source
  failure skips the remaining tests. An early Vim exit (`qa!`), a crash, or a
  missing report is a failure. A hung file fails after `WPLUS_TEST_TIMEOUT`
  seconds (default 30, 0 disables).
- Use `--fail-fast` while iterating on a failing suite. Use `--isolate` when
  a test depends on or leaks process-global state (options, buffers, timers,
  cwd); it reruns each `Test_*` in its own Vim process.
- `-j N` runs test files in parallel (default 1). Files are isolated, so keep
  tests parallel-safe: use `tempname()` for writable fixtures and do not rely
  on fixed shared paths or global filesystem side effects.
- On failure, `WPLUS_TEST_KEEP=1 ./test/run.sh --keep` preserves stdout, stderr,
  verbose logs, and per-file reports under the printed temp directory.
- Use fakes or local fixtures for external calls. AI tests must not perform
  real HTTP; assert payloads or blocking behavior. Add
  `wplus#<module>#_test_<name>()` entry points only when internal access is
  necessary; keep test helpers out of public paths.
- Close created buffers/popups and restore changed options/keymaps/globals.
  Use `WaitUntil({-> condition}, timeout_ms)` from `test/vimrc` for async
  waits instead of ad-hoc fixed sleeps. Keep large test files split by
  concern. See [test/README.md](test/README.md).
- Run focused tests for small changes; run the full suite when touching
  shared logic or multiple modules.

## Verification

| Change scope | Verification |
| --- | --- |
| Docs | `git diff --check`; compare changed paths/commands/descriptions with behavior |
| Feature or bug fix | `./test/run.sh <name>`; full `./test/run.sh` if shared |
| `autoload/`, `plugin/` | `vint --style autoload plugin` |
| Module addition, load order, initialization | `vim -Nu NONE -i NONE -n -es -S test/load_check.vim -c 'qa!'` (exit 0 and `load_errors.txt` empty) |
| Options | `./test/run.sh config health`; also keymaps when mappings change |
| Keymaps / health UI | `./test/run.sh keymaps health`; inspect `:WplusHealth` with `vim -Nu test/vimrc -i NONE -n -c 'WplusHealth'` |
| `test/run.sh` | `bash test/test_harness.sh`; add or extend a guard for every runner behavior change (exit status, report format, timeout, options) |
| `install.sh`, `.vimrc.example` | `bash test/test_install.sh` |
| Search / palette popup | Test search, execution targets, cancel, and unavailable state; check keyboard flow in a narrow terminal |

CI runs `vint`, source/load checks, the full test suite, and harness safeguards
on Linux and macOS. See [.github/workflows/lint.yml](.github/workflows/lint.yml).
