#!/usr/bin/env bash
# =============================================================================
#  vim-wplus 설치 스크립트 (매니저 없이 pack/ 직접 설치)
#
#  용도: vim-plug / dein / packer 등 플러그인 매니저 없이
#        Vim 8+ / NeoVim 내장 pack 디렉토리로 vim-wplus 를 설치/업데이트 합니다.
#
#  지원: Vim, NeoVim  |  Linux / macOS / WSL / Windows(Git Bash)
#
#  사용법 (3가지 방식):
#    1) curl 원라이너 (파이프 실행)          ← 가장 간편, 요즘 표준
#       curl -fsSL https://raw.githubusercontent.com/wkqco33/vim-wplus/master/install.sh | bash
#       # 옵션 포함 예:
#       curl -fsSL https://raw.githubusercontent.com/wkqco33/vim-wplus/master/install.sh | bash -s -- --with-rc
#
#    2) 다운로드 후 실행
#       curl -fsSL -o install.sh https://raw.githubusercontent.com/wkqco33/vim-wplus/master/install.sh
#       bash install.sh
#
#    3) 로컬 복제본에서 실행
#       git clone https://github.com/wkqco33/vim-wplus.git && cd vim-wplus
#       ./install.sh
#
#  옵션:
#    --vim       Vim 강제
#    --nvim      NeoVim 강제
#    --update    이미 설치된 것을 업데이트(git pull)
#    --with-rc   .vimrc.example 을 사용자 설정에 복사(백업 후)
#    --help
#
#  ⚠ 보안: curl | bash 는 원격 스크립트를 즉시 실행합니다.
#  실행 전에 스크립트 내용을 확인하고 싶다면 먼저 다운로드해 검토하세요:
#    curl -fsSL https://raw.githubusercontent.com/wkqco33/vim-wplus/master/install.sh | less
# =============================================================================

set -euo pipefail

REPO_URL="${WPLUS_REPO_URL:-https://github.com/wkqco33/vim-wplus.git}"
PLUGIN_NAME="vim-wplus"

# ── 기본값 ────────────────────────────────────────────────────────────────
MODE="install"        # install | update
TARGET=""             # vim | nvim  (비어 있으면 자동 감지)
WITH_RC=0
WITH_DEPS=0
WITH_LSP=0
NO_DEPS=0
ASSUME_YES=0

# ── 색상 ──────────────────────────────────────────────────────────────────
if [[ -t 1 ]]; then
    C_G="\033[0;32m"; C_Y="\033[0;33m"; C_R="\033[0;31m"; C_B="\033[1;34m"; C_N="\033[0m"
else
    C_G=""; C_Y=""; C_R=""; C_B=""; C_N=""
fi
info()  { echo -e "${C_G}[wplus]${C_N} $*"; }
warn()  { echo -e "${C_Y}[wplus]${C_N} $*" >&2; }
error() { echo -e "${C_R}[wplus]${C_N} $*" >&2; }
die()   { error "$*"; exit 1; }

# ── 인자 파싱 ─────────────────────────────────────────────────────────────
# curl | bash 처럼 파이프로 실행되면 $0 이 bash 가 되므로, 표시용 이름을 고정.
SELF="install.sh"

usage() {
    cat <<EOF
vim-wplus 직접 설치 스크립트

사용법: ${SELF} [옵션]
  (curl | bash 로 실행할 때는: curl -fsSL <URL> | bash -s -- [옵션])

옵션:
  --vim       Vim 을 대상으로 설치
  --nvim      NeoVim 을 대상으로 설치
  --update    이미 설치된 vim-wplus 를 최신으로 업데이트(git pull)
  --with-rc   .vimrc.example 을 사용자 설정 파일로 복사(기존 파일은 백업)
  --with-deps 누락된 권장 외부 도구(ripgrep, universal-ctags) 설치
  --with-lsp  누락된 LSP 언어 서버 설치 (설치된 런타임 기준)
  --all       --with-rc --with-deps --with-lsp 일괄 적용
  --no-deps   외부 도구/LSP 설치 질문 건너뛰기
  --yes, -y   확인 프롬프트 자동 승인
  --help      이 도움말 표시

대상 지정이 없으면 Vim 을 우선으로 자동 감지합니다.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --vim)       TARGET="vim" ;;
        --nvim)      TARGET="nvim" ;;
        --update)    MODE="update" ;;
        --with-rc)   WITH_RC=1 ;;
        --with-deps) WITH_DEPS=1 ;;
        --with-lsp)  WITH_LSP=1 ;;
        --all)       WITH_RC=1; WITH_DEPS=1; WITH_LSP=1 ;;
        --no-deps)   NO_DEPS=1 ;;
        --yes|-y)    ASSUME_YES=1 ;;
        --help|-h)   usage; exit 0 ;;
        *) die "알 수 없는 옵션: $1  ($0 --help 로 도움말 확인)" ;;
    esac
    shift
