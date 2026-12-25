# TermH online font catalogs.
# Download targets are built internally from the supported upstream providers.
# Each catalog page displays at most 50 entries.

TERMH_CATALOG_DIR="$HOME/.termh/catalogs"
TERMH_PAGE_SIZE=50

termh_catalog_tools() {
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        printf 'Install curl or wget to download catalog entries.\n'
        return 1
    fi
    mkdir -p "$TERMH_CATALOG_DIR" "$TERMH_CATALOG_DIR/tmp"
}

termh_catalog_require_jq() {
    if command -v jq >/dev/null 2>&1; then return 0; fi
    printf '\nThe Google Fonts catalog requires jq.\n'
    if ! command -v pkg >/dev/null 2>&1; then
        printf 'Termux package manager was not found.\n'
        return 1
    fi
    read -r -p 'Install jq now? [Y/n] ' answer || return 1
    case "$answer" in n|N|no|NO) return 1 ;; esac
    pkg install jq -y || return 1
}

termh_download_url() {
    local url="$1" output="$2"
    if command -v curl >/dev/null 2>&1; then
        curl --globoff -A 'TermH-Termux/1.4.0' -fL --retry 2 --connect-timeout 20 --max-time 300 --silent --show-error "$url" -o "$output"
    else
        wget -q --timeout=45 -O "$output" "$url"
    fi
}

termh_ensure_nerd_catalog() {
    local release_tmp="$TERMH_CATALOG_DIR/tmp/nerd-release.html"
    local assets_tmp="$TERMH_CATALOG_DIR/tmp/nerd-assets.html"
    local names_tmp="$TERMH_CATALOG_DIR/tmp/nerd-names"
    local catalog_tmp="$TERMH_CATALOG_DIR/tmp/nerd-fonts.tsv"
    local ref_tmp="$TERMH_CATALOG_DIR/tmp/nerd-ref"
    local ref family label
    if [ -s "$TERMH_CATALOG_DIR/nerd-fonts.tsv" ] && [ -s "$TERMH_CATALOG_DIR/nerd-ref" ]; then return 0; fi
    rm -f "$TERMH_CATALOG_DIR/nerd-fonts.tsv" "$TERMH_CATALOG_DIR/nerd-ref"
    printf 'Loading the Nerd Fonts catalog from the public releases page...\n'
    if ! termh_download_url 'https://github.com/ryanoasis/nerd-fonts/releases/latest' "$release_tmp"; then
        printf 'Could not open the public Nerd Fonts releases page.\n'; return 1
    fi
    ref="$(grep -oE 'releases/tag/v[0-9]+(\.[0-9]+)+' "$release_tmp" | head -n 1 | sed 's#^.*/##')"
    if [ -z "$ref" ]; then
        ref="$(grep -oE 'data-tag-name="v[0-9]+(\.[0-9]+)+' "$release_tmp" | head -n 1 | sed -E 's/.*="([^"]+)".*/\1/')"
    fi
    case "$ref" in
        v[0-9]*.[0-9]*.[0-9]*) ;;
        *) printf 'Could not identify the latest Nerd Fonts release tag.\n'; return 1 ;;
    esac
    if ! termh_download_url "https://github.com/ryanoasis/nerd-fonts/releases/expanded_assets/$ref" "$assets_tmp"; then
        printf 'Could not retrieve the Nerd Fonts release asset list.\n'; return 1
    fi
    grep -oE 'href="[^"]+/releases/download/[^"]+\.tar\.xz"' "$assets_tmp" |
        sed -E 's#^href="[^"]*/([^"/]+)\.tar\.xz"$#\1#' |
        grep -E '^[A-Za-z0-9][A-Za-z0-9._+-]*$' |
        grep -Ev '^(FontPatcher|NerdFontsSymbolsOnly)$' |
        sort -fu > "$names_tmp"
    if [ ! -s "$names_tmp" ]; then
        printf 'No font archives were found in the Nerd Fonts release.\n'; return 1
    fi
    : > "$catalog_tmp"
    while IFS= read -r family; do
        [ -n "$family" ] || continue
        label="$(printf '%s' "$family" | sed -E 's/([a-z])([A-Z])/\1 \2/g')"
        printf '%s\t%s Nerd Font Mono\n' "$family" "$label" >> "$catalog_tmp"
    done < "$names_tmp"
    printf '%s\n' "$ref" > "$ref_tmp"
    mv "$catalog_tmp" "$TERMH_CATALOG_DIR/nerd-fonts.tsv"
    mv "$ref_tmp" "$TERMH_CATALOG_DIR/nerd-ref"
}

