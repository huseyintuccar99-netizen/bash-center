#!/usr/bin/env bash
#
# BASH CONTROL CENTER - Installation Script
# Version 1.1.0 (Enhanced)
#

set -euo pipefail

# ─────────────────────────────────────────────
# Colors (uyumlu tema)
# ─────────────────────────────────────────────
C_RESET=$'\033[0m'
C_BOLD=$'\033[1m'
C_DIM=$'\033[2m'
C_GREEN=$'\033[38;5;114m'
C_RED=$'\033[38;5;203m'
C_YELLOW=$'\033[38;5;221m'
C_BLUE=$'\033[38;5;75m'
C_CYAN=$'\033[38;5;81m'
C_GRAY=$'\033[38;5;245m'
C_WHITE=$'\033[97m'

# ─────────────────────────────────────────────
# Configuration
# ─────────────────────────────────────────────
SCRIPT_NAME="bash-center.sh"
INSTALL_NAME="bash-center"
VERSION="4.3.0"

SYSTEM_BIN="/usr/local/bin"
USER_BIN="${HOME}/.local/bin"

# ─────────────────────────────────────────────
# Helpers
# ─────────────────────────────────────────────
info()  { printf '%s%sℹ %s%s\n' "$C_CYAN" "$C_BOLD" "$*" "$C_RESET"; }
ok()    { printf '%s%s✔ %s%s\n' "$C_GREEN" "$C_BOLD" "$*" "$C_RESET"; }
warn()  { printf '%s%s⚠ %s%s\n' "$C_YELLOW" "$C_BOLD" "$*" "$C_RESET"; }
error() { printf '%s%s✖ %s%s\n' "$C_RED" "$C_BOLD" "$*" "$C_RESET" >&2; }
die()   { error "$*"; exit 1; }

header() {
    printf '\n%s' "$C_BLUE"
    printf '╭──────────────────────────────────────────────────────────────╮\n'
    printf '│%*s%sBASH CONTROL CENTER INSTALLER%s%*s│\n' 12 '' "$C_BOLD$C_WHITE" "$C_BLUE" 13 ''
    printf '│%*sVersion %s%s%*s│\n' 22 '' "$VERSION" "$C_BLUE" 23 ''
    printf '╰──────────────────────────────────────────────────────────────╯%s\n\n' "$C_RESET"
}

# ─────────────────────────────────────────────
# Checks
# ─────────────────────────────────────────────
check_bash_version() {
    local major minor
    major=${BASH_VERSINFO[0]}
    minor=${BASH_VERSINFO[1]}

    if (( major < 4 || (major == 4 && minor < 3) )); then
        die "Bash 4.3+ gerekli. Mevcut sürüm: $BASH_VERSION"
    fi
    ok "Bash sürümü uygun: $BASH_VERSION"
}

check_source_file() {
    if [[ ! -f "$SCRIPT_NAME" ]]; then
        die "'$SCRIPT_NAME' dosyası bulunamadı! Proje dizininde olduğunuzdan emin olun."
    fi
    if [[ ! -r "$SCRIPT_NAME" ]]; then
        die "'$SCRIPT_NAME' okunamıyor."
    fi
    ok "Kaynak dosya bulundu: $SCRIPT_NAME"
}

# ─────────────────────────────────────────────
# Install / Uninstall
# ─────────────────────────────────────────────
do_install() {
    local target_dir target_path use_sudo=0

    # Kurulum yeri seçimi
    if [[ $EUID -eq 0 ]]; then
        target_dir="$SYSTEM_BIN"
        use_sudo=0
        info "Yönetici yetkisi tespit edildi → sistem kurulumu ($SYSTEM_BIN)"
    else
        # Kullanıcıya sor
        printf '%sNereye kurmak istersiniz?%s\n' "$C_BOLD" "$C_RESET"
        printf '  1) Sistem geneli  %s(/usr/local/bin - sudo gerekir)%s\n' "$C_DIM" "$C_RESET"
        printf '  2) Kullanıcı dizini %s(~/.local/bin - önerilen)%s\n' "$C_DIM" "$C_RESET"
        printf 'Seçim [2]: '
        local choice
        read -r choice || true
        choice=${choice:-2}

        case "$choice" in
            1)
                target_dir="$SYSTEM_BIN"
                use_sudo=1
                ;;
            2|*)
                target_dir="$USER_BIN"
                use_sudo=0
                mkdir -p "$target_dir"
                ;;
        esac
    fi

    target_path="$target_dir/$INSTALL_NAME"

    # Zaten yüklü mü?
    if [[ -f "$target_path" ]]; then
        warn "Zaten yüklü: $target_path"
        printf 'Üzerine yazılsın mı? [E/h]: '
        local ans
        read -r ans || true
        if [[ ! "${ans,,}" =~ ^(e|evet|y|yes)?$ ]]; then
            info "Kurulum iptal edildi."
            exit 0
        fi
    fi

    # Kopyala
    info "Dosya kopyalanıyor → $target_path"
    if (( use_sudo )); then
        sudo cp "$SCRIPT_NAME" "$target_path"
        sudo chmod 755 "$target_path"
    else
        cp "$SCRIPT_NAME" "$target_path"
        chmod 755 "$target_path"
    fi

    # Doğrulama
    if [[ -x "$target_path" ]]; then
        ok "Kurulum başarılı: $target_path"
    else
        die "Kurulum sonrası çalıştırma izni verilemedi."
    fi

    # PATH kontrolü (kullanıcı dizini için)
    if [[ "$target_dir" == "$USER_BIN" ]]; then
        if ! echo "$PATH" | grep -q "$USER_BIN"; then
            warn "~/.local/bin PATH içinde değil!"
            printf '\nAşağıdaki satırı ~/.bashrc veya ~/.zshrc dosyanıza ekleyin:\n'
            printf '  %sexport PATH="$HOME/.local/bin:$PATH"%s\n\n' "$C_CYAN" "$C_RESET"
            printf 'Sonra:  %ssource ~/.bashrc%s\n' "$C_DIM" "$C_RESET"
        fi
    fi

    printf '\n%sArtık şu komutla çalıştırabilirsiniz:%s\n' "$C_GREEN" "$C_RESET"
    printf '  %s%s%s\n\n' "$C_BOLD" "$INSTALL_NAME" "$C_RESET"
}

do_uninstall() {
    local candidates=(
        "$SYSTEM_BIN/$INSTALL_NAME"
        "$USER_BIN/$INSTALL_NAME"
    )
    local found=0

    for path in "${candidates[@]}"; do
        if [[ -f "$path" ]]; then
            found=1
            info "Kaldırılıyor: $path"
            if [[ -w "$(dirname "$path")" ]]; then
                rm -f "$path"
            else
                sudo rm -f "$path"
            fi
            ok "Kaldırıldı: $path"
        fi
    done

    if (( ! found )); then
        warn "Kurulu bir 'bash-center' bulunamadı."
    else
        ok "Kaldırma işlemi tamamlandı."
    fi
}

# ─────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────
main() {
    header
    check_bash_version
    check_source_file

    # Argüman kontrolü
    case "${1:-}" in
        uninstall|--uninstall|-u)
            do_uninstall
            ;;
        help|--help|-h)
            printf 'Kullanım:\n'
            printf '  %s              → Kurulum\n' "$0"
            printf '  %s uninstall    → Kaldırma\n' "$0"
            printf '  %s --help       → Bu yardım\n' "$0"
            ;;
        *)
            do_install
            ;;
    esac
}

main "$@"
