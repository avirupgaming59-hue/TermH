# TermH online font catalogs.
# Download targets are built internally from the supported upstream providers.
# Each catalog page displays at most 50 entries.

TERMH_CATALOG_DIR="$HOME/.termh/catalogs"
TERMH_PAGE_SIZE=50

termh_catalog_tools() {
    if ! command -v jq >/dev/null 2>&1; then
        printf '\nThe catalog browser requires jq.\n'
        if ! command -v pkg >/dev/null 2>&1; then
            printf 'Termux package manager was not found.\n'
            return 1
        fi
        read -r -p 'Install jq now? [Y/n] ' answer || return 1
        case "$answer" in n|N|no|NO) return 1 ;; esac
        pkg install jq -y || return 1
    fi
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        printf 'Install curl or wget to download catalog entries.\n'
        return 1
    fi
    mkdir -p "$TERMH_CATALOG_DIR" "$TERMH_CATALOG_DIR/tmp"
}

termh_api_download() {
    local url="$1" output="$2"
    if command -v curl >/dev/null 2>&1; then
        curl --globoff -A 'TermH-Termux/1.3' -fL --retry 2 --connect-timeout 20 --max-time 300 --silent --show-error "$url" -o "$output"
    else
        wget -q --timeout=45 -O "$output" "$url"
    fi
}

