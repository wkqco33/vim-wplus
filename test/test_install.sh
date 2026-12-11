#!/usr/bin/env bash
# Integration test for standalone installation (install.sh + .vimrc.example)
# without vim-plug or any external plugin manager.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

VIM="${VIM_BIN:-vim}"
if ! command -v "$VIM" >/dev/null 2>&1; then
    echo "test_install.sh: '$VIM' not found on PATH" >&2
    exit 2
fi

# Build a temporary git snapshot of the current working tree so uncommitted
# changes in install.sh and .vimrc.example are tested without touching git HEAD.
src_repo="$tmp/src_repo"
mkdir -p "$src_repo"
cp -R "$repo/plugin" "$repo/autoload" "$repo/colors" "$repo/doc" "$repo/.vimrc.example" "$repo/install.sh" "$src_repo/"
git -C "$src_repo" init -q
git -C "$src_repo" config user.email "test@example.com"
git -C "$src_repo" config user.name "Test"
git -C "$src_repo" add -A
git -C "$src_repo" commit -q -m "snapshot"

# ── 1. detect_editor prefers vim over nvim when both exist ────────────────
fake_bin="$tmp/fake_bin"
mkdir -p "$fake_bin"
ln -s "$(command -v "$VIM")" "$fake_bin/vim"
cat > "$fake_bin/nvim" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$fake_bin/nvim"

home1="$tmp/home1"
mkdir -p "$home1"
out1="$(
    HOME="$home1" \
    PATH="$fake_bin:$PATH" \
    WPLUS_REPO_URL="$src_repo" \
    bash "$repo/install.sh" --with-rc --no-deps 2>&1
)" || {
    echo "FAIL: install.sh exited non-zero" >&2
    echo "$out1" >&2
    exit 1
}

if [[ ! -f "$home1/.vim/pack/user/start/vim-wplus/plugin/wplus.vim" ]]; then
    echo "FAIL: install.sh did not prefer vim when both vim and nvim exist" >&2
    echo "$out1" >&2
    exit 1
fi
if [[ ! -f "$home1/.vim/pack/user/start/vim-wplus/doc/tags" ]]; then
    echo "FAIL: helptags were not generated" >&2
    exit 1
fi
if [[ ! -f "$home1/.vimrc" ]]; then
    echo "FAIL: --with-rc did not create ~/.vimrc" >&2
    exit 1
fi
if [[ "$out1" == *"set runtimepath+="* ]]; then
    echo "FAIL: install.sh still prints unnecessary runtimepath instruction for pack/start" >&2
    echo "$out1" >&2
    exit 1
fi
echo "PASS: standalone install prefers vim and skips redundant runtimepath notice"

# ── 2. clean Vim startup with copied .vimrc (no vim-plug) ─────────────────
err_log="$tmp/vim_startup.err"
loaded_flag="$tmp/loaded.txt"
HOME="$home1" "$VIM" -u "$home1/.vimrc" -i NONE -n -es --cmd 'set verbose=1' \
    -c "call writefile([string(get(g:, 'loaded_wplus', 0))], '$loaded_flag')" \
    -c 'qa!' </dev/null >/dev/null 2>"$err_log" || true

if grep -Eq '^(E[0-9]+:|Error detected)' "$err_log"; then
    echo "FAIL: Vim reported errors on startup with standalone .vimrc:" >&2
    grep -E '^(E[0-9]+:|Error detected)' "$err_log" >&2
    exit 1
fi
if [[ ! -f "$loaded_flag" ]] || [[ "$(cat "$loaded_flag")" != "1" ]]; then
    echo "FAIL: vim-wplus was not loaded via pack/user/start" >&2
    exit 1
fi
echo "PASS: Vim loads vim-wplus cleanly with .vimrc.example and no vim-plug"

# ── 2b. :WplusHealth finds no unknown options or shadowed keymaps ─────────
health_out="$tmp/health.txt"
HOME="$home1" "$VIM" -u "$home1/.vimrc" -i NONE -n -es \
    -c "call writefile([string(len(wplus#health#unknown_options())), string(len(wplus#health#shadowed_maps()))], '$health_out')" \
    -c 'qa!' </dev/null >/dev/null 2>&1

if [[ "$(sed -n '1p' "$health_out")" != "0" ]]; then
    echo "FAIL: .vimrc.example contains unknown wplus options" >&2
    exit 1
fi
if [[ "$(sed -n '2p' "$health_out")" != "0" ]]; then
    echo "FAIL: .vimrc.example introduces shadowed keymaps" >&2
    exit 1
fi
echo "PASS: standalone .vimrc passes health checks (unknown options=0, shadowed maps=0)"

# ── 3. existing .vimrc is backed up on --with-rc ──────────────────────────
home2="$tmp/home2"
mkdir -p "$home2"
printf '" existing user vimrc\n' > "$home2/.vimrc"

HOME="$home2" \
WPLUS_REPO_URL="$src_repo" \
bash "$repo/install.sh" --vim --with-rc --no-deps >/dev/null 2>&1