termh_ensure_google_catalog() {
    local raw_tmp="$TERMH_CATALOG_DIR/tmp/google-metadata.raw"
    local clean_tmp="$TERMH_CATALOG_DIR/tmp/google-metadata.json"
    local catalog_tmp="$TERMH_CATALOG_DIR/tmp/google-families.tsv"
    local unsorted_tmp="$TERMH_CATALOG_DIR/tmp/google-families.unsorted.tsv"
    local url valid=0
    if [ -s "$TERMH_CATALOG_DIR/google-families.tsv" ] &&
       [ -s "$TERMH_CATALOG_DIR/google-metadata.json" ] &&
       jq -e '.familyMetadataList | type == "array"' "$TERMH_CATALOG_DIR/google-metadata.json" >/dev/null 2>&1; then
        return 0
    fi
    rm -f "$TERMH_CATALOG_DIR/google-families.tsv" "$TERMH_CATALOG_DIR/google-metadata.json"
    printf 'Loading the Google Fonts live metadata catalog...\n'
    for url in \
        'https://fonts.google.com/metadata/fonts' \
        'https://fonts.sandbox.google.com/metadata/fonts'; do
        rm -f "$raw_tmp" "$clean_tmp"
        if ! termh_download_url "$url" "$raw_tmp"; then continue; fi
        if jq -e '.familyMetadataList | type == "array"' "$raw_tmp" >/dev/null 2>&1; then
            cp "$raw_tmp" "$clean_tmp"
        else
            tail -c +5 "$raw_tmp" > "$clean_tmp"
        fi
        if jq -e '.familyMetadataList | type == "array" and length > 0' "$clean_tmp" >/dev/null 2>&1; then
            valid=1
            break
        fi
    done
    if [ "$valid" -ne 1 ]; then
        rm -f "$raw_tmp" "$clean_tmp"
        printf 'Google Fonts metadata could not be retrieved from either official host.\n'
        printf 'The current font selection and cached catalogs were left unchanged.\n'
        return 1
    fi
    if ! jq -r '
        .familyMetadataList[]
        | select(.family? != null and (.family | type == "string"))
        | [(.family | ascii_downcase | gsub("[^a-z0-9]"; "")), .family]
        | select(.[0] != "")
        | @tsv
    ' "$clean_tmp" > "$unsorted_tmp"; then
        rm -f "$raw_tmp" "$clean_tmp" "$unsorted_tmp"
        printf 'The Google Fonts metadata could not be parsed.\\n'
        return 1
    fi
    if ! sort -f -k2,2 -u "$unsorted_tmp" > "$catalog_tmp"; then
        rm -f "$raw_tmp" "$clean_tmp" "$unsorted_tmp" "$catalog_tmp"
        printf 'The Google Fonts family list could not be sorted.\\n'
        return 1
    fi
    rm -f "$unsorted_tmp"
    if [ ! -s "$catalog_tmp" ]; then
        rm -f "$raw_tmp" "$clean_tmp" "$catalog_tmp"
        printf 'The Google Fonts metadata contained no usable family names.\n'
        return 1
    fi
    mv "$clean_tmp" "$TERMH_CATALOG_DIR/google-metadata.json"
    mv "$catalog_tmp" "$TERMH_CATALOG_DIR/google-families.tsv"
    rm -f "$raw_tmp"
}

termh_refresh_catalogs() {
    rm -f "$TERMH_CATALOG_DIR/nerd-fonts.tsv" "$TERMH_CATALOG_DIR/nerd-ref" \
        "$TERMH_CATALOG_DIR/google-families.tsv" "$TERMH_CATALOG_DIR/google-metadata.json"
    printf 'The font catalog cache has been cleared. It will reload when opened.\n'
}

termh_font_magic_ok() {
    local file="$1" magic
    [ -s "$file" ] || return 1
    magic="$(od -An -N4 -tx1 "$file" 2>/dev/null | tr -d ' \n')"
    case "$magic" in 00010000|4f54544f|74727565) return 0 ;; *) return 1 ;; esac
}

termh_commit_font_file() {
    local source="$1" label="$2" provider="$3"
    local target="$HOME/.termux/font.ttf"
    local backup="$HOME/.termh/backups/font.ttf.original"
    local size
    size="$(wc -c < "$source" | tr -d '[:space:]')"
    if [ "$size" -gt 33554432 ]; then
        printf 'The font file exceeds 32 MB. Installation was cancelled.\n'; return 1
    fi
    if ! termh_font_magic_ok "$source"; then
        printf 'The downloaded file is not a valid TTF/OTF font.\n'; return 1
    fi
    mkdir -p "$HOME/.termux" "$HOME/.termh/backups" "$CONFIG_DIR"
    if [ -f "$target" ] && [ ! -f "$backup" ]; then
        if ! cp -p "$target" "$backup"; then
            printf 'The existing font could not be backed up. Installation was cancelled.\n'; return 1
        fi
    fi
    if ! cp "$source" "$target.new" || ! mv "$target.new" "$target"; then
        rm -f "$target.new"; printf 'The new font could not be installed.\n'; return 1
    fi
    printf '%s\n' "$label" > "$CONFIG_DIR/font-name"
    printf '%s\n' "$provider" > "$CONFIG_DIR/font-provider"
    printf '\nInstalled: %s\n' "$label"
    printf 'Fully close and reopen Termux to apply the font.\n'
}

termh_install_font_url() {
    local url="$1" label="$2" provider="$3"
    local tmp status
    tmp="$(mktemp "$TERMH_CATALOG_DIR/tmp/font.XXXXXX")" || return 1
    printf '\nDownloading %s...\n' "$label"
    if ! termh_download_url "$url" "$tmp"; then
        rm -f "$tmp"; printf 'Download failed. The current font was not changed.\n'; return 1
    fi
    if termh_commit_font_file "$tmp" "$label" "$provider"; then status=0; else status=$?; fi
    rm -f "$tmp"
    return "$status"
}

