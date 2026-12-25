#!/usr/bin/env bash
# Remove only TermH startup blocks and installed scripts; preserve user data/fonts.
set -eu

remove_hook() {
    rc_file="$1"
    [ -f "$rc_file" ] || return 0
    begin='# >>> TermH Banner >>>'
    end='# <<< TermH Banner <<<'
    tmp="$(mktemp "${TMPDIR:-$HOME}/termh-rc.XXXXXX")"
    awk -v begin="$begin" -v end="$end" '
        $0 == begin { skip = 1; next }
        $0 == end   { skip = 0; next }
        !skip { print }
    ' "$rc_file" > "$tmp"
    cat "$tmp" > "$rc_file"
    rm -f "$tmp"
    printf 'Startup hook সরানো হয়েছে: %s\n' "${rc_file##*/}"
}

remove_hook "$HOME/.bashrc"
remove_hook "$HOME/.zshrc"
rm -f "$HOME/.termh/bin/termh" "$HOME/.termh/init.sh" "$HOME/.termh/uninstall.sh" "$HOME/.termh/catalogs.sh"
rmdir "$HOME/.termh/bin" 2>/dev/null || true
printf '\nTermH startup hook এবং program সরানো হয়েছে।\n'
printf 'আপনার ব্যানার config, backup এবং ~/.termux/font.ttf রাখা হয়েছে।\n'
