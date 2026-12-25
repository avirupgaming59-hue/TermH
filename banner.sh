# TermH user-controlled banner builder.
# No templates or external banner executables are used.

TERMH_BANNER_DIR="$HOME/.config/termh/banner"

termh_banner_read() {
    read_value "$TERMH_BANNER_DIR/$1"
}

termh_banner_clean() {
    local cleaned
    cleaned="$(printf '%s' "$1" |
        sed 's/\x1b\[[0-9;]*[[:alpha:]]//g' |
        tr -d '\000-\037\177')"
    printf '%s' "$cleaned" |
        LC_CTYPE="\${LC_CTYPE:-\${LANG:-C.UTF-8}}" awk '
            {
                if (length($0) > 120) $0 = substr($0, 1, 120)
                printf "%s", $0
            }
        '
}

termh_banner_normalize_number() {
    local value="$1"
    case "$value" in
        ""|*[!0-9]*) return 1 ;;
    esac
    value="$(printf '%s' "$value" | sed 's/^0*//')"
    [ -n "$value" ] || value=0
    [ "\${#value}" -le 3 ] || return 1
    printf '%s' "$value"
}

termh_banner_write() {
    local key="$1" value="$2"
    mkdir -p "$TERMH_BANNER_DIR"
    printf '%s\n' "$value" > "$TERMH_BANNER_DIR/$key"
}

termh_banner_prompt_text() {
    local key="$1" label="$2" old value
    old="$(termh_banner_read "$key")"
    printf '\n%s\n' "$label"
    [ -n "$old" ] && printf 'Current: %s\n' "$old"
    read -r -p 'New value (Enter clears it): ' value || return 1
    value="$(termh_banner_clean "$value")"
    termh_banner_write "$key" "$value"
    printf 'Saved.\n'
}

termh_banner_prompt_pattern() {
    local key="$1" label="$2" old value
    old="$(termh_banner_read "$key")"
    printf '\n%s\n' "$label"
    [ -n "$old" ] && printf 'Current: %s\n' "$old"
    read -r -p 'Enter 1-8 printable ASCII characters (Enter clears): ' value || return 1
    if [ -n "$value" ] && ! printf '%s' "$value" | LC_ALL=C grep -Eq '^[ -~]{1,8}$'; then
        printf 'Use 1-8 printable ASCII characters only.\n'
        return 1
    fi
    termh_banner_write "$key" "$value"
    printf 'Saved.\n'
}

termh_banner_prompt_side() {
    local key="$1" label="$2" old value count
    old="$(termh_banner_read "$key")"
    printf '\n%s\n' "$label"
    [ -n "$old" ] && printf 'Current: %s\n' "$old"
    read -r -p 'Enter one printable ASCII character (Enter disables): ' value || return 1
    if [ -n "$value" ]; then
        count="$(printf '%s' "$value" | LC_ALL=C wc -c | tr -d ' ')"
        if [ "$count" -ne 1 ] || ! printf '%s' "$value" | LC_ALL=C grep -Eq '^[ -~]$'; then
            printf 'Enter exactly one printable ASCII character.\n'
            return 1
        fi
    fi
    termh_banner_write "$key" "$value"
    printf 'Saved.\n'
}

termh_banner_prompt_width() {
    local value
    read -r -p 'Banner width (20-100 columns): ' value || return 1
    value="$(termh_banner_normalize_number "$value")" || {
        printf 'Enter a number from 20 to 100.\n'
        return 1
    }
    if [ "$value" -lt 20 ] || [ "$value" -gt 100 ]; then
        printf 'Width must be between 20 and 100.\n'
        return 1
    fi
    termh_banner_write width "$value"
    printf 'Saved.\n'
}

termh_banner_prompt_alignment() {
    local value
    printf '\nText alignment\n [1] Left\n [2] Center\n [3] Right\n'
    read -r -p 'Select [1-3]: ' value || return 1
    case "$value" in
        1) termh_banner_write alignment left ;;
        2) termh_banner_write alignment center ;;
        3) termh_banner_write alignment right ;;
        *) printf 'Invalid selection.\n'; return 1 ;;
    esac
    printf 'Saved.\n'
}