termh_select_nerd_font_entry() {
    local archive="$1"
    tar -tJf "$archive" 2>/dev/null | awk '
        {
            count = split($0, parts, "/")
            name = tolower(parts[count])
            if (name !~ /[.](ttf|otf)$/) next
            score = 99
            if (name ~ /nerdfontmono.*regular|regular.*nerdfontmono/) score = 1
            else if (name ~ /nfm.*regular|regular.*nfm/) score = 2
            else if (name ~ /mono.*regular|regular.*mono/) score = 3
            else if (name ~ /nerdfontmono|nfm/) score = 4
            else if (name ~ /mono/) score = 5
            if (score < best) {
                best = score
                selected = $0
            }
        }
        END {
            if (selected != "") print selected
        }
    '
}

termh_install_nerd_font() {
    local family="$1" ref label url archive font_tmp entry size status
    case "$family" in ""|*[!A-Za-z0-9._+-]*) printf 'Invalid Nerd Fonts family ID.\n'; return 1 ;; esac
    if ! command -v tar >/dev/null 2>&1; then
        printf 'The tar utility is required. Install it with: pkg install tar -y\n'
        return 1
    fi
    ref="$(cat "$TERMH_CATALOG_DIR/nerd-ref")"
    label="$(printf '%s' "$family" | sed -E 's/([a-z])([A-Z])/\1 \2/g') Nerd Font Mono"
    archive="$(mktemp "$TERMH_CATALOG_DIR/tmp/nerd-archive.XXXXXX.tar.xz")" || return 1
    font_tmp="$(mktemp "$TERMH_CATALOG_DIR/tmp/nerd-font.XXXXXX")" || {
        rm -f "$archive"; return 1;
    }
    url="https://github.com/ryanoasis/nerd-fonts/releases/download/$ref/$family.tar.xz"
    printf '\nDownloading %s archive...\n' "$label"
    if ! termh_download_url "$url" "$archive"; then
        rm -f "$archive" "$font_tmp"
        printf 'The selected Nerd Font archive could not be downloaded.\n'
        return 1
    fi
    size="$(wc -c < "$archive" | tr -d '[:space:]')"
    if [ "$size" -gt 67108864 ]; then
        rm -f "$archive" "$font_tmp"
        printf 'The font archive is unexpectedly large. Installation was cancelled.\n'
        return 1
    fi
    # Choose only files whose names identify the Nerd Font Mono variant.
    # This prevents accidentally installing a proportional/wide-glyph variant.
    entry="$(termh_select_nerd_font_entry "$archive")"
    if [ -z "$entry" ]; then
        rm -f "$archive" "$font_tmp"
        printf '%s\n' 'No usable TTF/OTF font file was found inside this family archive.'
        return 1
    fi
    printf 'Extracting Mono Regular font...\n'
    if ! tar -xJOf "$archive" "$entry" > "$font_tmp"; then
        rm -f "$archive" "$font_tmp"
        printf 'Could not extract the selected font.\n'
        return 1
    fi
    rm -f "$archive"
    if termh_commit_font_file "$font_tmp" "$label" "Nerd Fonts"; then status=0; else status=$?; fi
    rm -f "$font_tmp"
    return "$status"
}