termh_ensure_nerd_tree() {
    local release_tmp="$TERMH_CATALOG_DIR/tmp/nerd-release.html"
    local assets_tmp="$TERMH_CATALOG_DIR/tmp/nerd-assets.html"
    local names_tmp="$TERMH_CATALOG_DIR/tmp/nerd-names"
    local catalog_tmp="$TERMH_CATALOG_DIR/tmp/nerd-fonts.tsv"
    local ref_tmp="$TERMH_CATALOG_DIR/tmp/nerd-ref"
    local ref family label
    if [ -s "$TERMH_CATALOG_DIR/nerd-fonts.tsv" ] && [ -s "$TERMH_CATALOG_DIR/nerd-ref" ]; then return 0; fi
    rm -f "$TERMH_CATALOG_DIR/nerd-fonts.tsv" "$TERMH_CATALOG_DIR/nerd-ref"
    printf 'Loading the Nerd Fonts catalog from the public releases page...\n'
    if ! termh_api_download 'https://github.com/ryanoasis/nerd-fonts/releases/latest' "$release_tmp"; then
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
    if ! termh_api_download "https://github.com/ryanoasis/nerd-fonts/releases/expanded_assets/$ref" "$assets_tmp"; then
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

termh_ensure_google_tree() {
    local root_tmp="$TERMH_CATALOG_DIR/tmp/google-root.json"
    local ofl_tmp="$TERMH_CATALOG_DIR/tmp/google-ofl.json"
    local apache_tmp="$TERMH_CATALOG_DIR/tmp/google-apache.json"
    local ufl_tmp="$TERMH_CATALOG_DIR/tmp/google-ufl.json"
    local merged_tmp="$TERMH_CATALOG_DIR/tmp/google-tree.json"
    local ofl_sha apache_sha ufl_sha sha
    if [ -s "$TERMH_CATALOG_DIR/google-tree.json" ] &&
       jq -e '.ofl | type == "array"' "$TERMH_CATALOG_DIR/google-tree.json" >/dev/null 2>&1; then return 0; fi
    rm -f "$TERMH_CATALOG_DIR/google-tree.json"
    printf 'Loading the Google Fonts catalog (several MB on first use)...\n'
    if ! termh_api_download 'https://api.github.com/repos/google/fonts/contents?ref=main' "$root_tmp"; then
        printf 'Could not retrieve Google Fonts repository information.\n'; return 1
    fi
    ofl_sha="$(jq -r '.[] | select(.name == "ofl") | .sha' "$root_tmp" | head -n 1)"
    apache_sha="$(jq -r '.[] | select(.name == "apache") | .sha' "$root_tmp" | head -n 1)"
    ufl_sha="$(jq -r '.[] | select(.name == "ufl") | .sha' "$root_tmp" | head -n 1)"
    for sha in "$ofl_sha" "$apache_sha" "$ufl_sha"; do
        if ! printf '%s' "$sha" | grep -Eq '^[[:xdigit:]]{40}$'; then
            printf 'The Google Fonts catalog index could not be validated.\n'; return 1
        fi
    done
    termh_api_download "https://api.github.com/repos/google/fonts/git/trees/$ofl_sha?recursive=1" "$ofl_tmp" || return 1
    termh_api_download "https://api.github.com/repos/google/fonts/git/trees/$apache_sha?recursive=1" "$apache_tmp" || return 1
    termh_api_download "https://api.github.com/repos/google/fonts/git/trees/$ufl_sha?recursive=1" "$ufl_tmp" || return 1
    jq -e '.tree | type == "array"' "$ofl_tmp" >/dev/null 2>&1 || return 1
    jq -e '.tree | type == "array"' "$apache_tmp" >/dev/null 2>&1 || return 1
    jq -e '.tree | type == "array"' "$ufl_tmp" >/dev/null 2>&1 || return 1
    jq -n --slurpfile ofl "$ofl_tmp" --slurpfile apache "$apache_tmp" --slurpfile ufl "$ufl_tmp" \
        '{ofl:$ofl[0].tree, apache:$apache[0].tree, ufl:$ufl[0].tree}' > "$merged_tmp" || return 1
    mv "$merged_tmp" "$TERMH_CATALOG_DIR/google-tree.json"
}

termh_refresh_catalogs() {
    rm -f "$TERMH_CATALOG_DIR/nerd-tree.json" "$TERMH_CATALOG_DIR/nerd-fonts.tsv" "$TERMH_CATALOG_DIR/nerd-ref" \
        "$TERMH_CATALOG_DIR/google-tree.json" "$TERMH_CATALOG_DIR/google-tree-sha"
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
    if ! termh_api_download "$url" "$tmp"; then
        rm -f "$tmp"; printf 'Download failed. The current font was not changed.\n'; return 1
    fi
    if termh_commit_font_file "$tmp" "$label" "$provider"; then status=0; else status=$?; fi
    rm -f "$tmp"
    return "$status"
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
    if ! termh_api_download "$url" "$archive"; then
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
    entry="$(tar -tJf "$archive" 2>/dev/null | grep -E '(^|/)[^/]*NerdFontMono-Regular\.ttf$' | head -n 1)"
    if [ -z "$entry" ]; then
        rm -f "$archive" "$font_tmp"
        printf 'No Mono Regular TTF was found inside this archive.\n'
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
    local entry="$1" folder slug meta filename path label encoded url
    folder="$(printf '%s' "$entry" | cut -d: -f1)"
    slug="$(printf '%s' "$entry" | cut -d: -f2-)"
    case "$folder" in ofl|apache|ufl) ;; *) printf 'Invalid Google Fonts source.\n'; return 1 ;; esac
    case "$slug" in ""|*/*|*..*|*[!a-z0-9-]*) printf 'Invalid Google Fonts family ID.\n'; return 1 ;; esac
    meta="$TERMH_CATALOG_DIR/tmp/google-meta.pb"
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/METADATA.pb"
    if ! termh_api_download "$url" "$meta"; then printf 'Could not retrieve metadata for this family.\n'; return 1; fi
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
    if [ -z "$filename" ]; then printf 'No downloadable TTF was found for this family.\n'; return 1; fi
    path="$(jq -r --arg folder "$folder" --arg slug "$slug" --arg filename "$filename" '
        [ .[$folder][] | select(.type == "blob"
          and (.path | startswith($slug + "/"))
          and ((.path | split("/") | last) == $filename)) | .path]
        | .[0] // empty
    ' "$TERMH_CATALOG_DIR/google-tree.json")"
    if [ -z "$path" ]; then printf 'The TTF path was not found in the catalog index.\n'; return 1; fi
    label="$(sed -n 's/^name: "\([^"]*\)".*/\1/p' "$meta" | head -n 1)"
    [ -n "$label" ] || label="$slug"
    encoded="$(printf '%s' "$path" | sed 's/ /%20/g; s/\[/%5B/g; s/\]/%5D/g')"
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$encoded"
    termh_install_font_url "$url" "$label" "Google Fonts"
}

termh_catalog_build_fonts() {
    local provider="$1" out="$2"
    : > "$out"
    case "$provider" in
        nerd)
            termh_ensure_nerd_tree || return 1
            cp "$TERMH_CATALOG_DIR/nerd-fonts.tsv" "$out"
            ;;
        google)
            termh_ensure_google_tree || return 1
            {
                jq -r '.ofl[] | select(.type == "blob" and (.path | endswith("/METADATA.pb")))
                    | (.path | split("/")[0]) | ["ofl:" + ., .] | @tsv' "$TERMH_CATALOG_DIR/google-tree.json"
                jq -r '.apache[] | select(.type == "blob" and (.path | endswith("/METADATA.pb")))
                    | (.path | split("/")[0]) | ["apache:" + ., .] | @tsv' "$TERMH_CATALOG_DIR/google-tree.json"
                jq -r '.ufl[] | select(.type == "blob" and (.path | endswith("/METADATA.pb")))
                    | (.path | split("/")[0]) | ["ufl:" + ., .] | @tsv' "$TERMH_CATALOG_DIR/google-tree.json"
            } | sort -f -k2,2 > "$out"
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
