#!/usr/bin/env bash
# TermH installer for Termux. No package installation or root access required.
set -eu

[ -n "${HOME:-}" ] || { printf "HOME is not set.\n" >&2; exit 1; }

REPO_RAW="https://raw.githubusercontent.com/avirupgaming59-hue/TermH/main"
APP_DIR="$HOME/.termh"
STAGE=""

if [ -z "${PREFIX:-}" ] || [ ! -d "${PREFIX:-/nonexistent}" ]; then
    printf 'Run this installer inside Termux.\n' >&2
    exit 1
fi

if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    printf 'curl or wget is missing. Install it with: pkg install curl -y\n' >&2
    exit 1
fi

STAGE="$(mktemp -d "${TMPDIR:-$HOME}/termh-install.XXXXXX")"
cleanup() { [ -n "$STAGE" ] && rm -rf "$STAGE"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

fetch() {
    local url="$1"
    local output="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 2 --connect-timeout 20 --max-time 120 --silent --show-error "$url" -o "$output"
    else
        wget -q --timeout=30 -O "$output" "$url"
    fi
    [ -s "$output" ] || {
        printf 'Downloaded file is empty: %s\n' "$url" >&2
        return 1
    }
}

printf 'Downloading TermH files...\n'
fetch "$REPO_RAW/termh" "$STAGE/termh"
fetch "$REPO_RAW/init.sh" "$STAGE/init.sh"
fetch "$REPO_RAW/uninstall.sh" "$STAGE/uninstall.sh"
fetch "$REPO_RAW/catalogs.sh" "$STAGE/catalogs.sh"
fetch "$REPO_RAW/banner.sh" "$STAGE/banner.sh"

for script in "$STAGE/termh" "$STAGE/init.sh" "$STAGE/uninstall.sh" "$STAGE/catalogs.sh" "$STAGE/banner.sh"; do
    bash -n "$script"
done

mkdir -p "$APP_DIR/bin" "$APP_DIR/backups" "$HOME/.config/termh"

install_file() {
    local source="$1"
    local target="$2"
    local staged="${target}.new"
    cp "$source" "$staged"
    chmod 600 "$staged"
    mv -f "$staged" "$target"
}

# Download and validate every file before replacing any installed script.
install_file "$STAGE/termh" "$APP_DIR/bin/termh"
install_file "$STAGE/init.sh" "$APP_DIR/init.sh"
install_file "$STAGE/uninstall.sh" "$APP_DIR/uninstall.sh"
install_file "$STAGE/catalogs.sh" "$APP_DIR/catalogs.sh"
install_file "$STAGE/banner.sh" "$APP_DIR/banner.sh"

termh_hook_state() {
    local rc_file="$1"
    local begin='# >>> TermH Banner >>>'
    local end='# <<< TermH Banner <<<'
    local has_begin=0
    local has_end=0
    grep -Fq "$begin" "$rc_file" && has_begin=1 || :
    grep -Fq "$end" "$rc_file" && has_end=1 || :
    if [ "$has_begin" -eq 0 ] && [ "$has_end" -eq 0 ]; then
        printf 'absent'
        return 0
    fi
    if [ "$has_begin" -eq 1 ] && [ "$has_end" -eq 1 ] &&
       awk -v begin="$begin" -v end="$end" '
           $0 == begin {
               if (inside) invalid=1
               inside=1
               next
           }
           $0 == end {
               if (!inside) invalid=1
               else pairs++
               inside=0
               next
           }
           END {
               if (inside || invalid || pairs != 1) exit 1
           }
       ' "$rc_file"; then
        printf 'present'
        return 0
    fi
    printf 'invalid'
}

add_hook() {
    local rc_file="$1"
    local rc_name="${rc_file##*/}"
    local begin='# >>> TermH Banner >>>'
    local end='# <<< TermH Banner <<<'
    local state
    mkdir -p "${rc_file%/*}"
    [ -f "$rc_file" ] || : > "$rc_file"

    state="$(termh_hook_state "$rc_file")"
    case "$state" in
        present)
            printf 'Startup hook already exists: %s\n' "$rc_name"
            return 0
            ;;
        invalid)
            printf 'Incomplete or duplicated TermH markers in %s; leaving it unchanged.\n' "$rc_name" >&2
            return 1
            ;;
    esac

    stamp="$(date +%Y%m%d-%H%M%S)-$$"
    cp -p "$rc_file" "$APP_DIR/backups/${rc_name}.${stamp}.bak"
    {
        printf '\n%s\n' "$begin"
        printf '[ -r "$HOME/.termh/init.sh" ] && . "$HOME/.termh/init.sh"\n'
        printf '%s\n' "$end"
    } >> "$rc_file"
    printf 'Added startup hook: %s\n' "$rc_name"
}

# Install for both common interactive shells without replacing user settings.
add_hook "$HOME/.bashrc"
add_hook "$HOME/.zshrc"

printf '\nTermH installation complete.\n'
if [ -t 1 ] && [ -r /dev/tty ]; then
    printf 'Opening the setup menu...\n\n'
    bash "$APP_DIR/bin/termh" </dev/tty
else
    printf 'Open a shell and run: termh\n'
fi
printf '\nThe custom banner will appear in each new Bash/Zsh session after you save it.\n'
printf 'To load the command now in Zsh: source ~/.zshrc\n'
printf 'For Bash: source ~/.bashrc\n'