termh_install_google_font() {
    local slug="$1" folder meta filename label url candidate found=0
    case "$slug" in ""|*[!a-z0-9]*) printf 'Invalid Google Fonts family ID.\n'; return 1 ;; esac
    meta="$TERMH_CATALOG_DIR/tmp/google-meta.pb"
    for candidate in ofl apache ufl; do
        url="https://raw.githubusercontent.com/google/fonts/main/$candidate/$slug/METADATA.pb"
        if termh_download_url "$url" "$meta"; then
            folder="$candidate"
            found=1
            break
        fi
    done
    if [ "$found" -ne 1 ]; then
        printf 'Could not find this family in the official Google Fonts source directories.\n'
        return 1
    fi
    if ! grep -Eq '^category: "MONOSPACE"$' "$meta"; then
        printf 'This family is not MONOSPACE and cannot be safely used as a terminal font.\n'
        return 1
    fi
    filename="$(awk -F '"' '
        /^[[:space:]]*fonts[[:space:]]*\{/ {
            in_font=1
            style=""
            weight=""
            file=""
            next
        }
        in_font {
            if (/style: "normal"/) style=1
            if (/weight: 400/) weight=1
            if (/filename: "/) file=$2
            if (/^[[:space:]]*}/) {
                if (style && weight && file != "") {
                    print file
                    exit
                }
                in_font=0
            }
        }
    ' "$meta")"
    if [ -z "$filename" ]; then
        filename="$(sed -n 's/^[[:space:]]*filename: "\([^"]*\)".*/\1/p' "$meta" | head -n 1)"
    fi
    if [ -z "$filename" ]; then
        printf 'No downloadable TTF was declared for this family.\n'
        return 1
    fi
    label="$(sed -n 's/^name: "\([^"]*\)".*/\1/p' "$meta" | head -n 1)"
    [ -n "$label" ] || label="$slug"
    filename="$(printf '%s' "$filename" | jq -sRr '@uri')"
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/$filename"
    if termh_install_font_url "$url" "$label" "Google Fonts"; then
        return 0
    fi

    # Google stores manually hinted static files in a subdirectory for some families.
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/static/$filename"
    termh_install_font_url "$url" "$label" "Google Fonts"
}

termh_catalog_build_fonts() {
    local provider="$1" out="$2"
    : > "$out"
    case "$provider" in
        nerd)
            termh_ensure_nerd_catalog || return 1
            cp "$TERMH_CATALOG_DIR/nerd-fonts.tsv" "$out"
            ;;
        google)
            termh_ensure_google_catalog || return 1
            cp "$TERMH_CATALOG_DIR/google-families.tsv" "$out"
            ;;
        *) return 1 ;;
    esac
    [ -s "$out" ]
}

termh_browse_file() {
    local title="$1" source_file="$2" provider="$3"
    local result_file="$TERMH_CATALOG_DIR/tmp/results.$$"
    local query="" page=1 total start end command row selected item_id
    local pages page_start page_end
    while :; do
        if [ -n "$query" ]; then
            grep -iF -- "$query" "$source_file" > "$result_file" || :
        else
            cp "$source_file" "$result_file"
        fi
        total="$(wc -l < "$result_file" | tr -d '[:space:]')"
        [ -n "$total" ] || total=0
        if [ "$total" -eq 0 ]; then
            printf '\nNo matching entries found.\n'
        else
            pages=$(( (total + TERMH_PAGE_SIZE - 1) / TERMH_PAGE_SIZE ))
            page_start=$(( (page - 1) * TERMH_PAGE_SIZE + 1 ))
            page_end=$(( page_start + TERMH_PAGE_SIZE - 1 ))
            [ "$page_end" -gt "$total" ] && page_end="$total"
            printf '\n===== %s =====\n' "$title"
            printf 'Page %s/%s | Entries %s-%s of %s | 50 per page\n' "$page" "$pages" "$page_start" "$page_end" "$total"
            awk -F '\t' -v s="$page_start" -v e="$page_end" \
                'NR >= s && NR <= e {printf " [%2d] %s\n", NR-s+1, $2}' "$result_file"
            printf '%s\n' '----------------------------------------'
        fi
        printf '[number] Select  [n] Next  [p] Previous  [s] Search  [b] Back\n'
        read -r -p 'Catalog > ' command || break
        case "$command" in
            b|B|q|Q|0) break ;;
            n|N)
                if [ "$((page * TERMH_PAGE_SIZE))" -lt "$total" ]; then
                    page=$((page + 1))
                fi
                ;;
            p|P)
                if [ "$page" -gt 1 ]; then
                    page=$((page - 1))
                fi
                ;;
            s|S)
                read -r -p 'Search by name: ' query || query=""
                query="$(clean_name "$query")"
                page=1
                ;;
            *)
                case "$command" in
                    [1-9]|[1-4][0-9]|50) ;;
                    *) printf 'Enter a page number from 1 to 50.\n'; continue ;;
                esac
                selected=$(( (page - 1) * TERMH_PAGE_SIZE + command ))
                if [ "$selected" -gt "$total" ]; then
                    printf 'That number is not on this page.\n'
                    continue
                fi
                row="$(awk -v n="$selected" 'NR == n { print; exit }' "$result_file")"
                item_id="$(printf '%s' "$row" | cut -f1)"
                case "$provider" in
                    nerd) termh_install_nerd_font "$item_id" ;;
                    google) termh_install_google_font "$item_id" ;;
                esac
                pause
                break
                ;;
        esac
    done
    rm -f "$result_file"
}

termh_fonts_menu() {
    local choice list="$TERMH_CATALOG_DIR/tmp/font-list.tsv" total
    termh_catalog_tools || return 0
    while :; do
        printf '\n========== FONT CATALOGS ==========\n'
        printf ' [1] Nerd Fonts Mono families (live release catalog)\n'
        printf ' [2] Google Fonts families (2,000+ current families)\n'
        printf ' [3] Refresh catalogs\n'
        printf ' [0] Back\n'
        read -r -p 'Fonts > ' choice || break
        case "$choice" in
            1)
                if termh_catalog_build_fonts nerd "$list"; then
                    total="$(wc -l < "$list" | tr -d '[:space:]')"
                    termh_browse_file "Nerd Fonts Mono families ($total)" "$list" nerd
                else
                    printf 'Could not build the Nerd Fonts catalog.\n'
                    pause
                fi
                ;;
            2)
                if ! termh_catalog_require_jq; then
                    pause
                    continue
                fi
                if termh_catalog_build_fonts google "$list"; then
                    total="$(wc -l < "$list" | tr -d '[:space:]')"
                    termh_browse_file "Google Fonts families ($total)" "$list" google
                else
                    printf 'Could not build the Google Fonts catalog.\n'
                    pause
                fi
                ;;
            3) termh_refresh_catalogs ;;
            0) break ;;
            *) printf 'Invalid selection.\n' ;;
        esac
    done
}
 | head -n 1)"
    if [ -z "$entry" ]; then
        entry="$(tar -tJf "$archive" 2>/dev/null | grep -Ei '(^|/)[^/]*NFM[-_]?Regular\.(ttf|otf)
    printf 'Extracting Mono Regular font...\n'
    if ! tar -xJOf "$archive" "$entry" > "$font_tmp"; then
        rm -f "$archive" "$font_tmp"
        printf 'Could not extract the selected font.\n'
        return 1
    fi
    rm -f "$archive"
    if termh_commit_font_file "$font_tmp" "$label" "Nerd Fonts"; then status=0; else status=$?; fi
    rm -f "$font_tmp"
    return "$status"
}

