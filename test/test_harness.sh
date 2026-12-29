#!/usr/bin/env bash
# Integration test for the Vim test runner (test/run.sh).
#
# Two guards are covered:
#   1. A test file with no Test_* functions is rejected (vacuous pass).
#   2. A Test_* function that raises a Vim error is reported with the actual
#      error, not as "vim exited before reporting". Silent-ex mode (-es)
#      swallows messages, so without an explicit catch the cause is invisible
#      and a macOS-only failure cannot be diagnosed from CI logs.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/test"
cp "$repo/test/run.sh" "$tmp/test/run.sh"
cp "$repo/test/vimrc" "$tmp/test/vimrc"
chmod +x "$tmp/test/run.sh"

# ── guard 1: a file without Test_* functions must not pass ────────────────
printf '" This file intentionally contains no Test_* functions.\n' > "$tmp/test/test_empty.vim"

output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" empty; } 2>&1)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
    echo "FAIL: runner accepted a test file with no Test_* functions" >&2
    echo "$output" >&2
    exit 1
fi
if [[ "$output" != *"contains no Test_* functions"* ]]; then
    echo "FAIL: runner failed for an unexpected reason" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: empty test files are rejected"

# ── guard 2: a raised Vim error must be reported with its message ─────────
cat > "$tmp/test/test_raises.vim" <<'VIM'
function! Test_raises_a_vim_error() abort
    call assert_equal(1, 1)
    call wplus_harness_no_such_function()
endfunction
VIM

output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" raises; } 2>&1)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
    echo "FAIL: runner passed a test that raised a Vim error" >&2
    echo "$output" >&2
    exit 1
fi
if [[ "$output" != *"E117"* ]]; then
    echo "FAIL: runner hid the raised Vim error (cause not in output)" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: raised Vim errors are reported with their message"

# ── guard 3: a test that quits early must not pass vacuously ───────────────
cat > "$tmp/test/test_early_exit.vim" <<'VIM'
function! Test_quits_before_reporting() abort
    qa!
endfunction
VIM

output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" early_exit; } 2>&1)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
    echo "FAIL: runner passed a test that exited before reporting" >&2
    echo "$output" >&2
    exit 1
fi
if [[ "$output" != *"exited before reporting"* ]]; then
    echo "FAIL: runner failed for an unexpected reason (early exit)" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: early Vim exit is reported as failure"

# ── guard 4: a hung test times out instead of blocking forever ────────────
cat > "$tmp/test/test_hangs.vim" <<'VIM'
function! Test_sleeps_forever() abort
    sleep 5
    call assert_equal(1, 1)
endfunction
VIM

output="$({ WPLUS_TEST_TIMEOUT=1 VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" hangs; } 2>&1)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
    echo "FAIL: runner accepted a timed out test" >&2
    echo "$output" >&2
    exit 1
fi
if [[ "$output" != *"timed out after 1s"* ]]; then
    echo "FAIL: runner failed for an unexpected reason (timeout)" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: hung tests time out"

# ── guard 5: failures name the failing Test_* function ────────────────────
cat > "$tmp/test/test_attrib.vim" <<'VIM'
function! Test_alpha_passes() abort
    call assert_equal(1, 1)
endfunction

function! Test_beta_fails() abort
    call assert_equal(1, 2, 'beta mismatch')
endfunction
VIM

output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" attrib; } 2>&1)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
    echo "FAIL: runner passed a failing assertion" >&2
    exit 1
fi
if [[ "$output" != *"Test_beta_fails:"* ]] || [[ "$output" != *"beta mismatch"* ]]; then
    echo "FAIL: runner did not attribute the failure to Test_beta_fails" >&2
    echo "$output" >&2
    exit 1
fi
if [[ "$output" == *"Test_alpha_passes:"* ]]; then
    echo "FAIL: passing test appears in failure details" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: failures are attributed to their Test_* function"

# ── guard 6: source errors are reported and tests are skipped ─────────────
marker="$tmp/source_marker"
cat > "$tmp/test/test_source_fail.vim" <<'VIM'
call wplus_harness_no_such_source_function()

function! Test_ran_after_source_error() abort
    call writefile(['ran'], $WPLUS_HARNESS_MARKER)
endfunction
VIM

output="$({ WPLUS_HARNESS_MARKER="$marker" VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" source_fail; } 2>&1)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
    echo "FAIL: runner passed a file whose source raised an error" >&2
    exit 1
fi
if [ -f "$marker" ]; then
    echo "FAIL: runner executed Test_* after the source step failed" >&2
    exit 1
fi
if [[ "$output" != *"(source)"* ]] || [[ "$output" != *"E117"* ]]; then
    echo "FAIL: source failure was not reported with its cause" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: source errors are reported and tests are skipped"

# ── guard 7: paths containing spaces still work ───────────────────────────
spaced="$tmp/repo with space"
mkdir -p "$spaced/test"
cp "$repo/test/run.sh" "$spaced/test/run.sh"
cp "$repo/test/vimrc" "$spaced/test/vimrc"
chmod +x "$spaced/test/run.sh"
cat > "$spaced/test/test_space_ok.vim" <<'VIM'
function! Test_space_path() abort
    call assert_equal(1, 1)
endfunction
VIM

output="$({ VIM_BIN="${VIM_BIN:-vim}" "$spaced/test/run.sh" space_ok; } 2>&1)" && status=0 || status=$?
if [ "$status" -ne 0 ]; then
    echo "FAIL: runner failed for a repository path containing spaces" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: paths containing spaces are handled"