backup_count="$(find "$home2" -maxdepth 1 -name '.vimrc.wplus.bak.*' | wc -l | tr -d ' ')"
if [[ "$backup_count" -lt 1 ]]; then
    echo "FAIL: existing .vimrc was not backed up" >&2
    exit 1
fi
echo "PASS: existing .vimrc is backed up before overwriting"

# ── 4. --with-deps / --with-lsp installs missing tools and skips present ──
stub_bin="$tmp/stub_bin"
stub_log="$tmp/stub.log"
mkdir -p "$stub_bin"
ln -s "$(command -v "$VIM")" "$stub_bin/vim"
ln -s "$(command -v git)" "$stub_bin/git"
# Provide fake rg (already installed) and stub npm/go/dotnet to record invocations
printf '#!/usr/bin/env bash\nexit 0\n' > "$stub_bin/rg"
printf '#!/usr/bin/env bash\necho "NPM:$*" >> "%s"\n' "$stub_log" > "$stub_bin/npm"
printf '#!/usr/bin/env bash\necho "GO:$*" >> "%s"\n' "$stub_log" > "$stub_bin/go"
printf '#!/usr/bin/env bash\necho "DOTNET:$*" >> "%s"\n' "$stub_log" > "$stub_bin/dotnet"
cat > "$stub_bin/curl" <<STUBCURL
#!/usr/bin/env bash
echo "CURL:\$*" >> "$stub_log"
out=""
while [[ \$# -gt 0 ]]; do
    case "\$1" in
        -o) out="\$2"; shift 2 ;;
        *) shift ;;
    esac
done
if [[ -n "\$out" ]]; then
    mkdir -p "\$(dirname "\$out")"
    printf '#!/usr/bin/env bash\nexit 0\n' > "\$out"
fi
STUBCURL
chmod +x "$stub_bin/rg" "$stub_bin/npm" "$stub_bin/go" "$stub_bin/dotnet" "$stub_bin/curl"

home3="$tmp/home3"
mkdir -p "$home3"
out3="$(
    HOME="$home3" \
    PATH="$stub_bin:/usr/bin:/bin" \
    WPLUS_REPO_URL="$src_repo" \
    bash "$repo/install.sh" --vim --with-lsp --yes 2>&1
)" || {
    echo "FAIL: install.sh --with-lsp --yes exited non-zero" >&2
    echo "$out3" >&2
    exit 1
}

if [[ ! -f "$stub_log" ]]; then
    echo "FAIL: expected stub npm/go to be invoked for missing LSP servers" >&2
    echo "$out3" >&2
    exit 1
fi
if ! grep -q '^NPM:install -g ' "$stub_log"; then
    echo "FAIL: expected npm install -g call for missing Node LSP servers" >&2
    cat "$stub_log" >&2
    exit 1
fi
if ! grep -q '^GO:install golang.org/x/tools/gopls@latest' "$stub_log"; then
    echo "FAIL: expected go install for missing gopls" >&2
    cat "$stub_log" >&2
    exit 1
fi
if ! grep -q '^DOTNET:tool install --global csharp-ls' "$stub_log"; then
    echo "FAIL: expected dotnet tool install for missing csharp-ls" >&2
    cat "$stub_log" >&2
    exit 1
fi
if ! grep -q '^CURL:.*artempyanykh/marksman/releases/latest/download/marksman-' "$stub_log" || [[ ! -x "$home3/.local/bin/marksman" ]]; then
    echo "FAIL: expected marksman binary download into ~/.local/bin/marksman" >&2
    cat "$stub_log" >&2
    exit 1
fi
echo "PASS: --with-lsp --yes installs missing LSP servers via available runtimes"

# ── 5. symlinked ~/.vimrc target is preserved on --with-rc ────────────────
home4="$tmp/home4"
mkdir -p "$home4"
dot_target="$tmp/dotfiles_vimrc"
printf '" original dotfiles target\n' > "$dot_target"
ln -s "$dot_target" "$home4/.vimrc"

HOME="$home4" \
WPLUS_REPO_URL="$src_repo" \
bash "$repo/install.sh" --vim --with-rc --no-deps >/dev/null 2>&1

if [[ -L "$home4/.vimrc" ]]; then
    echo "FAIL: ~/.vimrc remained a symlink after --with-rc" >&2
    exit 1
fi
if [[ "$(cat "$dot_target")" != '" original dotfiles target' ]]; then
    echo "FAIL: --with-rc overwrote symlink target instead of replacing symlink" >&2
    exit 1
fi
sym_backup="$(find "$home4" -maxdepth 1 -name '.vimrc.wplus.bak.*' | wc -l | tr -d ' ')"
if [[ "$sym_backup" -lt 1 ]]; then
    echo "FAIL: symlinked ~/.vimrc was not backed up before replacement" >&2
    exit 1
fi
echo "PASS: --with-rc backs up and replaces symlinked .vimrc without mutating target"
