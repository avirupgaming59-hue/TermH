#!/usr/bin/env bash
# TermH installer for Termux. No package installation or root access required.
set -eu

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
trap cleanup EXIT INT TERM

fetch() {
    url="$1"
    output="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 2 --connect-timeout 20 --max-time 120 --silent --show-error "$url" -o "$output"
    else
        wget -q --timeout=30 -O "$output" "$url"
    fi
}

printf 'Downloading TermH files...\n'
fetch "$REPO_RAW/termh" "$STAGE/termh"
fetch "$REPO_RAW/init.sh" "$STAGE/init.sh"
fetch "$REPO_RAW/uninstall.sh" "$STAGE/uninstall.sh"
fetch "$REPO_RAW/catalogs.sh" "$STAGE/catalogs.sh"
fetch "$REPO_RAW/banner.sh" "$STAGE/banner.sh"

mkdir -p "$APP_DIR/bin" "$APP_DIR/backups" "$HOME/.config/termh"
cp "$STAGE/termh" "$APP_DIR/bin/termh"
cp "$STAGE/init.sh" "$APP_DIR/init.sh"
cp "$STAGE/uninstall.sh" "$APP_DIR/uninstall.sh"
cp "$STAGE/catalogs.sh" "$APP_DIR/catalogs.sh"
cp "$STAGE/banner.sh" "$APP_DIR/banner.sh"
chmod 600 "$APP_DIR/bin/termh" "$APP_DIR/init.sh" "$APP_DIR/catalogs.sh" "$APP_DIR/banner.sh"
chmod 700 "$APP_DIR/uninstall.sh"

add_hook() {
    rc_file="$1"
    rc_name="${rc_file##*/}"
    begin='# >>> TermH Banner >>>'
    end='# <<< TermH Banner <<<'
    mkdir -p "${rc_file%/*}"
    [ -f "$rc_file" ] || : > "$rc_file"

    if ! grep -Fq "$begin" "$rc_file"; then
        stamp="$(date +%Y%m%d-%H%M%S)"
        cp -p "$rc_file" "$APP_DIR/backups/${rc_name}.${stamp}.bak"
        {
            printf '\n%s\n' "$begin"
            printf '[ -r "$HOME/.termh/init.sh" ] && . "$HOME/.termh/init.sh"\n'
            printf '%s\n' "$end"
        } >> "$rc_file"
        printf 'Added startup hook: %s\n' "$rc_name"
    else
        printf 'Startup hook already exists: %s\n' "$rc_name"
    fi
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