termh_banner_prompt_color() {
    local value
    read -r -p 'ANSI 256-color code (0-255): ' value || return 1
    value="$(termh_banner_normalize_number "$value")" || {
        printf 'Enter a number from 0 to 255.\n'
        return 1
    }
    if [ "$value" -gt 255 ]; then printf 'Color code must be between 0 and 255.\n'; return 1; fi
    termh_banner_write color "$value"
    printf 'Saved.\n'
}

termh_banner_toggle() {
    local key="$1" label="$2" current
    current="$(termh_banner_read "$key")"
    if [ "$current" = "1" ]; then
        termh_banner_write "$key" 0
        printf '%s: OFF\n' "$label"
    else
        termh_banner_write "$key" 1
        printf '%s: ON\n' "$label"
    fi
}

termh_banner_repeat() {
    local pattern="$1" width="$2"
    [ -n "$pattern" ] || return 0
    awk -v p="$pattern" -v w="$width" 'BEGIN {
        n = length(p)
        for (i = 0; i < w; i++)
            printf "%s", substr(p, (i % n) + 1, 1)
    }'
}

termh_banner_format_text() {
    local text="$1" width="$2" alignment="$3"
    awk -v text="$text" -v width="$width" -v alignment="$alignment" '
        BEGIN {
            n = length(text)
            if (n > width) {
                text = substr(text, 1, width)
                n = width
            }
            pad = width - n
            if (alignment == "center") {
                left = int(pad / 2)
                right = pad - left
            } else if (alignment == "right") {
                left = pad
                right = 0
            } else {
                left = 0
                right = pad
            }
            printf "%*s%s%*s", left, "", text, right, ""
        }
    '
}

termh_render_custom_banner() {
    local force="${1:-0}"
    local width alignment color top bottom left right inner name
    local header subtitle line1 line2 shell_info date_info shell_label
    local -a rows=()

    [ "$force" = "1" ] || [ "$(termh_banner_read enabled)" = "1" ] || return 1

    width="$(termh_banner_read width)"
    alignment="$(termh_banner_read alignment)"
    color="$(termh_banner_read color)"
    top="$(termh_banner_read top)"
    bottom="$(termh_banner_read bottom)"
    left="$(termh_banner_read left)"
    right="$(termh_banner_read right)"
    header="$(termh_banner_clean "$(termh_banner_read header)")"
    subtitle="$(termh_banner_clean "$(termh_banner_read subtitle)")"
    line1="$(termh_banner_clean "$(termh_banner_read line1)")"
    line2="$(termh_banner_clean "$(termh_banner_read line2)")"
    shell_info="$(termh_banner_read show_shell)"
    date_info="$(termh_banner_read show_date)"
    name="$(termh_banner_clean "$(read_value "$CONFIG_DIR/name")")"
    [ -n "$name" ] || name="Termux"

    width="$(termh_banner_normalize_number "$width")" || return 1
    [ "$width" -ge 20 ] && [ "$width" -le 100 ] || return 1
    color="$(termh_banner_normalize_number "$color")" || return 1
    [ "$color" -le 255 ] || return 1
    case "$alignment" in left|center|right) ;; *) return 1 ;; esac
    inner=$((width - 4))
    [ -n "$header" ] && rows+=("$header")
    rows+=("$name")
    [ -n "$subtitle" ] && rows+=("$subtitle")
    [ -n "$line1" ] && rows+=("$line1")
    [ -n "$line2" ] && rows+=("$line2")
    if [ "$shell_info" = "1" ]; then
        shell_label="$(basename "\${SHELL:-}" 2>/dev/null)"
        [ -n "$shell_label" ] && rows+=("Shell: $shell_label")
    fi
    if [ "$date_info" = "1" ]; then
        rows+=("$(date '+%Y-%m-%d %H:%M')")
    fi

    printf '\033[38;5;%sm' "$color"
    if [ -n "$top" ]; then
        termh_banner_repeat "$top" "$width"
        printf '\n'
    fi
    local row
    for row in "${rows[@]}"; do
        printf '%s ' "$left"
        termh_banner_format_text "$row" "$inner" "$alignment"
        printf ' %s\n' "$right"
    done
    if [ -n "$bottom" ]; then
        termh_banner_repeat "$bottom" "$width"
        printf '\n'
    fi
    printf '%s\n' "$RESET"
}