# ── guard 8: --help and --list ────────────────────────────────────────────
cat > "$tmp/test/test_space_ok.vim" <<'VIM'
function! Test_space_ok() abort
    call assert_equal(1, 1)
endfunction
VIM
output="$("$tmp/test/run.sh" --help 2>&1)" && status=0 || status=$?
if [ "$status" -ne 0 ] || [[ "$output" != *"Usage: test/run.sh"* ]]; then
    echo "FAIL: --help did not print usage and exit 0" >&2
    echo "$output" >&2
    exit 1
fi
output="$("$tmp/test/run.sh" --list 2>&1)" && status=0 || status=$?
if [ "$status" -ne 0 ] || [[ "$output" != *"space_ok"* ]]; then
    echo "FAIL: --list did not list test names" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: --help and --list work"

# ── guard 9: explicit paths, globs, and missing tests (exit 2) ───────────
output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" "$tmp/test/test_space_ok.vim"; } 2>&1)" && status=0 || status=$?
if [ "$status" -ne 0 ]; then
    echo "FAIL: explicit test path did not run" >&2
    echo "$output" >&2
    exit 1
fi
output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" "$tmp/test/test_attr*.vim"; } 2>&1)" && status=0 || status=$?
if [ "$status" -eq 0 ] || [[ "$output" != *"Test_beta_fails:"* ]]; then
    echo "FAIL: quoted glob did not select the matching test file" >&2
    echo "$output" >&2
    exit 1
fi
output="$({ "$tmp/test/run.sh" no_such_test_xyz; } 2>&1)" && status=0 || status=$?
if [ "$status" -ne 2 ]; then
    echo "FAIL: missing test should exit 2 (got $status)" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: paths, globs, and missing tests are handled"

# ── guard 10: --quiet and --timings ───────────────────────────────────────
output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" --quiet space_ok; } 2>&1)" && status=0 || status=$?
if [ "$status" -ne 0 ] || [[ "$output" == *"ok   test_space_ok"* ]]; then
    echo "FAIL: --quiet should hide passing test lines" >&2
    echo "$output" >&2
    exit 1
fi
output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" --timings space_ok; } 2>&1)" && status=0 || status=$?
if [ "$status" -ne 0 ] || ! printf '%s\n' "$output" | grep -Eq 'test_space_ok: [0-9]+s'; then
    echo "FAIL: --timings did not print a per-file duration" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: --quiet and --timings work"

# ── guard 11: --fail-fast stops after the first failing file ──────────────
cat > "$tmp/test/test_fail_a.vim" <<'VIM'
function! Test_a_fails() abort
    call assert_equal(1, 2, 'first failure')
endfunction
VIM
cat > "$tmp/test/test_fail_b.vim" <<'VIM'
function! Test_b_fails() abort
    call assert_equal(1, 2, 'second failure')
endfunction
VIM
output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" --fail-fast fail_a fail_b; } 2>&1)" && status=0 || status=$?
if [ "$status" -eq 0 ] || [[ "$output" != *"FAIL test_fail_a"* ]] || [[ "$output" == *"FAIL test_fail_b"* ]]; then
    echo "FAIL: --fail-fast did not stop after the first failing file" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: --fail-fast stops after the first failing file"

# ── guard 12: --isolate runs each Test_* in a fresh Vim process ───────────
cat > "$tmp/test/test_iso.vim" <<'VIM'
function! Test_a_leaks_global() abort
    let g:wplus_harness_leak = 1
    call assert_equal(1, 1)
endfunction

function! Test_b_expects_clean_global() abort
    call assert_false(exists('g:wplus_harness_leak'), 'global must not leak between tests')
endfunction
VIM
output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" iso; } 2>&1)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
    echo "FAIL: shared process should expose the leaked global" >&2
    echo "$output" >&2
    exit 1
fi
output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" --isolate iso; } 2>&1)" && status=0 || status=$?
if [ "$status" -ne 0 ]; then
    echo "FAIL: --isolate did not isolate Test_* functions" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: --isolate isolates Test_* functions"

# ── guard 13: -j runs test files in parallel ──────────────────────────────
cat > "$tmp/test/test_par_a.vim" <<'VIM'
function! Test_par_a() abort
    call assert_equal(1, 1)
endfunction
VIM
cat > "$tmp/test/test_par_b.vim" <<'VIM'
function! Test_par_b() abort
    call assert_equal(1, 1)
endfunction
VIM
output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" -j 2 par_a par_b; } 2>&1)" && status=0 || status=$?
if [ "$status" -ne 0 ] || [[ "$output" != *"ok   test_par_a"* ]] || [[ "$output" != *"ok   test_par_b"* ]]; then
    echo "FAIL: -j 2 did not run both test files" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: -j runs test files in parallel"

# ── guard 14: alternate Test_* declaration styles are discovered ──────────
cat > "$tmp/test/test_alt_decl.vim" <<'VIM'
function Test_alt_no_bang() abort
    call assert_equal(1, 1)
endfunction

function!  Test_alt_spaced () abort
    call assert_equal(1, 1)
endfunction
VIM
output="$({ VIM_BIN="${VIM_BIN:-vim}" "$tmp/test/run.sh" alt_decl; } 2>&1)" && status=0 || status=$?
if [ "$status" -ne 0 ] || ! printf '%s\n' "$output" | grep -q 'PASSED (1 test files)'; then
    echo "FAIL: runner did not discover alternate Test_* declarations" >&2
    echo "$output" >&2
    exit 1
fi
echo "PASS: alternate Test_* declaration styles are discovered"
