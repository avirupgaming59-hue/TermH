#!/usr/bin/env bash
# Remove only TermH startup blocks and installed scripts; preserve user data/fonts.
set -eu

remove_hook() {
    local rc_file="$1" tmp status
    [ -f "$rc_file" ] || return 0
    begin='# >>> TermH Banner >>>'
    end='# <<< TermH Banner <<<'
    tmp="$(mktemp "${TMPDIR:-$HOME}/termh-rc.XXXXXX")"
    awk -v begin="$begin" -v end="$end" '
        { lines[NR] = $0 }
        END {
            i = 1
            while (i <= NR) {
                if (lines[i] == begin) {
                    j = i + 1
                    while (j <= NR && lines[j] != end && lines[j] != begin) j++
                    if (j <= NR && lines[j] == end) {
                        removed++
                        i = j + 1
                        continue
                    }
                }
                print lines[i]
                i++
            }
            if (removed == 0) exit 2
        }
    ' "$rc_file" > "$tmp" || {
        status=$?
        rm -f "$tmp"
        if [ "$status" -eq 2 ]; then
            printf 'No complete TermH startup block found in %s; file left unchanged.\n' "${rc_file##*/}"
            return 0
        fi
        printf 'Could not safely inspect %s; file left unchanged.\n' "${rc_file##*/}" >&2
        return 1
    }
    cat "$tmp" > "$rc_file"
    rm -f "$tmp"
    printf 'Removed startup hook: %s\n' "${rc_file##*/}"
}

remove_hook "$HOME/.bashrc"
remove_hook "$HOME/.zshrc"
rm -f "$HOME/.termh/bin/termh" "$HOME/.termh/init.sh" "$HOME/.termh/uninstall.sh" "$HOME/.termh/catalogs.sh" "$HOME/.termh/banner.sh"
rmdir "$HOME/.termh/bin" 2>/dev/null || true
printf '\nTermH startup hooks and program files have been removed.\n'
printf 'Your banner configuration, backups, and ~/.termux/font.ttf have been preserved.\n'