done

# ── 사전 조건 확인 ─────────────────────────────────────────────────────────
command -v git >/dev/null 2>&1 || die "git 이 필요합니다. 먼저 설치해 주세요."

detect_editor() {
    if [[ -n "$TARGET" ]]; then
        return
    fi
    if command -v vim >/dev/null 2>&1; then
        TARGET="vim"
    elif command -v nvim >/dev/null 2>&1; then
        TARGET="nvim"
    else
        die "Vim 과 NeoVim 을 모두 찾을 수 없습니다. --vim 또는 --nvim 으로 지정해 주세요."
    fi
}
detect_editor

# ── 대상별 경로 결정 ───────────────────────────────────────────────────────
if [[ "$TARGET" == "nvim" ]]; then
    PACK_DIR="${NVIM_PACK_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/pack}"
    RC_FILE="${NVIM_RC:-${XDG_CONFIG_HOME:-$HOME/.config}/nvim/init.vim}"
    RC_EXAMPLE=".vimrc.example"
else
    PACK_DIR="${VIM_PACK_DIR:-$HOME/.vim/pack}"
    RC_FILE="${VIMRC:-$HOME/.vimrc}"
    RC_EXAMPLE=".vimrc.example"
fi

DEST="$PACK_DIR/user/start/$PLUGIN_NAME"

info "대상 편집기  : ${C_B}$TARGET${C_N}"
info "설치 위치    : ${C_B}$DEST${C_N}"
info "모드         : ${C_B}$MODE${C_N}"

# ── 설치 / 업데이트 ────────────────────────────────────────────────────────
if [[ "$MODE" == "update" ]]; then
    if [[ ! -e "$DEST/.git" ]]; then
        die "업데이트 대상이 없습니다: $DEST  (--update 없이 실행해 먼저 설치해 주세요.)"
    fi
    info "업데이트 진행 중..."
    git -C "$DEST" pull --ff-only --rebase || \
        die "git pull 실패. 로컬 변경 사항이 있는지 확인해 주세요."
    info "업데이트 완료."
else
    mkdir -p "$PACK_DIR/user/start"
    if [[ -e "$DEST/.git" ]]; then
        warn "이미 설치되어 있습니다. 최신 상태로 업데이트합니다."
        git -C "$DEST" pull --ff-only --rebase
    elif [[ -d "$DEST" ]] && [[ -n "$(ls -A "$DEST" 2>/dev/null)" ]]; then
        die "설치 경로가 이미 존재하지만 git 저장소가 아닙니다: $DEST"
    else
        info "복제 진행 중: $REPO_URL"
        git clone --depth 1 "$REPO_URL" "$DEST"
    fi
    info "설치 완료."
fi

