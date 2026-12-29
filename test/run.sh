#!/usr/bin/env bash
# Run the wplus test suite.
#
# Each test/test_*.vim is sourced in its own Vim process against test/vimrc.
# A test reports failures by appending to v:errors (via assert_*), which the
# runner writes to a per-file report. Any non-empty report fails the run, and
# a missing report means Vim exited before finishing.
#
# Env: VIM_BIN (default: vim)
#      WPLUS_TEST_TIMEOUT (seconds per test file, default: 30, 0 disables)
#      WPLUS_TEST_KEEP=1 (keep temporary logs after a failure)

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(dirname "$here")"
out="$(mktemp -d)"
keep_out=0
if [ -n "${WPLUS_TEST_KEEP:-}" ]; then
    keep_out=1
fi
cleanup() {
    if [ "$keep_out" -eq 0 ]; then
        rm -rf "$out"
    fi
}
trap cleanup EXIT

usage() {
    cat <<'EOF'
Usage: test/run.sh [options] [name|path|glob ...]

Run wplus Vim test files. A name matches test/<name>.vim (a leading test_ and
.vim suffix are accepted); paths and shell-style globs also work.

Options:
  -h, --help         Show this help
      --list         List test names without running them
  -q, --quiet        Only print failures and the summary
      --timings      Print elapsed seconds for each test file
      --fail-fast    Stop after the first failing test file
      --isolate      Run each Test_* function in a fresh Vim process
  -j, --jobs N       Run up to N test files in parallel (default: 1)
      --keep         Keep temporary logs after a failure

Environment:
  VIM_BIN            Vim executable (default: vim)
  WPLUS_TEST_TIMEOUT Seconds per test file, 0 disables (default: 30)
  WPLUS_TEST_KEEP=1  Same as --keep
EOF
}

usage_error() {
    echo "run.sh: $*" >&2
    echo "Try 'test/run.sh --help'." >&2
    exit 2
}

opt_list=0
opt_quiet=0
opt_timings=0
opt_fail_fast=0
opt_isolate=0
jobs=1
patterns=()

while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --list)
            opt_list=1
            ;;
        -q|--quiet)
            opt_quiet=1
            ;;
        --timings)
            opt_timings=1
            ;;
        --fail-fast)
            opt_fail_fast=1
            ;;
        --isolate)
            opt_isolate=1
            ;;
        --keep)
            keep_out=1
            ;;
        -j|--jobs)
            [ "$#" -ge 2 ] || usage_error "$1 requires an argument"
            jobs="$2"
            shift
            ;;
        --jobs=*)
            jobs="${1#*=}"
            ;;
        -j*)
            jobs="${1#-j}"
            ;;
        --)
            shift
            while [ "$#" -gt 0 ]; do
                patterns+=("$1")
                shift
            done
            break
            ;;
        -*)
            usage_error "unknown option: $1"
            ;;
        *)
            patterns+=("$1")
            ;;
    esac
    shift
done

case "$jobs" in
    ''|*[!0-9]*) usage_error "invalid job count: $jobs" ;;
esac
if [ "$jobs" -lt 1 ]; then
    usage_error "invalid job count: $jobs"
fi

VIM="${VIM_BIN:-vim}"
if ! command -v "$VIM" >/dev/null 2>&1; then
    echo "run.sh: '$VIM' not found on PATH" >&2
    exit 2
fi

# Fail early with a clear message instead of a confusing test crash when the
# Vim is older than the plugin's stated requirement (Vim 9.1+).
if ! "$VIM" -Nu NONE -i NONE -n -es \
        -c 'if v:version < 901 || !has("job") || !has("channel") || !has("popupwin") || !has("signs") || !has("textprop") | cquit 3 | endif' \
        -c 'qa!' </dev/null >/dev/null 2>&1; then
    echo "run.sh: '$VIM' must be Vim 9.1+ with +job +channel +popupwin +signs +textprop" >&2
    exit 2
fi

TIMEOUT="${WPLUS_TEST_TIMEOUT:-30}"
case "$TIMEOUT" in
    ''|*[!0-9]*) usage_error "invalid WPLUS_TEST_TIMEOUT: $TIMEOUT" ;;