termh_install_google_font() {
    local slug="$1" folder meta filename label url candidate found=0
    case "$slug" in ""|*[!a-z0-9]*) printf 'Invalid Google Fonts family ID.\n'; return 1 ;; esac
    meta="$TERMH_CATALOG_DIR/tmp/google-meta.pb"
    for candidate in ofl apache ufl; do
        url="https://raw.githubusercontent.com/google/fonts/main/$candidate/$slug/METADATA.pb"
        if termh_download_url "$url" "$meta"; then
            folder="$candidate"
            found=1
            break
        fi
    done
    if [ "$found" -ne 1 ]; then
        printf 'Could not find this family in the official Google Fonts source directories.\n'
        return 1
    fi
    if ! grep -Eq '^category: "MONOSPACE"$' "$meta"; then
        printf 'This family is not MONOSPACE and cannot be safely used as a terminal font.\n'
        return 1
    fi
    filename="$(awk -F '"' '
        /^fonts \{/ { inside=1; style=""; weight="" }
        inside && /style: "normal"/ { style="normal" }
        inside && /weight: 400/ { weight="400" }
        inside && /filename: "/ && style=="normal" && weight=="400" { print $2; exit }
    ' "$meta")"
    if [ -z "$filename" ]; then
        filename="$(sed -n 's/^[[:space:]]*filename: "\([^"]*\)".*/\1/p' "$meta" | head -n 1)"
    fi
    if [ -z "$filename" ]; then
        printf 'No downloadable TTF was declared for this family.\n'
        return 1
    fi
    label="$(sed -n 's/^name: "\([^"]*\)".*/\1/p' "$meta" | head -n 1)"
    [ -n "$label" ] || label="$slug"
    filename="$(printf '%s' "$filename" | sed 's/ /%20/g; s/\[/%5B/g; s/\]/%5D/g')"
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/$filename"
    if termh_install_font_url "$url" "$label" "Google Fonts"; then
        return 0
    fi

    # Google stores manually hinted static files in a subdirectory for some families.
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/static/$filename"
    termh_install_font_url "$url" "$label" "Google Fonts"
}

termh_catalog_build_fonts() {
    local provider="$1" out="$2"
    : > "$out"
    case "$provider" in
        nerd)
            termh_ensure_nerd_catalog || return 1
            cp "$TERMH_CATALOG_DIR/nerd-fonts.tsv" "$out"
            ;;
        google)
            termh_ensure_google_catalog || return 1
            cp "$TERMH_CATALOG_DIR/google-families.tsv" "$out"
            ;;
        *) return 1 ;;
    esac
    [ -s "$out" ]
}

termh_browse_file() {
    local title="$1" source_file="$2" provider="$3"
    local result_file="$TERMH_CATALOG_DIR/tmp/results.$$"
    local query="" page=1 total start end command row selected item_id
    local pages page_start page_end
    while :; do
        if [ -n "$query" ]; then
            grep -iF -- "$query" "$source_file" > "$result_file" || :
        else
            cp "$source_file" "$result_file"
        fi
        total="$(wc -l < "$result_file" | tr -d '[:space:]')"
        [ -n "$total" ] || total=0
        if [ "$total" -eq 0 ]; then
            printf '\nNo matching entries found.\n'
        else
            pages=$(( (total + TERMH_PAGE_SIZE - 1) / TERMH_PAGE_SIZE ))
            page_start=$(( (page - 1) * TERMH_PAGE_SIZE + 1 ))
            page_end=$(( page_start + TERMH_PAGE_SIZE - 1 ))
            [ "$page_end" -gt "$total" ] && page_end="$total"
            printf '\n===== %s =====\n' "$title"
            printf 'Page %s/%s | Entries %s-%s of %s | 50 per page\n' "$page" "$pages" "$page_start" "$page_end" "$total"
            awk -F '\t' -v s="$page_start" -v e="$page_end" \
                'NR >= s && NR <= e {printf " [%2d] %s\n", NR-s+1, $2}' "$result_file"
            printf '%s\n' '----------------------------------------'
        fi
        printf '[number] Select  [n] Next  [p] Previous  [s] Search  [b] Back\n'
        read -r -p 'Catalog > ' command || break
        case "$command" in
            b|B|q|Q|0) break ;;
            n|N)
                if [ "$((page * TERMH_PAGE_SIZE))" -lt "$total" ]; then
                    page=$((page + 1))
                fi
                ;;
            p|P)
                if [ "$page" -gt 1 ]; then
                    page=$((page - 1))
                fi
                ;;
            s|S)
                read -r -p 'Search by name: ' query || query=""
                query="$(clean_name "$query")"
                page=1
                ;;
            *)
                case "$command" in *[!0-9]*|'') printf 'Invalid selection.\n'; continue ;; esac
                selected=$(( (page - 1) * TERMH_PAGE_SIZE + command ))
                if [ "$command" -lt 1 ] || [ "$command" -gt "$TERMH_PAGE_SIZE" ] || [ "$selected" -gt "$total" ]; then
                    printf 'That number is not on this page.\n'
                    continue
                fi
                row="$(awk -v n="$selected" 'NR == n { print; exit }' "$result_file")"
                item_id="$(printf '%s' "$row" | cut -f1)"
                case "$provider" in
                    nerd) termh_install_nerd_font "$item_id" ;;
                    google) termh_install_google_font "$item_id" ;;
                esac
                pause
                break
                ;;
        esac
    done
    rm -f "$result_file"
}

