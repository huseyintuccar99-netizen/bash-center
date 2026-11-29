#!/usr/bin/env bash
#
# BASH CONTROL CENTER
# Version 4.3.1 (Enhanced + Bugfixed)
# Standalone Bash TUI
# Requires Bash 4.3+
#

set -uo pipefail

VERSION="4.3.1"
APP="BASH CONTROL CENTER"

# ─────────────────────────────────────────────
# Configuration & Features
# ─────────────────────────────────────────────

BASH_BIN="${BASH_BIN:-bash}"
COMMAND=""
WORKDIR="$PWD"
LOG_FILE="$HOME/.bash_center.log"
CONFIG_FILE="$HOME/.bash_center.conf"

LOGIN=0
INTERACTIVE=0
NOPROFILE=0
NORC=0
ERREXIT=1
NOUNSET=1
PIPEFAIL=1
XTRACE=0
POSIX=0
CAPTURE=1
COLOR_THEME=1          # 1: Default Blue, 2: Emerald Green, 3: Cyberpunk
TIMEOUT=0

POSITIONAL=()
ENV_VARS=()
HISTORY=()             # format: "timestamp|command|exit|duration"
BOOKMARKS=()
DIR_BOOKMARKS=()

SELECTED=0
RUN_COUNT=0
SUCCESS_COUNT=0
FAIL_COUNT=0
TOTAL_TIME=0
LAST_EXIT="N/A"
LAST_DURATION="N/A"
STATUS="Ready"
RUNNING=0
RESIZED=0

MENU=(
    "Command editor"
    "Edit with external editor"
    "Syntax validation"
    "Positional arguments"
    "Add environment variable"
    "Remove environment variable"
    "View environment variables"
    "Working directory"
    "Directory bookmarks"
    "Bash executable"
    "Execution timeout"
    "Save command to file"
    "Load command from file"
    "Command bookmarks"
    "Toggle color theme"
    "Profile: Default"
    "Profile: Strict"
    "Profile: Login"
    "Profile: Interactive"
    "Login shell (-l)"
    "Interactive shell (-i)"
    "Disable profiles"
    "Disable bashrc"
    "Errexit (-e)"
    "Nounset (-u)"
    "Pipefail"
    "Execution trace (-x)"
    "POSIX mode"
    "Output capture"
    "Execute command"
    "Re-run last command"
    "View execution output"
    "Command history"
    "Clear history"
    "Statistics"
    "View log"
    "Save / Load configuration"
    "Help / Keybindings"
    "Clear output"
    "Exit"
)

# ─────────────────────────────────────────────
# Temporary files
# ─────────────────────────────────────────────

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/bash-center.XXXXXX")" || exit 1

OUT="$TMP_DIR/stdout"
ERR="$TMP_DIR/stderr"

: > "$OUT"
: > "$ERR"

# ─────────────────────────────────────────────
# Terminal & Themes
# ─────────────────────────────────────────────

TTY_STATE=""
RAW=0
ALT=0

set_theme() {
    case "$COLOR_THEME" in
        2) # Emerald Green
            C_RESET=$'\033[0m'
            C_BOLD=$'\033[1m'
            C_DIM=$'\033[2m'
            C_BLUE=$'\033[38;5;36m'
            C_CYAN=$'\033[38;5;48m'
            C_GREEN=$'\033[38;5;114m'
            C_RED=$'\033[38;5;203m'
            C_YELLOW=$'\033[38;5;221m'
            C_WHITE=$'\033[97m'
            C_GRAY=$'\033[38;5;245m'
            ;;
        3) # Cyberpunk
            C_RESET=$'\033[0m'
            C_BOLD=$'\033[1m'
            C_DIM=$'\033[2m'
            C_BLUE=$'\033[38;5;199m'
            C_CYAN=$'\033[38;5;51m'
            C_GREEN=$'\033[38;5;208m'
            C_RED=$'\033[38;5;196m'
            C_YELLOW=$'\033[38;5;226m'
            C_WHITE=$'\033[97m'
            C_GRAY=$'\033[38;5;245m'
            ;;
        *) # Default Blue
            C_RESET=$'\033[0m'
            C_BOLD=$'\033[1m'
            C_DIM=$'\033[2m'
            C_BLUE=$'\033[38;5;75m'
            C_CYAN=$'\033[38;5;81m'
            C_GREEN=$'\033[38;5;114m'
            C_RED=$'\033[38;5;203m'
            C_YELLOW=$'\033[38;5;221m'
            C_WHITE=$'\033[97m'
            C_GRAY=$'\033[38;5;245m'
            ;;
    esac
}
set_theme