esac

# Run a command with a wall-clock timeout using the first available portable
# mechanism. Newer macOS has no GNU timeout, and perl's alarm() is reset by
# exec(), so fall back to a background watchdog that kills the child.
run_with_timeout() {
    local secs="$1"
    shift
    if [ "$secs" -le 0 ]; then
        "$@"
        return $?
    fi
    if command -v timeout >/dev/null 2>&1; then
        timeout "$secs" "$@"
        return $?
    fi
    if command -v gtimeout >/dev/null 2>&1; then
        gtimeout "$secs" "$@"
        return $?
    fi
    "$@" &
    local pid=$!
    local waited=0
    while [ "$waited" -lt "$secs" ]; do
        if ! kill -0 "$pid" 2>/dev/null; then
            wait "$pid"
            return $?
        fi
        sleep 1
        waited=$((waited + 1))
    done
    if kill -0 "$pid" 2>/dev/null; then
        kill "$pid" 2>/dev/null
        sleep 1
        if kill -0 "$pid" 2>/dev/null; then
            kill -9 "$pid" 2>/dev/null
        fi
        wait "$pid" 2>/dev/null
        return 124
    fi
    wait "$pid"
}

is_timeout_status() {
    [ "$1" -eq 124 ] || [ "$1" -eq 142 ]
}

# Resolve name/path/glob arguments into test files.
files=()
if [ "${#patterns[@]}" -eq 0 ]; then
    for f in "$here"/test_*.vim; do
        [ -f "$f" ] && files+=("$f")
    done
else
    for pat in "${patterns[@]}"; do
        case "$pat" in
            *'*'*|*'?'*|*'['*)
                case "$pat" in
                    */*) globbase="$pat" ;;
                    *)   globbase="$here/test_${pat#test_}.vim" ;;
                esac
                matched=0
                while IFS= read -r f; do
                    if [ -n "$f" ] && [ -f "$f" ]; then
                        files+=("$f")
                        matched=1
                    fi
                done < <(compgen -G "$globbase" 2>/dev/null || true)
                if [ "$matched" -eq 0 ]; then
                    echo "run.sh: no such test: $pat" >&2
                    exit 2
                fi
                ;;
            */*|*.vim)
                if [ ! -f "$pat" ]; then
                    echo "run.sh: no such test: $pat" >&2
                    exit 2
                fi
                files+=("$pat")
                ;;
            *)
                candidate="$here/test_${pat#test_}.vim"
                if [ ! -f "$candidate" ]; then
                    echo "run.sh: no such test: $pat" >&2
                    exit 2
                fi
                files+=("$candidate")
                ;;
        esac
    done
fi

if [ "${#files[@]}" -eq 0 ]; then
    echo "run.sh: no test files found" >&2
    exit 2
fi

if [ "$opt_list" -eq 1 ]; then
    for file in "${files[@]}"; do
        base="$(basename "$file" .vim)"
        echo "${base#test_}"
    done
    exit 0
fi