termh_fonts_menu() {
    local choice list="$TERMH_CATALOG_DIR/tmp/font-list.tsv" total
    termh_catalog_tools || return 0
    while :; do
        printf '\n========== FONT CATALOGS ==========\n'
        printf ' [1] Nerd Fonts Mono families (live release catalog)\n'
        printf ' [2] Google Fonts families (2,000+ current families)\n'
        printf ' [3] Refresh catalogs\n'
        printf ' [0] Back\n'
        read -r -p 'Fonts > ' choice || break
        case "$choice" in
            1)
                if termh_catalog_build_fonts nerd "$list"; then
                    total="$(wc -l < "$list" | tr -d '[:space:]')"
                    termh_browse_file "Nerd Fonts Mono families ($total)" "$list" nerd
                else
                    printf 'Could not build the Nerd Fonts catalog.\n'
                    pause
                fi
                ;;
            2)
                if ! termh_catalog_require_jq; then
                    pause
                    continue
                fi
                if termh_catalog_build_fonts google "$list"; then
                    total="$(wc -l < "$list" | tr -d '[:space:]')"
                    termh_browse_file "Google Fonts families ($total)" "$list" google
                else
                    printf 'Could not build the Google Fonts catalog.\n'
                    pause
                fi
                ;;
            3) termh_refresh_catalogs ;;
            0) break ;;
            *) printf 'Invalid selection.\n' ;;
        esac
    done
}
 | head -n 1)"
    fi
    if [ -z "$entry" ]; then
        entry="$(tar -tJf "$archive" 2>/dev/null | grep -Ei '(^|/)[^/]*NerdFontMono[^/]*Regular[^/]*\.(ttf|otf)
    printf 'Extracting Mono Regular font...\n'
    if ! tar -xJOf "$archive" "$entry" > "$font_tmp"; then
        rm -f "$archive" "$font_tmp"
        printf 'Could not extract the selected font.\n'
        return 1
    fi
    rm -f "$archive"
    if termh_commit_font_file "$font_tmp" "$label" "Nerd Fonts"; then status=0; else status=$?; fi
    rm -f "$font_tmp"
    return "$status"
}

termh_install_google_font() {
    local slug="$1" folder meta filename label url candidate found=0
    case "$slug" in ""|*[!a-z0-9]*) printf 'Invalid Google Fonts family ID.\n'; return 1 ;; esac
    meta="$TERMH_CATALOG_DIR/tmp/google-meta.pb"
    for candidate in ofl apache ufl; do
        url="https://raw.githubusercontent.com/google/fonts/main/$candidate/$slug/METADATA.pb"
        if termh_download_url "$url" "$meta"; then
            folder="$candidate"
            found=1
            break
        fi
    done
    if [ "$found" -ne 1 ]; then
        printf 'Could not find this family in the official Google Fonts source directories.\n'
        return 1
    fi
    if ! grep -Eq '^category: "MONOSPACE"$' "$meta"; then
        printf 'This family is not MONOSPACE and cannot be safely used as a terminal font.\n'
        return 1
    fi
    filename="$(awk -F '"' '
        /^fonts \{/ { inside=1; style=""; weight="" }
        inside && /style: "normal"/ { style="normal" }
        inside && /weight: 400/ { weight="400" }
        inside && /filename: "/ && style=="normal" && weight=="400" { print $2; exit }
    ' "$meta")"
    if [ -z "$filename" ]; then
        filename="$(sed -n 's/^[[:space:]]*filename: "\([^"]*\)".*/\1/p' "$meta" | head -n 1)"
    fi
    if [ -z "$filename" ]; then
        printf 'No downloadable TTF was declared for this family.\n'
        return 1
    fi
    label="$(sed -n 's/^name: "\([^"]*\)".*/\1/p' "$meta" | head -n 1)"
    [ -n "$label" ] || label="$slug"
    filename="$(printf '%s' "$filename" | sed 's/ /%20/g; s/\[/%5B/g; s/\]/%5D/g')"
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/$filename"
    if termh_install_font_url "$url" "$label" "Google Fonts"; then
        return 0
    fi

    # Google stores manually hinted static files in a subdirectory for some families.
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/static/$filename"
    termh_install_font_url "$url" "$label" "Google Fonts"
}

termh_catalog_build_fonts() {
    local provider="$1" out="$2"
    : > "$out"
    case "$provider" in
        nerd)
            termh_ensure_nerd_catalog || return 1
            cp "$TERMH_CATALOG_DIR/nerd-fonts.tsv" "$out"
            ;;
        google)
            termh_ensure_google_catalog || return 1
            cp "$TERMH_CATALOG_DIR/google-families.tsv" "$out"
            ;;
        *) return 1 ;;
    esac
    [ -s "$out" ]
}

termh_browse_file() {
    local title="$1" source_file="$2" provider="$3"
    local result_file="$TERMH_CATALOG_DIR/tmp/results.$$"
    local query="" page=1 total start end command row selected item_id
    local pages page_start page_end
    while :; do
        if [ -n "$query" ]; then
            grep -iF -- "$query" "$source_file" > "$result_file" || :
        else
            cp "$source_file" "$result_file"
        fi
        total="$(wc -l < "$result_file" | tr -d '[:space:]')"
        [ -n "$total" ] || total=0
        if [ "$total" -eq 0 ]; then
            printf '\nNo matching entries found.\n'
        else
            pages=$(( (total + TERMH_PAGE_SIZE - 1) / TERMH_PAGE_SIZE ))
            page_start=$(( (page - 1) * TERMH_PAGE_SIZE + 1 ))
            page_end=$(( page_start + TERMH_PAGE_SIZE - 1 ))
            [ "$page_end" -gt "$total" ] && page_end="$total"
            printf '\n===== %s =====\n' "$title"
            printf 'Page %s/%s | Entries %s-%s of %s | 50 per page\n' "$page" "$pages" "$page_start" "$page_end" "$total"
            awk -F '\t' -v s="$page_start" -v e="$page_end" \
                'NR >= s && NR <= e {printf " [%2d] %s\n", NR-s+1, $2}' "$result_file"
            printf '%s\n' '----------------------------------------'
        fi
        printf '[number] Select  [n] Next  [p] Previous  [s] Search  [b] Back\n'
        read -r -p 'Catalog > ' command || break
        case "$command" in
            b|B|q|Q|0) break ;;
            n|N)
                if [ "$((page * TERMH_PAGE_SIZE))" -lt "$total" ]; then
                    page=$((page + 1))
                fi
                ;;
            p|P)
                if [ "$page" -gt 1 ]; then
                    page=$((page - 1))
                fi
                ;;
            s|S)
                read -r -p 'Search by name: ' query || query=""
                query="$(clean_name "$query")"
                page=1
                ;;
            *)
                case "$command" in *[!0-9]*|'') printf 'Invalid selection.\n'; continue ;; esac
                selected=$(( (page - 1) * TERMH_PAGE_SIZE + command ))
                if [ "$command" -lt 1 ] || [ "$command" -gt "$TERMH_PAGE_SIZE" ] || [ "$selected" -gt "$total" ]; then
                    printf 'That number is not on this page.\n'
                    continue
                fi
                row="$(awk -v n="$selected" 'NR == n { print; exit }' "$result_file")"
                item_id="$(printf '%s' "$row" | cut -f1)"
                case "$provider" in
                    nerd) termh_install_nerd_font "$item_id" ;;
                    google) termh_install_google_font "$item_id" ;;
                esac
                pause
                break
                ;;
        esac
    done
    rm -f "$result_file"
}