# ── 도움말 태그 생성 ───────────────────────────────────────────────────────
install_helptags() {
    # 주의: curl | bash 로 파이프 실행될 때 스크립트의 stdin 은 파이프(스크립트 본문)다.
    # vim -es / nvim --headless 는 stdin 에서 명령을 읽으므로, 남은 스크립트를
    # 삼키지 않도록 반드시 < /dev/null 로 stdin 을 닫는다.
    local esc_doc="${DEST// /\\ }/doc"
    if [[ "$TARGET" == "nvim" ]] && command -v nvim >/dev/null 2>&1; then
        nvim --headless "+helptags $esc_doc" +qa </dev/null >/dev/null 2>&1 || true
    elif command -v vim >/dev/null 2>&1; then
        vim -es "+helptags $esc_doc" +qall </dev/null >/dev/null 2>&1 || true
    elif command -v nvim >/dev/null 2>&1; then
        nvim --headless "+helptags $esc_doc" +qa </dev/null >/dev/null 2>&1 || true
    fi
    info "도움말 태그(helptags)를 생성했습니다.  :help wplus"
}
install_helptags

# ── .vimrc 복사 (선택) ────────────────────────────────────────────────────
copy_rc() {
    local src="$DEST/$RC_EXAMPLE"
    [[ -f "$src" ]] || die "예시 설정 파일을 찾을 수 없습니다: $src"

    mkdir -p "$(dirname "$RC_FILE")"
    if [[ -f "$RC_FILE" || -L "$RC_FILE" ]]; then
        local backup="$RC_FILE.wplus.bak.$(date +%Y%m%d%H%M%S)"
        cp -L "$RC_FILE" "$backup" 2>/dev/null || cp "$RC_FILE" "$backup"
        warn "기존 설정 백업: $backup"
        rm -f "$RC_FILE"
    fi
    cp "$src" "$RC_FILE"
    info "예시 설정 복사 완료: $RC_FILE"
    warn "기존 설정을 덮어썼습니다. 기존 설정이 필요하면 백업 파일을 확인하세요."
}

if [[ "$WITH_RC" == "1" ]]; then
    copy_rc
fi

# ── 외부 도구 및 LSP 서버 선택 설치 ────────────────────────────────────────
can_prompt() {
    [[ -r /dev/tty && -w /dev/tty ]]
}

ask_yes_no() {
    local prompt="$1"
    if [[ "$ASSUME_YES" == "1" ]]; then
        return 0
    fi
    if ! can_prompt; then
        return 1
    fi
    local ans=""
    printf "%s [y/N]: " "$prompt" >/dev/tty
    IFS= read -r ans </dev/tty || return 1
    [[ "$ans" =~ ^[Yy]$ ]]
}

detect_pkg_mgr() {
    if command -v brew >/dev/null 2>&1; then
        echo "brew"
    elif command -v apt-get >/dev/null 2>&1; then
        echo "apt"
    elif command -v dnf >/dev/null 2>&1; then
        echo "dnf"
    elif command -v pacman >/dev/null 2>&1; then
        echo "pacman"
    else
        echo ""
    fi
}

install_sys_packages() {
    local mgr="$1"; shift
    local pkgs=("$@")
    [[ ${#pkgs[@]} -eq 0 ]] && return 0

    case "$mgr" in
        brew)
            info "실행: brew install ${pkgs[*]}"
            brew install "${pkgs[@]}" || warn "일부 패키지 설치 실패 (brew)"
            ;;
        apt)
            info "실행: sudo apt-get update && sudo apt-get install -y ${pkgs[*]}"
            sudo apt-get update && sudo apt-get install -y "${pkgs[@]}" || warn "일부 패키지 설치 실패 (apt)"
            ;;
        dnf)
            info "실행: sudo dnf install -y ${pkgs[*]}"
            sudo dnf install -y "${pkgs[@]}" || warn "일부 패키지 설치 실패 (dnf)"
            ;;
        pacman)
            info "실행: sudo pacman -S --noconfirm ${pkgs[*]}"
            sudo pacman -S --noconfirm "${pkgs[@]}" || warn "일부 패키지 설치 실패 (pacman)"
            ;;
        *)
            warn "지원되는 시스템 패키지 매니저(brew/apt/dnf/pacman)를 찾지 못했습니다. 수동 설치: ${pkgs[*]}"
            ;;
    esac
}