extract_tests() {
    # awk (unlike GNU-only sed escapes such as \?) behaves the same on
    # GNU/Linux and BSD/macOS.
    awk '
        /^[ \t]*function!?[ \t]+Test_[A-Za-z0-9_]*[ \t]*\(/ {
            line = $0
            sub(/^[ \t]*function!?[ \t]+/, "", line)
            sub(/[ \t]*\(.*$/, "", line)
            print line
        }
    ' "$1"
}

write_runner() {
    local file="$1"
    local runner="$2"
    shift 2
    local tests=("$@")
    {
        printf 'let s:file = $WPLUS_TEST_FILE\n'
        printf 'let s:report = $WPLUS_TEST_REPORT\n'
        printf 'let s:only = $WPLUS_TEST_ONLY\n'
        printf 'function! s:clean(msg) abort\n'
        printf '  return substitute(a:msg, "[\\r\\n\\t]", " ", "g")\n'
        printf 'endfunction\n'
        printf 'let s:lines = []\n'
        printf 'let s:source_failed = 0\n'
        printf 'let v:errors = []\n'
        printf 'try\n'
        printf '  execute "source " . fnameescape(s:file)\n'
        printf 'catch\n'
        printf '  let s:source_failed = 1\n'
        printf '  call add(s:lines, "E\\t(source)\\t" . s:clean(v:exception . " @ " . v:throwpoint))\n'
        printf 'endtry\n'
        printf 'if !s:source_failed\n'
        for test_fn in "${tests[@]+"${tests[@]}"}"; do
            printf '  if empty(s:only) || s:only ==# "%s"\n' "$test_fn"
            printf '  let v:errors = []\n'
            printf '  try\n'
            printf '    call %s()\n' "$test_fn"
            printf '  catch\n'
            printf "    call add(v:errors, '%s: ' . v:exception . ' @ ' . v:throwpoint)\n" "$test_fn"
            printf '  endtry\n'
            printf '  if empty(v:errors)\n'
            printf '    call add(s:lines, "P\\t%s")\n' "$test_fn"
            printf '  else\n'
            printf '    for s:e in v:errors\n'
            printf '      call add(s:lines, "E\\t%s\\t" . s:clean(s:e))\n' "$test_fn"
            printf '    endfor\n'
            printf '  endif\n'
            printf '  endif\n'
        done
        printf 'endif\n'
        printf 'call writefile(s:lines, s:report)\n'
        printf 'qa!\n'
    } > "$runner"
}

# Run one test file (or each Test_* in isolation) and print its result block.
# Returns 0 on pass, 1 on failure.
run_file() {
    local file="$1"
    local name
    name="$(basename "$file" .vim)"
    local report="$out/$name.report"
    rm -f "$report"

    local tests=()
    local fn
    while IFS= read -r fn; do
        tests+=("$fn")
    done < <(extract_tests "$file")
    if [ "${#tests[@]}" -eq 0 ]; then
        echo "FAIL $name (contains no Test_* functions)"
        return 1
    fi

    local runner="$out/$name.runner.vim"
    write_runner "$file" "$runner" "${tests[@]}"
    local start=$SECONDS
    local status=0

    if [ "$opt_isolate" -eq 1 ]; then
        local idx=0
        for fn in "${tests[@]}"; do
            idx=$((idx + 1))
            local one_report="$out/$name.$idx.report"
            rm -f "$one_report"
            status=0
            WPLUS_TEST_FILE="$file" WPLUS_TEST_REPORT="$one_report" WPLUS_TEST_ONLY="$fn" \
                run_with_timeout "$TIMEOUT" "$VIM" -Nu "$here/vimrc" -i NONE -n -es -S "$runner" \
                </dev/null >"$out/$name.$idx.stdout" 2>"$out/$name.$idx.stderr" || status=$?
            if is_timeout_status "$status"; then
                echo "FAIL $name ($fn timed out after ${TIMEOUT}s)"
                return 1
            fi
            if [ "$status" -ne 0 ] || [ ! -f "$one_report" ]; then
                echo "FAIL $name ($fn exited before reporting, status $status)"
                sed 's/^/      /' "$out/$name.$idx.stderr" | head -20
                return 1
            fi
            cat "$one_report" >> "$report"
            if grep -q '(source)' "$one_report"; then
                break
            fi
        done
    else
        WPLUS_TEST_FILE="$file" WPLUS_TEST_REPORT="$report" WPLUS_TEST_ONLY="" \
            run_with_timeout "$TIMEOUT" "$VIM" -Nu "$here/vimrc" -i NONE -n -es -S "$runner" \
            </dev/null >"$out/$name.stdout" 2>"$out/$name.stderr" || status=$?

        if is_timeout_status "$status"; then
            echo "FAIL $name (timed out after ${TIMEOUT}s)"
            return 1
        fi

        if [ "$status" -ne 0 ] || [ ! -f "$report" ]; then
            # Errors outside the guarded blocks (or a Vim crash) leave no
            # usable report in -es mode. Re-run once with 'verbose' to capture
            # the cause instead of a bare exit code.
            if [ "$status" -ne 0 ]; then
                vstatus=0
                WPLUS_TEST_FILE="$file" WPLUS_TEST_REPORT="$out/$name.verbose.report" WPLUS_TEST_ONLY="" \
                    run_with_timeout "$TIMEOUT" "$VIM" -Nu "$here/vimrc" -i NONE -n -es \
                    --cmd 'set verbose=1' -S "$runner" \
                    </dev/null >"$out/$name.verbose.stdout" 2>"$out/$name.verbose.stderr" || vstatus=$?
                grep -E '(E[0-9]+:|Error detected)' "$out/$name.verbose.stderr" \
                    >"$out/$name.errorlines" || true
            fi
            if [ ! -f "$report" ] || [ "$status" -ne 0 ]; then
                if [ ! -f "$report" ]; then
                    echo "FAIL $name (vim exited before reporting, status $status)"
                    sed 's/^/      /' "$out/$name.stderr" | head -20
                else
                    echo "FAIL $name (vim exited $status)"
                fi
                if [ -s "$out/$name.errorlines" ]; then
                    echo "      -- Vim errors --"
                    sed 's/^/      /' "$out/$name.errorlines" | head -20
                fi
                return 1
            fi
        fi
    fi

    local file_errors=0
    local failed_tests=0
    local last_failed_test=''
    local kind tname msg
    local details=()
    while IFS=$'\t' read -r kind tname msg; do
        if [ "$kind" = 'E' ]; then
            file_errors=$((file_errors + 1))
            if [ "$tname" != "$last_failed_test" ]; then
                failed_tests=$((failed_tests + 1))
                last_failed_test="$tname"
            fi
            details+=("      $tname: $msg")
        fi
    done < "$report"

    local elapsed=$((SECONDS - start))
    if [ "$file_errors" -gt 0 ]; then
        echo "FAIL $name ($failed_tests tests, $file_errors errors)"
        printf '%s\n' "${details[@]}"
        if [ "$opt_timings" -eq 1 ]; then
            echo "     ${name}: ${elapsed}s"
        fi
        return 1
    fi

    if [ "$opt_quiet" -eq 0 ]; then
        echo "ok   $name"
        if [ "$opt_timings" -eq 1 ]; then
            echo "     ${name}: ${elapsed}s"
        fi
    fi
    return 0
}

failed=0
ran=0

if [ "$jobs" -le 1 ]; then
    for file in "${files[@]}"; do
        ran=$((ran + 1))
        if ! run_file "$file"; then
            failed=1
            if [ "$opt_fail_fast" -eq 1 ]; then
                break
            fi
        fi
    done
else
    idx=0
    for file in "${files[@]}"; do
        if [ -f "$out/stop" ]; then
            break
        fi
        while [ "$(jobs -pr | wc -l | tr -d ' ')" -ge "$jobs" ]; do
            sleep 0.05
        done
        idx=$((idx + 1))
        (
            run_file "$file" > "$out/job.$idx.out" 2>&1
            rc=$?
            echo "$rc" > "$out/job.$idx.status"
            if [ "$rc" -ne 0 ] && [ "$opt_fail_fast" -eq 1 ]; then
                : > "$out/stop"
            fi
        ) &
    done
    wait
    i=1
    while [ "$i" -le "$idx" ]; do
        if [ -f "$out/job.$i.out" ]; then
            cat "$out/job.$i.out"
        fi
        if [ -f "$out/job.$i.status" ]; then
            rc="$(cat "$out/job.$i.status")"
            [ "$rc" -eq 0 ] || failed=1
        else
            failed=1
        fi
        i=$((i + 1))
    done
    ran="$idx"
fi

if [ "$failed" -ne 0 ]; then
    if [ "$keep_out" -eq 1 ]; then
        echo "logs kept at: $out"
    else
        echo "set WPLUS_TEST_KEEP=1 to keep temporary logs"
    fi
fi

echo
if [ "$failed" -ne 0 ]; then
    echo "FAILED ($ran test files)"
    exit 1
fi
echo "PASSED ($ran test files)"