termh_fonts_menu() {
    local choice list="$TERMH_CATALOG_DIR/tmp/font-list.tsv" total
    termh_catalog_tools || return 0
    while :; do
        printf '\n========== FONT CATALOGS ==========\n'
        printf ' [1] Nerd Fonts Mono families (live release catalog)\n'
        printf ' [2] Google Fonts families (2,000+ current families)\n'
        printf ' [3] Refresh catalogs\n'
        printf ' [0] Back\n'
        read -r -p 'Fonts > ' choice || break
        case "$choice" in
            1)
                if termh_catalog_build_fonts nerd "$list"; then
                    total="$(wc -l < "$list" | tr -d '[:space:]')"
                    termh_browse_file "Nerd Fonts Mono families ($total)" "$list" nerd
                else
                    printf 'Could not build the Nerd Fonts catalog.\n'
                    pause
                fi
                ;;
            2)
                if ! termh_catalog_require_jq; then
                    pause
                    continue
                fi
                if termh_catalog_build_fonts google "$list"; then
                    total="$(wc -l < "$list" | tr -d '[:space:]')"
                    termh_browse_file "Google Fonts families ($total)" "$list" google
                else
                    printf 'Could not build the Google Fonts catalog.\n'
                    pause
                fi
                ;;
            3) termh_refresh_catalogs ;;
            0) break ;;
            *) printf 'Invalid selection.\n' ;;
        esac
    done
}
 | head -n 1)"
    fi
    if [ -z "$entry" ]; then
        rm -f "$archive" "$font_tmp"
        printf 'No compatible Mono Regular TTF/OTF was found inside this archive.\n'
        return 1
    fi
    printf 'Extracting Mono Regular font...\n'
    if ! tar -xJOf "$archive" "$entry" > "$font_tmp"; then
        rm -f "$archive" "$font_tmp"
        printf 'Could not extract the selected font.\n'
        return 1
    fi
    rm -f "$archive"
    if termh_commit_font_file "$font_tmp" "$label" "Nerd Fonts"; then status=0; else status=$?; fi
    rm -f "$font_tmp"
    return "$status"
}