install_deps() {
    local mgr
    mgr="$(detect_pkg_mgr)"
    local missing_labels=()
    local sys_pkgs=()

    if ! command -v rg >/dev/null 2>&1; then
        missing_labels+=("ripgrep (rg)")
        sys_pkgs+=("ripgrep")
    fi
    if ! command -v ctags >/dev/null 2>&1; then
        missing_labels+=("universal-ctags (ctags)")
        if [[ "$mgr" == "pacman" ]]; then
            sys_pkgs+=("ctags")
        else
            sys_pkgs+=("universal-ctags")
        fi
    fi

    if [[ ${#missing_labels[@]} -eq 0 ]]; then
        info "권장 외부 도구(ripgrep, ctags)가 이미 모두 설치되어 있습니다."
        return 0
    fi

    echo
    info "누락된 권장 외부 도구: ${missing_labels[*]}"
    if [[ "$WITH_DEPS" == "1" ]] || ask_yes_no "[wplus] 권장 외부 도구를 함께 설치할까요?"; then
        if [[ "$mgr" != "brew" && -n "$mgr" && "$WITH_DEPS" != "1" ]]; then
            info "시스템 패키지 설치에 sudo 권한이 필요할 수 있습니다."
        fi
        install_sys_packages "$mgr" "${sys_pkgs[@]}"
    else
        info "외부 도구 설치를 건너뛰었습니다. (나중에 SETUP.md 참고)"
    fi
}

install_lsp_servers() {
    local mgr
    mgr="$(detect_pkg_mgr)"
    local npm_pkgs=()
    local missing_labels=()
    local need_gopls=0
    local need_rust_analyzer=0
    local need_clangd=0
    local need_marksman=0
    local need_csharp_ls=0
    local marksman_asset=""

    case "$(uname -s):$(uname -m)" in
        Linux:x86_64)         marksman_asset="marksman-linux-x64" ;;
        Linux:aarch64|Linux:arm64) marksman_asset="marksman-linux-arm64" ;;
        Darwin:*)             marksman_asset="marksman-macos" ;;
    esac

    if command -v npm >/dev/null 2>&1; then
        if ! command -v pyright-langserver >/dev/null 2>&1 && ! command -v pylsp >/dev/null 2>&1; then
            npm_pkgs+=("pyright")
            missing_labels+=("pyright(Python)")
        fi
        if ! command -v typescript-language-server >/dev/null 2>&1; then
            npm_pkgs+=("typescript-language-server" "typescript")
            missing_labels+=("typescript-language-server(TS/JS)")
        fi
        if ! command -v bash-language-server >/dev/null 2>&1; then
            npm_pkgs+=("bash-language-server")
            missing_labels+=("bash-language-server(Shell)")
        fi
        if ! command -v yaml-language-server >/dev/null 2>&1; then
            npm_pkgs+=("yaml-language-server")
            missing_labels+=("yaml-language-server(YAML)")
        fi
        if ! command -v vim-language-server >/dev/null 2>&1; then
            npm_pkgs+=("vim-language-server")
            missing_labels+=("vim-language-server(Vim)")
        fi
    fi

    if command -v go >/dev/null 2>&1 && ! command -v gopls >/dev/null 2>&1; then
        need_gopls=1
        missing_labels+=("gopls(Go)")
    fi
    if command -v rustup >/dev/null 2>&1 && ! command -v rust-analyzer >/dev/null 2>&1; then
        need_rust_analyzer=1
        missing_labels+=("rust-analyzer(Rust)")
    fi
    if [[ -n "$mgr" ]] && ! command -v clangd >/dev/null 2>&1; then
        need_clangd=1
        missing_labels+=("clangd(C/C++)")
    fi
    if ! command -v marksman >/dev/null 2>&1; then
        if [[ "$mgr" == "brew" ]] || { command -v curl >/dev/null 2>&1 && [[ -n "$marksman_asset" ]]; }; then
            need_marksman=1
            missing_labels+=("marksman(Markdown)")
        fi
    fi
    if command -v dotnet >/dev/null 2>&1 && ! command -v csharp-ls >/dev/null 2>&1 && ! command -v omnisharp >/dev/null 2>&1 && ! command -v OmniSharp >/dev/null 2>&1; then
        need_csharp_ls=1
        missing_labels+=("csharp-ls(C#)")
    fi

    if [[ ${#missing_labels[@]} -eq 0 ]]; then
        info "설치 가능한 LSP 언어 서버가 이미 모두 준비되어 있습니다."
        return 0
    fi

    echo
    info "설치 가능한 누락 LSP 서버: ${missing_labels[*]}"
    if [[ "$WITH_LSP" == "1" ]] || ask_yes_no "[wplus] 위 LSP 언어 서버를 함께 설치할까요?"; then
        if [[ ${#npm_pkgs[@]} -gt 0 ]]; then
            info "실행: npm install -g ${npm_pkgs[*]}"
            npm install -g "${npm_pkgs[@]}" || warn "일부 npm LSP 서버 설치 실패"
        fi
        if [[ "$need_gopls" == "1" ]]; then
            info "실행: go install golang.org/x/tools/gopls@latest"
            go install golang.org/x/tools/gopls@latest || warn "gopls 설치 실패"
        fi
        if [[ "$need_rust_analyzer" == "1" ]]; then
            info "실행: rustup component add rust-analyzer"
            rustup component add rust-analyzer || warn "rust-analyzer 설치 실패"
        fi
        if [[ "$need_clangd" == "1" ]]; then
            if [[ "$mgr" == "brew" ]]; then
                install_sys_packages "$mgr" "llvm"
            elif [[ "$mgr" == "dnf" || "$mgr" == "pacman" ]]; then
                install_sys_packages "$mgr" "clang"
            else
                install_sys_packages "$mgr" "clangd"
            fi
        fi
        if [[ "$need_marksman" == "1" ]]; then
            if [[ "$mgr" == "brew" ]]; then
                install_sys_packages "$mgr" "marksman"
            else
                local marksman_bin="$HOME/.local/bin/marksman"
                local marksman_url="https://github.com/artempyanykh/marksman/releases/latest/download/${marksman_asset}"
                mkdir -p "$HOME/.local/bin"
                info "실행: curl -fsSL $marksman_url -o $marksman_bin"
                if curl -fsSL "$marksman_url" -o "$marksman_bin"; then
                    chmod +x "$marksman_bin"
                else
                    rm -f "$marksman_bin"
                    warn "marksman 설치 실패"
                fi
            fi
        fi
        if [[ "$need_csharp_ls" == "1" ]]; then
            info "실행: dotnet tool install --global csharp-ls"
            dotnet tool install --global csharp-ls || warn "csharp-ls 설치 실패"
        fi
    else
        info "LSP 서버 설치를 건너뛰었습니다. (나중에 SETUP.md 참고)"
    fi
}

if [[ "$NO_DEPS" != "1" && "$MODE" != "update" ]]; then
    if [[ "$WITH_DEPS" == "1" || "$WITH_LSP" == "1" ]] || can_prompt; then
        if [[ "$WITH_DEPS" == "1" ]] || ([[ "$WITH_LSP" != "1" ]] && can_prompt); then
            install_deps
        fi
        if [[ "$WITH_LSP" == "1" ]] || ([[ "$WITH_DEPS" != "1" ]] && can_prompt); then
            install_lsp_servers
        fi
    fi
fi

# ── 완료 안내 ─────────────────────────────────────────────────────────────
echo
info "────────────────────────────────────────────────────────"
info " 설치가 완료되었습니다!"
info "  대상   : $TARGET"
info "  경로   : $DEST"
echo
info "  pack/user/start 경로에 설치되어 별도 플러그인 매니저나"
info "  runtimepath 설정 없이 자동으로 로드됩니다."
if [[ "$WITH_RC" != "1" ]]; then
    echo
    info "  기본 설정(.vimrc)까지 한 번에 적용하려면:"
    info "    cp \"$DEST/$RC_EXAMPLE\" \"$RC_FILE\""
fi
echo
info "  Vim 을 시작한 뒤 확인:"
info "    :WplusHealth   (건강 검사 / 키맵 충돌 확인)"
info "    :help wplus    (도움말)"
info "────────────────────────────────────────────────────────"
echo