cleanup() {
    if (( RAW )); then
        stty "$TTY_STATE" 2>/dev/null || true
        RAW=0
    fi

    if (( ALT )); then
        printf '\033[?1049l'
        ALT=0
    fi

    # Extra cleanup for safety
    printf '\033[0m\033[?25h\033[?1000l\033[?1002l\033[?1003l\033[?1006l'
    rm -rf -- "$TMP_DIR"
}

trap cleanup EXIT

handle_int() {
    if (( RUNNING )); then
        STATUS="Execution interrupted"
    else
        exit 130
    fi
}

trap handle_int INT
trap 'exit 143' TERM
trap 'RESIZED=1' WINCH

enter_terminal() {
    [[ -t 0 && -t 1 ]] || {
        printf 'An interactive terminal is required.\n' >&2
        return 1
    }
    TTY_STATE="$(stty -g)" || return 1
    printf '\033[?1049h'
    ALT=1
    set_raw
}

set_raw() {
    if (( ! RAW )); then
        stty -echo -icanon min 1 time 0 2>/dev/null || true
        RAW=1
    fi
    printf '\033[?25l'
}

set_cooked() {
    if (( RAW )); then
        stty "$TTY_STATE" 2>/dev/null || true
        RAW=0
    fi
    printf '\033[?25h'
}

pause() {
    set_cooked
    printf '\nPress Enter to continue...'
    IFS= read -r _ || true
    set_raw
}

# ─────────────────────────────────────────────
# Utilities & Logging
# ─────────────────────────────────────────────

log_action() {
    local msg="$1"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $msg" >> "$LOG_FILE" 2>/dev/null || true
}

terminal_rows() {
    local n
    n="$(stty size 2>/dev/null | awk '{print $1}')"
    [[ "$n" =~ ^[0-9]+$ ]] || n=24
    printf '%s' "$n"
}