termh_install_google_font() {
    local slug="$1" folder meta filename label url candidate found=0
    case "$slug" in ""|*[!a-z0-9]*) printf 'Invalid Google Fonts family ID.\n'; return 1 ;; esac
    meta="$TERMH_CATALOG_DIR/tmp/google-meta.pb"
    for candidate in ofl apache ufl; do
        url="https://raw.githubusercontent.com/google/fonts/main/$candidate/$slug/METADATA.pb"
        if termh_download_url "$url" "$meta"; then
            folder="$candidate"
            found=1
            break
        fi
    done
    if [ "$found" -ne 1 ]; then
        printf 'Could not find this family in the official Google Fonts source directories.\n'
        return 1
    fi
    if ! grep -Eq '^category: "MONOSPACE"$' "$meta"; then
        printf 'This family is not MONOSPACE and cannot be safely used as a terminal font.\n'
        return 1
    fi
    filename="$(awk -F '"' '
        /^fonts \{/ { inside=1; style=""; weight="" }
        inside && /style: "normal"/ { style="normal" }
        inside && /weight: 400/ { weight="400" }
        inside && /filename: "/ && style=="normal" && weight=="400" { print $2; exit }
    ' "$meta")"
    if [ -z "$filename" ]; then
        filename="$(sed -n 's/^[[:space:]]*filename: "\([^"]*\)".*/\1/p' "$meta" | head -n 1)"
    fi
    if [ -z "$filename" ]; then
        printf 'No downloadable TTF was declared for this family.\n'
        return 1
    fi
    label="$(sed -n 's/^name: "\([^"]*\)".*/\1/p' "$meta" | head -n 1)"
    [ -n "$label" ] || label="$slug"
    filename="$(printf '%s' "$filename" | sed 's/ /%20/g; s/\[/%5B/g; s/\]/%5D/g')"
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/$filename"
    if termh_install_font_url "$url" "$label" "Google Fonts"; then
        return 0
    fi

    # Google stores manually hinted static files in a subdirectory for some families.
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/static/$filename"
    termh_install_font_url "$url" "$label" "Google Fonts"
}

termh_catalog_build_fonts() {
    local provider="$1" out="$2"
    : > "$out"
    case "$provider" in
        nerd)
            termh_ensure_nerd_catalog || return 1
            cp "$TERMH_CATALOG_DIR/nerd-fonts.tsv" "$out"
            ;;
        google)
            termh_ensure_google_catalog || return 1
            cp "$TERMH_CATALOG_DIR/google-families.tsv" "$out"
            ;;
        *) return 1 ;;
    esac
    [ -s "$out" ]
}

termh_browse_file() {
    local title="$1" source_file="$2" provider="$3"
    local result_file="$TERMH_CATALOG_DIR/tmp/results.$$"
    local query="" page=1 total start end command row selected item_id
    local pages page_start page_end
    while :; do
        if [ -n "$query" ]; then
            grep -iF -- "$query" "$source_file" > "$result_file" || :
        else
            cp "$source_file" "$result_file"
        fi
        total="$(wc -l < "$result_file" | tr -d '[:space:]')"
        [ -n "$total" ] || total=0
        if [ "$total" -eq 0 ]; then
            printf '\nNo matching entries found.\n'
        else
            pages=$(( (total + TERMH_PAGE_SIZE - 1) / TERMH_PAGE_SIZE ))
            page_start=$(( (page - 1) * TERMH_PAGE_SIZE + 1 ))
            page_end=$(( page_start + TERMH_PAGE_SIZE - 1 ))
            [ "$page_end" -gt "$total" ] && page_end="$total"
            printf '\n===== %s =====\n' "$title"
            printf 'Page %s/%s | Entries %s-%s of %s | 50 per page\n' "$page" "$pages" "$page_start" "$page_end" "$total"
            awk -F '\t' -v s="$page_start" -v e="$page_end" \
                'NR >= s && NR <= e {printf " [%2d] %s\n", NR-s+1, $2}' "$result_file"
            printf '%s\n' '----------------------------------------'
        fi
        printf '[number] Select  [n] Next  [p] Previous  [s] Search  [b] Back\n'
        read -r -p 'Catalog > ' command || break
        case "$command" in
            b|B|q|Q|0) break ;;
            n|N)
                if [ "$((page * TERMH_PAGE_SIZE))" -lt "$total" ]; then
                    page=$((page + 1))
                fi
                ;;
            p|P)
                if [ "$page" -gt 1 ]; then
                    page=$((page - 1))
                fi
                ;;
            s|S)
                read -r -p 'Search by name: ' query || query=""
                query="$(clean_name "$query")"
                page=1
                ;;
            *)
                case "$command" in *[!0-9]*|'') printf 'Invalid selection.\n'; continue ;; esac
                selected=$(( (page - 1) * TERMH_PAGE_SIZE + command ))
                if [ "$command" -lt 1 ] || [ "$command" -gt "$TERMH_PAGE_SIZE" ] || [ "$selected" -gt "$total" ]; then
                    printf 'That number is not on this page.\n'
                    continue
                fi
                row="$(awk -v n="$selected" 'NR == n { print; exit }' "$result_file")"
                item_id="$(printf '%s' "$row" | cut -f1)"
                case "$provider" in
                    nerd) termh_install_nerd_font "$item_id" ;;
                    google) termh_install_google_font "$item_id" ;;
                esac
                pause
                break
                ;;
        esac
    done
    rm -f "$result_file"
}

termh_fonts_menu() {
    local choice list="$TERMH_CATALOG_DIR/tmp/font-list.tsv" total
    termh_catalog_tools || return 0
    while :; do
        printf '\n========== FONT CATALOGS ==========\n'
        printf ' [1] Nerd Fonts Mono families (live release catalog)\n'
        printf ' [2] Google Fonts families (2,000+ current families)\n'
        printf ' [3] Refresh catalogs\n'
        printf ' [0] Back\n'
        read -r -p 'Fonts > ' choice || break
        case "$choice" in
            1)
                if termh_catalog_build_fonts nerd "$list"; then
                    total="$(wc -l < "$list" | tr -d '[:space:]')"
                    termh_browse_file "Nerd Fonts Mono families ($total)" "$list" nerd
                else
                    printf 'Could not build the Nerd Fonts catalog.\n'
                    pause
                fi
                ;;
            2)
                if ! termh_catalog_require_jq; then
                    pause
                    continue
                fi
                if termh_catalog_build_fonts google "$list"; then
                    total="$(wc -l < "$list" | tr -d '[:space:]')"
                    termh_browse_file "Google Fonts families ($total)" "$list" google
                else
                    printf 'Could not build the Google Fonts catalog.\n'
                    pause
                fi
                ;;
            3) termh_refresh_catalogs ;;
            0) break ;;
            *) printf 'Invalid selection.\n' ;;
        esac
    done
}