termh_banner_save_activate() {
    local width alignment color
    width="$(termh_banner_read width)"
    alignment="$(termh_banner_read alignment)"
    color="$(termh_banner_read color)"
    width="$(termh_banner_normalize_number "$width")" || {
        printf 'Set the banner width first.\n'
        return 1
    }
    [ "$width" -ge 20 ] && [ "$width" -le 100 ] || {
        printf 'Set a valid banner width first.\n'; return 1;
    }
    case "$alignment" in left|center|right) ;; *) printf 'Select a text alignment first.\n'; return 1 ;; esac
    color="$(termh_banner_normalize_number "$color")" || {
        printf 'Set an ANSI color code first.\n'
        return 1
    }
    [ "$color" -le 255 ] || { printf 'Set a valid color code first.\n'; return 1; }
    termh_banner_write width "$width"
    termh_banner_write color "$color"
    termh_banner_write enabled 1
    printf 'Your custom banner is saved and enabled.\n'
    termh_render_custom_banner 1
}

termh_banner_builder() {
    local choice
    mkdir -p "$TERMH_BANNER_DIR"
    while :; do
        printf '\n'
        printf '============================================\n'
        printf '           CUSTOM BANNER BUILDER             \n'
        printf '============================================\n'
        printf ' Top pattern:    %s\n' "$(termh_banner_read top)"
        printf ' Bottom pattern: %s\n' "$(termh_banner_read bottom)"
        printf ' Left / Right:   %s / %s\n' "$(termh_banner_read left)" "$(termh_banner_read right)"
        printf ' Width:          %s\n' "$(termh_banner_read width)"
        printf ' Alignment:      %s\n' "$(termh_banner_read alignment)"
        printf ' Color (0-255):  %s\n' "$(termh_banner_read color)"
        printf '--------------------------------------------\n'
        printf ' [1] Set top border pattern\n'
        printf ' [2] Set bottom border pattern\n'
        printf ' [3] Set left border character\n'
        printf ' [4] Set right border character\n'
        printf ' [5] Set banner width\n'
        printf ' [6] Set text alignment\n'
        printf ' [7] Set accent color (0-255)\n'
        printf ' [8] Set header text\n'
        printf ' [9] Set subtitle text\n'
        printf '[10] Set extra line 1\n'
        printf '[11] Set extra line 2\n'
        printf '[12] Toggle shell information (currently %s)\n' "$( [ "$(termh_banner_read show_shell)" = "1" ] && printf ON || printf OFF )"
        printf '[13] Toggle date/time (currently %s)\n' "$( [ "$(termh_banner_read show_date)" = "1" ] && printf ON || printf OFF )"
        printf '[14] Preview\n'
        printf '[15] Save and enable banner\n'
        printf '[16] Disable custom banner\n'
        printf ' [0] Back\n'
        read -r -p 'Banner Builder > ' choice || break
        case "$choice" in
            1) termh_banner_prompt_pattern top 'Top border pattern' ;;
            2) termh_banner_prompt_pattern bottom 'Bottom border pattern' ;;
            3) termh_banner_prompt_side left 'Left border character' ;;
            4) termh_banner_prompt_side right 'Right border character' ;;
            5) termh_banner_prompt_width ;;
            6) termh_banner_prompt_alignment ;;
            7) termh_banner_prompt_color ;;
            8) termh_banner_prompt_text header 'Header text' ;;
            9) termh_banner_prompt_text subtitle 'Subtitle text' ;;
            10) termh_banner_prompt_text line1 'Extra line 1' ;;
            11) termh_banner_prompt_text line2 'Extra line 2' ;;
            12) termh_banner_toggle show_shell 'Shell information' ;;
            13) termh_banner_toggle show_date 'Date and time' ;;
            14)
                if ! termh_render_custom_banner 1; then
                    printf 'Set a valid width, alignment, and color before previewing.\n'
                fi
                pause
                ;;
            15) termh_banner_save_activate; pause ;;
            16) termh_banner_write enabled 0; printf 'Custom banner disabled.\n'; pause ;;
            0) break ;;
            *) printf 'Invalid selection.\n' ;;
        esac
    done
}