resolve_bash() {
    if [[ "$BASH_BIN" == */* ]]; then
        [[ -x "$BASH_BIN" && ! -d "$BASH_BIN" ]] || return 1
        RESOLVED_BASH="$BASH_BIN"
    else
        RESOLVED_BASH="$(command -v "$BASH_BIN")" || return 1
        [[ -x "$RESOLVED_BASH" ]] || return 1
    fi
}

toggle() {
    if (( $1 )); then
        printf '%s● ON %s' "$C_GREEN" "$C_RESET"
    else
        printf '%s○ OFF%s' "$C_GRAY" "$C_RESET"
    fi
}

box_line() {
    local width="$1"
    local char="${2:-─}"
    printf '%*s' "$width" '' | tr ' ' "$char"
}

# ─────────────────────────────────────────────
# Config Persistence
# ─────────────────────────────────────────────

save_config() {
    {
        echo "# Bash Control Center Config - $(date)"
        echo "BASH_BIN=\"$BASH_BIN\""
        echo "WORKDIR=\"$WORKDIR\""
        echo "TIMEOUT=$TIMEOUT"
        echo "COLOR_THEME=$COLOR_THEME"
        echo "LOGIN=$LOGIN"
        echo "INTERACTIVE=$INTERACTIVE"
        echo "NOPROFILE=$NOPROFILE"
        echo "NORC=$NORC"
        echo "ERREXIT=$ERREXIT"
        echo "NOUNSET=$NOUNSET"
        echo "PIPEFAIL=$PIPEFAIL"
        echo "XTRACE=$XTRACE"
        echo "POSIX=$POSIX"
        echo "CAPTURE=$CAPTURE"
        echo "COMMAND=\"$COMMAND\""
        printf 'BOOKMARKS=('
        printf '%q ' "${BOOKMARKS[@]}"
        echo ')'
        printf 'DIR_BOOKMARKS=('
        printf '%q ' "${DIR_BOOKMARKS[@]}"
        echo ')'
    } > "$CONFIG_FILE"
    STATUS="Configuration saved"
    log_action "Configuration saved to $CONFIG_FILE"
}

load_config() {
    if [[ -f "$CONFIG_FILE" ]]; then
        # shellcheck disable=SC1090
        source "$CONFIG_FILE" 2>/dev/null || true
        set_theme
        STATUS="Configuration loaded"
        log_action "Configuration loaded from $CONFIG_FILE"
    else
        STATUS="No config file found"
    fi
}

# ─────────────────────────────────────────────
# UI components
# ─────────────────────────────────────────────

header() {
    printf '%s' "$C_BLUE"
    printf '╭'
    box_line 72 '─'
    printf '╮\n'

    printf '│%*s%s%s%s%*s│\n' \
        17 '' "$C_BOLD$C_WHITE" "$APP" "$C_BLUE" 24 ''

    printf '│%*s%sVersion %s (Enhanced)%s%*s│\n' \
        22 '' "$C_CYAN" "$VERSION" "$C_BLUE" 20 ''

    printf '╰'
    box_line 72 '─'
    printf '╯%s\n' "$C_RESET"
}

section() {
    printf '\n%s  %s%s\n' "$C_BOLD" "$1" "$C_RESET"
}

render_config() {
    section "SYSTEM OVERVIEW"

    printf '  Executable    %s\n' "$BASH_BIN"
    printf '  Directory     %s\n' "$WORKDIR"
    printf '  Timeout       %ss\n' "$TIMEOUT"
    printf '  Arguments     %d\n' "${#POSITIONAL[@]}"
    printf '  Environment   %d variables\n' "${#ENV_VARS[@]}"
    printf '  Bookmarks     %d cmds / %d dirs\n' "${#BOOKMARKS[@]}" "${#DIR_BOOKMARKS[@]}"

    section "SHELL CONFIGURATION"

    printf '  Login         '; toggle "$LOGIN"
    printf '       Interactive   '; toggle "$INTERACTIVE"
    printf '\n'

    printf '  No profile    '; toggle "$NOPROFILE"
    printf '       No bashrc     '; toggle "$NORC"
    printf '\n'

    printf '  Errexit       '; toggle "$ERREXIT"
    printf '       Nounset       '; toggle "$NOUNSET"
    printf '\n'

    printf '  Pipefail      '; toggle "$PIPEFAIL"
    printf '       Trace         '; toggle "$XTRACE"
    printf '\n'

    printf '  POSIX         '; toggle "$POSIX"
    printf '       Capture       '; toggle "$CAPTURE"
    printf '\n'
}

render_command() {
    section "COMMAND EDITOR"

    printf '  ╭'
    box_line 68
    printf '╮\n'

    if [[ -n "$COMMAND" ]]; then
        local preview="${COMMAND%%$'\n'*}"
        printf '  │  %s%-64.64s%s │\n' "$C_WHITE" "$preview" "$C_RESET"
        if [[ "$COMMAND" == *$'\n'* ]]; then
            printf '  │  %s%-64s%s │\n' "$C_DIM" "(multi-line command)" "$C_RESET"
        fi
    else
        printf '  │  %s%-64s%s │\n' \
            "$C_DIM" "No command configured. Select Command editor." "$C_RESET"
    fi

    printf '  ╰'
    box_line 68
    printf '╯\n'
}

render_menu() {
    local rows available start end i

    rows="$(terminal_rows)"
    available=$((rows - 24))
    (( available < 5 )) && available=5

    start=0
    if (( SELECTED >= available )); then
        start=$((SELECTED - available + 1))
    fi

    end=$((start + available))
    (( end > ${#MENU[@]} )) && end=${#MENU[@]}

    section "CONTROL PANEL"

    for ((i = start; i < end; i++)); do
        if (( i == SELECTED )); then
            printf '  %s ❯ %-68.68s %s\n' \
                "$C_BLUE$C_BOLD" "${MENU[$i]}" "$C_RESET"
        else
            printf '    %s\n' "${MENU[$i]}"
        fi
    done
}

render_footer() {
    printf '\n'
    printf '%s  ● %s%s' "$C_GREEN" "$STATUS" "$C_RESET"
    printf '  │ Runs: %s │ Exit: %s │ Time: %s\n' \
        "$RUN_COUNT" "$LAST_EXIT" "$LAST_DURATION"

    printf '%s  ↑↓ Navigate   Enter Select   Q Quit   J/K Vim   H Help%s\n' \
        "$C_DIM" "$C_RESET"
}

render() {
    printf '\033[H\033[2J'
    header
    render_config
    render_command
    render_menu
    render_footer
    RESIZED=0
}

# ─────────────────────────────────────────────
# Action Functions
# ─────────────────────────────────────────────

edit_command() {
    set_cooked
    printf '\nCurrent command:\n%s\n\n' "$COMMAND"
    read -r -e -p "Command: " COMMAND || true
    STATUS="Command updated"
    log_action "Command updated"
    set_raw
}

edit_with_editor() {
    set_cooked
    printf '\033[?25h'          # cursor göster

    local editor="${EDITOR:-${VISUAL:-nano}}"
    local tmp
    tmp="$(mktemp)" || {
        STATUS="Temp file oluşturulamadı"
        set_raw
        return
    }

    printf '%s\n' "$COMMAND" > "$tmp"

    if "$editor" "$tmp"; then
        COMMAND="$(< "$tmp")"
        STATUS="Command edited with $editor"
        log_action "Command edited with external editor ($editor)"
    else
        STATUS="Editor cancelled or failed"
    fi

    rm -f "$tmp"

    # --- Kritik: Terminali zorla eski haline getir ---
    printf '\033[?1049h'       # alternate screen'e geri dön
    printf '\033[?25l'         # cursor gizle
    set_raw
}

save_command_to_file() {
    set_cooked
    local filepath
    read -r -e -p "Save command to file path: " filepath || true
    if [[ -n "$filepath" ]]; then
        if printf '%s\n' "$COMMAND" > "$filepath"; then
            STATUS="Command saved successfully"
            log_action "Command saved to $filepath"
        else
            STATUS="Failed to save file"
        fi
    fi
    set_raw
}

load_command_from_file() {
    set_cooked
    local filepath
    read -r -e -p "Load command from file path: " filepath || true
    if [[ -f "$filepath" ]]; then
        COMMAND="$(< "$filepath")"
        STATUS="Command loaded from file"
        log_action "Command loaded from $filepath"
    else
        STATUS="File not found"
    fi
    set_raw
}

toggle_color_theme() {
    COLOR_THEME=$(( (COLOR_THEME % 3) + 1 ))
    set_theme
    STATUS="Theme switched (Mode $COLOR_THEME)"
}

manage_bookmarks() {
    set_cooked
    local action
    printf '\nCOMMAND BOOKMARKS\n'
    printf '1. Add current command\n2. List & Load\n3. Remove\n'
    read -r -p "Action: " action || true
    case "$action" in
        1)
            if [[ -n "$COMMAND" ]]; then
                BOOKMARKS+=("$COMMAND")
                STATUS="Bookmark added"
            else
                STATUS="No command to bookmark"
            fi
            ;;
        2)
            if ((${#BOOKMARKS[@]} == 0)); then
                printf '  No bookmarks.\n'
            else
                local i
                for i in "${!BOOKMARKS[@]}"; do
                    printf '  %2d. %s\n' "$((i+1))" "${BOOKMARKS[$i]}"
                done
                local sel
                read -r -p "Load number (0=cancel): " sel || true
                if [[ "$sel" =~ ^[0-9]+$ ]] && (( sel >= 1 && sel <= ${#BOOKMARKS[@]} )); then
                    COMMAND="${BOOKMARKS[$((sel-1))]}"
                    STATUS="Bookmark loaded"
                fi
            fi
            ;;
        3)
            local i sel
            for i in "${!BOOKMARKS[@]}"; do
                printf '  %2d. %s\n' "$((i+1))" "${BOOKMARKS[$i]}"
            done
            read -r -p "Remove number: " sel || true
            if [[ "$sel" =~ ^[0-9]+$ ]] && (( sel >= 1 && sel <= ${#BOOKMARKS[@]} )); then
                unset 'BOOKMARKS[sel-1]'
                BOOKMARKS=("${BOOKMARKS[@]}")
                STATUS="Bookmark removed"
            fi
            ;;
    esac
    set_raw
}

manage_dir_bookmarks() {
    set_cooked
    local action
    printf '\nDIRECTORY BOOKMARKS\n'
    printf '1. Add current directory\n2. List & Go\n3. Remove\n'
    read -r -p "Action: " action || true
    case "$action" in
        1)
            DIR_BOOKMARKS+=("$WORKDIR")
            STATUS="Directory bookmarked"
            ;;
        2)
            if ((${#DIR_BOOKMARKS[@]} == 0)); then
                printf '  No directory bookmarks.\n'
            else
                local i
                for i in "${!DIR_BOOKMARKS[@]}"; do
                    printf '  %2d. %s\n' "$((i+1))" "${DIR_BOOKMARKS[$i]}"
                done
                local sel
                read -r -p "Go to number (0=cancel): " sel || true
                if [[ "$sel" =~ ^[0-9]+$ ]] && (( sel >= 1 && sel <= ${#DIR_BOOKMARKS[@]} )); then
                    local target="${DIR_BOOKMARKS[$((sel-1))]}"
                    if [[ -d "$target" ]]; then
                        WORKDIR="$target"
                        STATUS="Directory changed"
                    else
                        STATUS="Directory no longer exists"
                    fi
                fi
            fi
            ;;
        3)
            local i sel
            for i in "${!DIR_BOOKMARKS[@]}"; do
                printf '  %2d. %s\n' "$((i+1))" "${DIR_BOOKMARKS[$i]}"
            done
            read -r -p "Remove number: " sel || true
            if [[ "$sel" =~ ^[0-9]+$ ]] && (( sel >= 1 && sel <= ${#DIR_BOOKMARKS[@]} )); then
                unset 'DIR_BOOKMARKS[sel-1]'
                DIR_BOOKMARKS=("${DIR_BOOKMARKS[@]}")
                STATUS="Directory bookmark removed"
            fi
            ;;
    esac
    set_raw
}

show_statistics() {
    set_cooked
    local avg=0
    (( RUN_COUNT > 0 )) && avg=$(( TOTAL_TIME / RUN_COUNT ))
    printf '\n%sEXECUTION STATISTICS%s\n\n' "$C_BOLD" "$C_RESET"
    printf '  Total runs        : %s\n' "$RUN_COUNT"
    printf '  Successful        : %s\n' "$SUCCESS_COUNT"
    printf '  Failed            : %s\n' "$FAIL_COUNT"
    printf '  Total time        : %ss\n' "$TOTAL_TIME"
    printf '  Average duration  : %ss\n' "$avg"
    printf '  Last exit code    : %s\n' "$LAST_EXIT"
    printf '  Last duration     : %s\n' "$LAST_DURATION"
    pause
}

view_log() {
    set_cooked
    printf '\n%sRECENT LOG (last 30 lines)%s\n\n' "$C_BOLD" "$C_RESET"
    if [[ -f "$LOG_FILE" ]]; then
        tail -n 30 "$LOG_FILE"
    else
        printf '  Log file not found.\n'
    fi
    pause
}

show_help() {
    set_cooked
    printf '\n%sHELP & KEYBINDINGS%s\n\n' "$C_BOLD" "$C_RESET"
    cat << 'EOF'
  Navigation:
    ↑ / k          Move up
    ↓ / j          Move down
    Home           First item
    End            Last item
    Enter          Select / Activate
    q / Q          Quit
    H              Help

  Features:
    • Command Bookmarks     Save / load frequently used commands
    • Directory Bookmarks   Jump quickly between directories
    • External Editor       Edit multi-line commands with $EDITOR
    • Persistent Config     Settings survive restarts
    • Statistics            Track success rate & timing
    • Enhanced History      Includes timestamp + exit + duration
    • Log Viewer            Inspect ~/.bash_center.log

  Tips:
    - Use "Edit with external editor" for complex scripts
    - Save configuration after setting up your preferred profile
    - History stores last 50 entries automatically
EOF
    pause
}

clear_history() {
    HISTORY=()
    STATUS="History cleared"
    log_action "History cleared"
}

change_directory() {
    set_cooked
    local value
    read -r -e -p "Directory [$WORKDIR]: " value || true
    if [[ -n "$value" ]]; then
        if [[ -d "$value" ]]; then
            WORKDIR="$(cd -- "$value" && pwd -P)"
            STATUS="Directory updated"
        else
            STATUS="Invalid directory"
        fi
    fi
    set_raw
}

select_bash() {
    set_cooked
    local value old="$BASH_BIN"
    read -r -e -p "Bash executable [$BASH_BIN]: " value || true
    if [[ -n "$value" ]]; then
        BASH_BIN="$value"
        if resolve_bash; then
            STATUS="Executable updated"
        else
            BASH_BIN="$old"
            STATUS="Invalid executable"
        fi
    fi
    set_raw
}

edit_arguments() {
    set_cooked
    local action value index
    printf '\nPOSITIONAL ARGUMENTS\n'
    for index in "${!POSITIONAL[@]}"; do
        printf '  %d. %q\n' "$((index + 1))" "${POSITIONAL[$index]}"
    done
    printf '\n1. Add\n2. Remove\n3. Clear\n'
    read -r -p "Action: " action || true
    case "$action" in
        1)
            read -r -p "Argument: " value || true
            POSITIONAL+=("$value")
            ;;
        2)
            read -r -p "Argument number: " index || true
            if [[ "$index" =~ ^[0-9]+$ ]] && (( index >= 1 && index <= ${#POSITIONAL[@]} )); then
                unset 'POSITIONAL[index-1]'
                POSITIONAL=("${POSITIONAL[@]}")
            fi
            ;;
        3) POSITIONAL=() ;;
    esac
    STATUS="Arguments updated"
    set_raw
}

add_environment() {
    set_cooked
    local key value index found=0
    read -r -p "Variable name: " key || true
    if [[ ! "$key" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
        STATUS="Invalid variable name"
        set_raw
        return
    fi
    read -r -p "Variable value: " value || true
    for index in "${!ENV_VARS[@]}"; do
        if [[ "${ENV_VARS[$index]%%=*}" == "$key" ]]; then
            ENV_VARS[$index]="$key=$value"
            found=1
            break
        fi
    done
    (( found )) || ENV_VARS+=("$key=$value")
    STATUS="Environment updated"
    set_raw
}

remove_environment() {
    set_cooked
    local key index
    read -r -p "Variable name: " key || true
    for index in "${!ENV_VARS[@]}"; do
        if [[ "${ENV_VARS[$index]%%=*}" == "$key" ]]; then
            unset 'ENV_VARS[index]'
            ENV_VARS=("${ENV_VARS[@]}")
            STATUS="Variable removed"
            set_raw
            return
        fi
    done
    STATUS="Variable not found"
    set_raw
}

list_environment() {
    set_cooked
    printf '\nENVIRONMENT VARIABLES\n\n'
    if ((${#ENV_VARS[@]})); then
        printf '  %s\n' "${ENV_VARS[@]}"
    else
        printf '  No custom variables configured.\n'
    fi
    pause
}

set_timeout() {
    set_cooked
    local value
    read -r -p "Timeout in seconds (0 = disabled): " value || true
    if [[ "$value" =~ ^[0-9]+$ ]] && (( ${#value} <= 5 )) && (( value <= 86400 )); then
        TIMEOUT=$((10#$value))
        STATUS="Timeout updated"
    else
        STATUS="Invalid timeout"
    fi
    set_raw
}

# ─────────────────────────────────────────────
# Profiles
# ─────────────────────────────────────────────

profile_default() {
    LOGIN=0; INTERACTIVE=0; NOPROFILE=1; NORC=1
    ERREXIT=1; NOUNSET=1; PIPEFAIL=1; XTRACE=0; POSIX=0; CAPTURE=1
    STATUS="Default profile applied"
}

profile_strict() {
    profile_default
    XTRACE=1
    STATUS="Strict profile applied"
}

profile_login() {
    LOGIN=1; INTERACTIVE=0; NOPROFILE=0; NORC=0
    ERREXIT=1; NOUNSET=1; PIPEFAIL=1; XTRACE=0; POSIX=0; CAPTURE=1
    STATUS="Login profile applied"
}

profile_interactive() {
    LOGIN=0; INTERACTIVE=1; NOPROFILE=0; NORC=0
    ERREXIT=0; NOUNSET=0; PIPEFAIL=0; XTRACE=0; POSIX=0; CAPTURE=0
    STATUS="Interactive profile applied"
}

# ─────────────────────────────────────────────
# Argument builder & Execution
# ─────────────────────────────────────────────

build_args() {
    ARGS=()
    (( LOGIN )) && ARGS+=(-l)
    (( INTERACTIVE )) && ARGS+=(-i)
    (( NOPROFILE )) && ARGS+=(--noprofile)
    (( NORC )) && ARGS+=(--norc)
    (( ERREXIT )) && ARGS+=(-e)
    (( NOUNSET )) && ARGS+=(-u)
    (( PIPEFAIL )) && ARGS+=(-o pipefail)
    (( XTRACE )) && ARGS+=(-x)
    (( POSIX )) && ARGS+=(--posix)
    ARGS+=(-c "$COMMAND" "bash-center" "${POSITIONAL[@]}")
}

syntax_check() {
    if [[ -z "$COMMAND" ]]; then
        STATUS="Enter a command first"
        return
    fi
    if ! resolve_bash; then
        STATUS="Bash executable not found"
        return
    fi
    set_cooked
    printf '\n%sSYNTAX VALIDATION%s\n\n' "$C_BOLD" "$C_RESET"
    if "$RESOLVED_BASH" -n -c "$COMMAND" 2>&1; then
        printf '\n%sSyntax valid.%s\n' "$C_GREEN" "$C_RESET"
        STATUS="Syntax valid"
    else
        printf '\n%sSyntax invalid.%s\n' "$C_RED" "$C_RESET"
        STATUS="Syntax check failed"
    fi
    pause
}

execute_command() {
    if [[ -z "$COMMAND" ]]; then
        STATUS="Enter a command before execution"
        return
    fi
    if [[ ! -d "$WORKDIR" ]]; then
        STATUS="Working directory missing"
        return
    fi
    if ! resolve_bash; then
        STATUS="Bash executable not found"
        return
    fi

    build_args
    : > "$OUT"
    : > "$ERR"
    set_cooked

    printf '\n%sEXECUTION%s\n' "$C_BOLD" "$C_RESET"
    printf 'Executable: %s\n' "$RESOLVED_BASH"
    printf 'Directory:  %s\n' "$WORKDIR"
    printf 'Command:    %s\n' "$COMMAND"
    printf 'Timeout:    %ss\n\n' "$TIMEOUT"

    local start=$SECONDS
    local result
    local runner=("$RESOLVED_BASH" "${ARGS[@]}")

    RUNNING=1
    if (( TIMEOUT > 0 )); then
        runner=(timeout --signal=TERM --kill-after=2s "${TIMEOUT}s" "${runner[@]}")
    fi
    if (( ${#ENV_VARS[@]} )); then
        runner=(env "${ENV_VARS[@]}" "${runner[@]}")
    fi

    if (( CAPTURE && ! INTERACTIVE )); then
        (
            cd -- "$WORKDIR" || exit 125
            "${runner[@]}"
        ) >"$OUT" 2>"$ERR"
        result=$?

        printf '\n%sSTDOUT%s\n' "$C_BOLD" "$C_RESET"
        [[ -s "$OUT" ]] && cat -- "$OUT" || printf '%s(empty)%s\n' "$C_DIM" "$C_RESET"

        printf '\n%sSTDERR%s\n' "$C_BOLD" "$C_RESET"
        [[ -s "$ERR" ]] && cat -- "$ERR" || printf '%s(empty)%s\n' "$C_DIM" "$C_RESET"
    else
        (
            cd -- "$WORKDIR" || exit 125
            "${runner[@]}"
        )
        result=$?
    fi

    RUNNING=0
    local duration=$((SECONDS - start))
    LAST_EXIT=$result
    LAST_DURATION="${duration}s"
    RUN_COUNT=$((RUN_COUNT + 1))
    TOTAL_TIME=$((TOTAL_TIME + duration))

    if (( result == 0 )); then
        SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
        STATUS="Execution successful"
    else
        FAIL_COUNT=$((FAIL_COUNT + 1))
        STATUS="Execution failed (Exit: $result)"
    fi

    HISTORY+=("$(date '+%H:%M:%S')|$COMMAND|$result|${duration}s")
    if ((${#HISTORY[@]} > 50)); then
        HISTORY=("${HISTORY[@]: -50}")
    fi

    log_action "Executed: '$COMMAND' → exit $result in ${duration}s"

    printf '\n%sExit code: %s%s\n' "$C_BOLD" "$result" "$C_RESET"
    printf 'Duration: %ss\n' "$duration"
    pause
}

rerun_last() {
    if ((${#HISTORY[@]} == 0)); then
        STATUS="No previous command"
        return
    fi
    local last="${HISTORY[-1]}"
    COMMAND="${last#*|}"
    COMMAND="${COMMAND%%|*}"
    execute_command
}

view_output() {
    set_cooked
    printf '\n%sSTDOUT%s\n' "$C_BOLD" "$C_RESET"
    cat -- "$OUT"
    printf '\n%sSTDERR%s\n' "$C_BOLD" "$C_RESET"
    cat -- "$ERR"
    pause
}

show_history() {
    set_cooked
    local i selection
    printf '\n%sCOMMAND HISTORY (newest last)%s\n\n' "$C_BOLD" "$C_RESET"
    if ((${#HISTORY[@]} == 0)); then
        printf '  No commands executed yet.\n'
        pause
        return
    fi
    for i in "${!HISTORY[@]}"; do
        local entry="${HISTORY[$i]}"
        local ts="${entry%%|*}"
        local rest="${entry#*|}"
        local cmd="${rest%%|*}"
        local exitcode="${rest#*|}"
        exitcode="${exitcode%%|*}"
        local dur="${rest##*|}"
        printf '  %3d. [%s] exit:%-3s %4s  %s\n' "$((i+1))" "$ts" "$exitcode" "$dur" "$cmd"
    done
    read -r -p "Load command number (0 = cancel): " selection || true
    if [[ "$selection" =~ ^[0-9]+$ ]] && (( selection >= 1 && selection <= ${#HISTORY[@]} )); then
        local entry="${HISTORY[$((selection-1))]}"
        local rest="${entry#*|}"
        COMMAND="${rest%%|*}"
        STATUS="History command loaded"
    fi
    set_raw
}

# ─────────────────────────────────────────────
# Menu Actions Router
# ─────────────────────────────────────────────

activate() {
    case "$SELECTED" in
        0)  edit_command ;;
        1)  edit_with_editor ;;
        2)  syntax_check ;;
        3)  edit_arguments ;;
        4)  add_environment ;;
        5)  remove_environment ;;
        6)  list_environment ;;
        7)  change_directory ;;
        8)  manage_dir_bookmarks ;;
        9)  select_bash ;;
        10) set_timeout ;;
        11) save_command_to_file ;;
        12) load_command_from_file ;;
        13) manage_bookmarks ;;
        14) toggle_color_theme ;;
        15) profile_default ;;
        16) profile_strict ;;
        17) profile_login ;;
        18) profile_interactive ;;
        19) LOGIN=$((1 - LOGIN)) ;;
        20) INTERACTIVE=$((1 - INTERACTIVE)) ;;
        21) NOPROFILE=$((1 - NOPROFILE)) ;;
        22) NORC=$((1 - NORC)) ;;
        23) ERREXIT=$((1 - ERREXIT)) ;;
        24) NOUNSET=$((1 - NOUNSET)) ;;
        25) PIPEFAIL=$((1 - PIPEFAIL)) ;;
        26) XTRACE=$((1 - XTRACE)) ;;
        27) POSIX=$((1 - POSIX)) ;;
        28) CAPTURE=$((1 - CAPTURE)) ;;
        29) execute_command ;;
        30) rerun_last ;;
        31) view_output ;;
        32) show_history ;;
        33) clear_history ;;
        34) show_statistics ;;
        35) view_log ;;
        36)
            set_cooked
            printf '\n1. Save configuration\n2. Load configuration\n'
            local a
            read -r -p "Choice: " a || true
            case "$a" in
                1) save_config ;;
                2) load_config ;;
            esac
            set_raw
            ;;
        37) show_help ;;
        38) : > "$OUT"; : > "$ERR"; STATUS="Output cleared" ;;
        39) exit 0 ;;
    esac
}

# ─────────────────────────────────────────────
# Keyboard & Main Loop
# ─────────────────────────────────────────────

read_key() {
    local key extra
    IFS= read -rsn1 key || return 1
    case "$key" in
        $'\x1b')
            IFS= read -rsn2 -t 0.15 extra || return 0
            case "$extra" in
                '[A') SELECTED=$(( (SELECTED - 1 + ${#MENU[@]}) % ${#MENU[@]} )) ;;
                '[B') SELECTED=$(( (SELECTED + 1) % ${#MENU[@]} )) ;;
                '[H') SELECTED=0 ;;
                '[F') SELECTED=$((${#MENU[@]} - 1)) ;;
            esac
            ;;
        '') activate ;;
        q|Q) exit 0 ;;
        j|J) SELECTED=$(( (SELECTED + 1) % ${#MENU[@]} )) ;;
        k|K) SELECTED=$(( (SELECTED - 1 + ${#MENU[@]}) % ${#MENU[@]} )) ;;
        h|H) show_help ;;
    esac
}

main() {
    log_action "Bash Control Center $VERSION started"
    [[ -f "$CONFIG_FILE" ]] && load_config
    enter_terminal || exit 1
    while true; do
        render
        read_key || break
    done
}

main
