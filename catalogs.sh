# TermH remote catalog engine.
# Download targets are built internally from an allow-listed provider map.
# Catalog UI shows names only; it never accepts arbitrary download URLs.

TERMH_CATALOG_DIR="$HOME/.termh/catalogs"
TERMH_DESIGN_DIR="$HOME/.termh/designs"
TERMH_PAGE_SIZE=15

termh_catalog_tools() {
    if ! command -v jq >/dev/null 2>&1; then
        printf '\nCatalog browser-এর JSON parser (jq) ইনস্টল নেই।\n'
        if ! command -v pkg >/dev/null 2>&1; then
            printf 'Termux pkg পাওয়া যায়নি। catalog browser চালানো সম্ভব নয়।\n'
            return 1
        fi
        read -r -p 'এখন jq ইনস্টল করব? [Y/n] ' answer || return 1
        case "$answer" in n|N|no|NO) return 1 ;; esac
        pkg install jq -y || return 1
    fi
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        printf 'Download-এর জন্য curl বা wget প্রয়োজন।\n'
        return 1
    fi
    mkdir -p "$TERMH_CATALOG_DIR" "$TERMH_CATALOG_DIR/tmp" "$TERMH_DESIGN_DIR"
}

termh_api_download() {
    local url="$1" output="$2"
    if command -v curl >/dev/null 2>&1; then
        curl --globoff -A 'TermH-Termux/1.1' -fL --retry 2 --connect-timeout 20 --max-time 300 --silent --show-error "$url" -o "$output"
    else
        wget -q --timeout=45 -O "$output" "$url"
    fi
}

termh_ensure_nerd_tree() {
    local release_tmp="$TERMH_CATALOG_DIR/tmp/nerd-release.json"
    local tree_tmp="$TERMH_CATALOG_DIR/tmp/nerd-tree.json"
    local ref_tmp="$TERMH_CATALOG_DIR/tmp/nerd-ref"
    local ref
    if [ -s "$TERMH_CATALOG_DIR/nerd-tree.json" ] && [ -s "$TERMH_CATALOG_DIR/nerd-ref" ]; then return 0; fi
    printf 'Nerd Fonts catalog আনা হচ্ছে...\n'
    if ! termh_api_download 'https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest' "$release_tmp"; then
        printf 'Nerd Fonts release info পাওয়া যায়নি।\n'; return 1
    fi
    ref="$(jq -r '.tag_name // empty' "$release_tmp")"
    case "$ref" in v[0-9]*.[0-9]*.[0-9]*) ;; *) printf 'Nerd Fonts version যাচাই করা যায়নি।\n'; return 1 ;; esac
    if ! termh_api_download "https://api.github.com/repos/ryanoasis/nerd-fonts/git/trees/$ref?recursive=1" "$tree_tmp"; then
        printf 'Nerd Fonts catalog download ব্যর্থ হয়েছে।\n'; return 1
    fi
    jq -e '.tree | type == "array"' "$tree_tmp" >/dev/null 2>&1 || {
        printf 'Nerd Fonts catalog data সঠিক নয়。\n'; return 1;
    }
    mv "$tree_tmp" "$TERMH_CATALOG_DIR/nerd-tree.json"
    printf '%s\n' "$ref" > "$ref_tmp"
    mv "$ref_tmp" "$TERMH_CATALOG_DIR/nerd-ref"
}

termh_ensure_google_tree() {
    local root_tmp="$TERMH_CATALOG_DIR/tmp/google-root.json"
    local ofl_tmp="$TERMH_CATALOG_DIR/tmp/google-ofl.json"
    local apache_tmp="$TERMH_CATALOG_DIR/tmp/google-apache.json"
    local ufl_tmp="$TERMH_CATALOG_DIR/tmp/google-ufl.json"
    local merged_tmp="$TERMH_CATALOG_DIR/tmp/google-tree.json"
    local ofl_sha apache_sha ufl_sha
    if [ -s "$TERMH_CATALOG_DIR/google-tree.json" ] &&
       jq -e '.ofl | type == "array"' "$TERMH_CATALOG_DIR/google-tree.json" >/dev/null 2>&1; then
        return 0
    fi
    rm -f "$TERMH_CATALOG_DIR/google-tree.json"
    printf 'Google Fonts catalog আনা হচ্ছে (প্রথমবার কয়েক MB)...\n'
    if ! termh_api_download 'https://api.github.com/repos/google/fonts/contents?ref=main' "$root_tmp"; then
        printf 'Google Fonts repository info পাওয়া যায়নি।\n'; return 1
    fi
    ofl_sha="$(jq -r '.[] | select(.name == "ofl") | .sha' "$root_tmp" | head -n 1)"
    apache_sha="$(jq -r '.[] | select(.name == "apache") | .sha' "$root_tmp" | head -n 1)"
    ufl_sha="$(jq -r '.[] | select(.name == "ufl") | .sha' "$root_tmp" | head -n 1)"
    for sha in "$ofl_sha" "$apache_sha" "$ufl_sha"; do
        if ! printf '%s' "$sha" | grep -Eq '^[[:xdigit:]]{40}$'; then
            printf 'Google Fonts catalog root যাচাই করা যায়নি।\n'
            return 1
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

termh_ensure_design_catalogs() {
    local xero="$TERMH_CATALOG_DIR/design-xero.json"
    local phracker="$TERMH_CATALOG_DIR/design-phracker.json"
    local phm="$TERMH_CATALOG_DIR/design-phm.json"
    local tmp="$TERMH_CATALOG_DIR/tmp/design.json"
    if [ -s "$xero" ] && [ -s "$phracker" ] && [ -s "$phm" ]; then return 0; fi
    printf 'Banner design catalog আনা হচ্ছে...\n'
    if ! termh_api_download 'https://api.github.com/repos/xero/figlet-fonts/contents?ref=main' "$tmp"; then
        printf 'Xero design catalog পাওয়া যায়নি।\n'; return 1
    fi
    jq -e 'type == "array"' "$tmp" >/dev/null 2>&1 || return 1
    mv "$tmp" "$xero"
    if ! termh_api_download 'https://api.github.com/repos/phracker/figlet-fonts/contents?ref=master' "$tmp"; then
        printf 'Phracker design catalog পাওয়া যায়নি।\n'; return 1
    fi
    jq -e 'type == "array"' "$tmp" >/dev/null 2>&1 || return 1
    mv "$tmp" "$phracker"
    if ! termh_api_download 'https://api.github.com/repos/PhMajerus/FIGfonts/contents/fonts?ref=main' "$tmp"; then
        printf 'PhMajerus design catalog পাওয়া যায়নি।\n'; return 1
    fi
    jq -e 'type == "array"' "$tmp" >/dev/null 2>&1 || return 1
    mv "$tmp" "$phm"
}

termh_refresh_catalogs() {
    rm -f "$TERMH_CATALOG_DIR/nerd-tree.json" "$TERMH_CATALOG_DIR/nerd-ref" \
        "$TERMH_CATALOG_DIR/google-tree.json" "$TERMH_CATALOG_DIR/google-tree-sha" \
        "$TERMH_CATALOG_DIR"/design-*.json
    printf 'Catalog cache মুছে ফেলা হয়েছে। পরেরবার Fonts/Designs খুললে নতুন তালিকা নামবে।\n'
}

termh_font_magic_ok() {
    local file="$1" magic
    [ -s "$file" ] || return 1
    magic="$(od -An -N4 -tx1 "$file" 2>/dev/null | tr -d ' \n')"
    case "$magic" in 00010000|4f54544f|74727565) return 0 ;; *) return 1 ;; esac
}

termh_install_font_url() {
    local url="$1" label="$2" provider="$3"
    local tmp target backup
    tmp="$(mktemp "$TERMH_CATALOG_DIR/tmp/font.XXXXXX")" || return 1
    target="$HOME/.termux/font.ttf"
    backup="$HOME/.termh/backups/font.ttf.original"
    printf '\n%s ডাউনলোড হচ্ছে...\n' "$label"
    if ! termh_api_download "$url" "$tmp"; then
        rm -f "$tmp"; printf 'ডাউনলোড ব্যর্থ; আগের font অপরিবর্তিত আছে।\n'; return 1
    fi
    if ! termh_font_magic_ok "$tmp"; then
        rm -f "$tmp"; printf 'ফাইলটি বৈধ TTF/OTF নয়; ইনস্টল বাতিল।\n'; return 1
    fi
    mkdir -p "$HOME/.termux" "$HOME/.termh/backups" "$CONFIG_DIR"
    if [ -f "$target" ] && [ ! -f "$backup" ]; then
        if ! cp -p "$target" "$backup"; then
            rm -f "$tmp"; printf 'আগের font backup করা যায়নি; ইনস্টল বাতিল।\n'; return 1
        fi
    fi
    if ! cp "$tmp" "$target.new" || ! mv "$target.new" "$target"; then
        rm -f "$tmp" "$target.new"; printf 'নতুন font বসানো যায়নি।\n'; return 1
    fi
    rm -f "$tmp"
    printf '%s\n' "$label" > "$CONFIG_DIR/font-name"
    printf '%s\n' "$provider" > "$CONFIG_DIR/font-provider"
    printf '\n%s font সফলভাবে সেট হয়েছে।\n' "$label"
    printf 'পরিবর্তন দেখতে Termux অ্যাপ সম্পূর্ণ বন্ধ করে আবার খুলুন।\n'
}

termh_install_nerd_font() {
    local family="$1" ref path label url
    ref="$(cat "$TERMH_CATALOG_DIR/nerd-ref")"
    path="$(jq -r --arg family "$family" '
        [.tree[] | select(.type == "blob"
          and (.path | startswith("patched-fonts/" + $family + "/"))
          and (.path | endswith("NerdFontMono-Regular.ttf"))) | .path]
        | .[0] // empty
    ' "$TERMH_CATALOG_DIR/nerd-tree.json")"
    if [ -z "$path" ]; then printf 'এই family-এর Mono Regular TTF পাওয়া যায়নি।\n'; return 1; fi
    label="$(printf '%s' "$family" | sed -E 's/([a-z])([A-Z])/\1 \2/g') Nerd Font Mono"
    url="https://raw.githubusercontent.com/ryanoasis/nerd-fonts/$ref/$path"
    termh_install_font_url "$url" "$label" "Nerd Fonts"
}

termh_install_google_font() {
    local entry="$1" folder slug meta filename path label encoded url
    folder="$(printf '%s' "$entry" | cut -d: -f1)"
    slug="$(printf '%s' "$entry" | cut -d: -f2-)"
    case "$folder" in ofl|apache|ufl) ;; *) printf 'Google Fonts source বৈধ নয়।\n'; return 1 ;; esac
    case "$slug" in ""|*/*|*..*|*[!a-z0-9-]*) printf 'Google Fonts family ID বৈধ নয়।\n'; return 1 ;; esac
    meta="$TERMH_CATALOG_DIR/tmp/google-meta.pb"
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/METADATA.pb"
    if ! termh_api_download "$url" "$meta"; then printf 'এই Google Fonts family metadata পাওয়া যায়নি।\n'; return 1; fi
    if ! grep -Eq '^category: "MONOSPACE"$' "$meta"; then
        printf 'এই font MONOSPACE নয়। Terminal layout ঠিক রাখতে এটি ইনস্টল করা হয়নি।\n'
        printf 'শুধু Google Fonts-এর MONOSPACE category-র font TermH ইনস্টল করে।\n'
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
    if [ -z "$filename" ]; then printf 'এই family-তে downloadable TTF পাওয়া যায়নি।\n'; return 1; fi
    path="$(jq -r --arg folder "$folder" --arg slug "$slug" --arg filename "$filename" '
        [ .[$folder][] | select(.type == "blob"
          and (.path | startswith($slug + "/"))
          and ((.path | split("/") | last) == $filename)) | .path]
        | .[0] // empty
    ' "$TERMH_CATALOG_DIR/google-tree.json")"
    if [ -z "$path" ]; then printf 'TTF file path catalog-এ পাওয়া যায়নি।\n'; return 1; fi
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
            jq -r '
                [.tree[] | select(.type == "blob"
                  and (.path | startswith("patched-fonts/"))
                  and (.path | endswith("NerdFontMono-Regular.ttf")))
                  | (.path | split("/")[1])]
                | unique | .[] | [., .] | @tsv
            ' "$TERMH_CATALOG_DIR/nerd-tree.json" > "$out"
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

termh_catalog_build_designs() {
    local out="$1"
    termh_ensure_design_catalogs || return 1
    {
        jq -r '
            .[] | select(.type == "file" and (.name | endswith(".flf"))) as $design
            | ["Neon Cyan", "Matrix Green", "Neon Magenta", "Ice Blue", "Amber Glow", "Monochrome"]
            | to_entries[] as $theme
            | ["xero:" + $design.name + "|" + (($theme.key + 1) | tostring),
               (($design.name | sub("\\.flf$"; "")) + " [Xero] — " + $theme.value)]
            | @tsv
        ' "$TERMH_CATALOG_DIR/design-xero.json"
        jq -r '
            .[] | select(.type == "file" and (.name | endswith(".flf"))) as $design
            | ["Neon Cyan", "Matrix Green", "Neon Magenta", "Ice Blue", "Amber Glow", "Monochrome"]
            | to_entries[] as $theme
            | ["phracker:" + $design.name + "|" + (($theme.key + 1) | tostring),
               (($design.name | sub("\\.flf$"; "")) + " [Phracker] — " + $theme.value)]
            | @tsv
        ' "$TERMH_CATALOG_DIR/design-phracker.json"
        jq -r '
            .[] | select(.type == "file" and (.name | endswith(".flf"))) as $design
            | ["Neon Cyan", "Matrix Green", "Neon Magenta", "Ice Blue", "Amber Glow", "Monochrome"]
            | to_entries[] as $theme
            | ["phm:" + $design.name + "|" + (($theme.key + 1) | tostring),
               (($design.name | sub("\\.flf$"; "")) + " [PhMajerus] — " + $theme.value)]
            | @tsv
        ' "$TERMH_CATALOG_DIR/design-phm.json"
    } | sort -f -k2,2 > "$out"
    [ -s "$out" ]
}

termh_browse_file() {
    local title="$1" source_file="$2" provider="$3"
    local result_file="$TERMH_CATALOG_DIR/tmp/results.$$"
    local query="" page=1 total start end command row selected item_id
    while :; do
        if [ -n "$query" ]; then grep -iF -- "$query" "$source_file" > "$result_file" || :
        else cp "$source_file" "$result_file"
        fi
        total="$(wc -l < "$result_file" | tr -d '[:space:]')"
        [ -n "$total" ] || total=0
        if [ "$total" -eq 0 ]; then
            printf '\nকোনো matching entry পাওয়া যায়নি।\n'
        else
            start=$(( (page - 1) * TERMH_PAGE_SIZE + 1 ))
            end=$(( start + TERMH_PAGE_SIZE - 1 ))
            printf '\n===== %s | Page %s | Total %s =====\n' "$title" "$page" "$total"
            awk -F '\t' -v s="$start" -v e="$end" 'NR >= s && NR <= e {printf " [%2d] %s\n", NR-s+1, $2}' "$result_file"
            printf '%s\n' '----------------------------------------'
        fi
        printf '[number] Select  [n] Next  [p] Previous  [s] Search  [b] Back\n'
        read -r -p 'Catalog > ' command || break
        case "$command" in
            b|B|q|Q|0) break ;;
            n|N) [ "$((page * TERMH_PAGE_SIZE))" -lt "$total" ] && page=$((page + 1)) ;;
            p|P) [ "$page" -gt 1 ] && page=$((page - 1)) ;;
            s|S)
                read -r -p 'নাম দিয়ে Search: ' query || query=""
                query="$(clean_name "$query")"
                page=1
                ;;
            *)
                case "$command" in *[!0-9]*|'') printf 'ভুল নির্বাচন।\n'; continue ;; esac
                selected=$(( (page - 1) * TERMH_PAGE_SIZE + command ))
                if [ "$command" -lt 1 ] || [ "$command" -gt "$TERMH_PAGE_SIZE" ] || [ "$selected" -gt "$total" ]; then
                    printf 'এই page-এ ওই নম্বরটি নেই।\n'; continue
                fi
                row="$(awk -v n="$selected" 'NR == n { print; exit }' "$result_file")"
                item_id="$(printf '%s' "$row" | cut -f1)"
                case "$provider" in
                    nerd) termh_install_nerd_font "$item_id" ;;
                    google) termh_install_google_font "$item_id" ;;
                    designs) termh_install_design "$item_id" ;;
                esac
                pause
                break
                ;;
        esac
    done
    rm -f "$result_file"
}

termh_fonts_menu() {
    local choice list="$TERMH_CATALOG_DIR/tmp/font-list.tsv"
    termh_catalog_tools || return 0
    while :; do
        printf '\n========== FONT CATALOG ==========\n'
        printf ' [1] Nerd Fonts — full patched monospace catalog\n'
        printf ' [2] Google Fonts — 2,000+ family catalog (mono-only install)\n'
        printf ' [3] Refresh online catalogs\n'
        printf ' [0] Back\n'
        read -r -p 'Fonts > ' choice || break
        case "$choice" in
            1)
                if termh_catalog_build_fonts nerd "$list"; then termh_browse_file "Nerd Fonts" "$list" nerd
                else printf 'Nerd Fonts catalog তৈরি করা যায়নি।\n'; pause
                fi
                ;;
            2)
                if termh_catalog_build_fonts google "$list"; then termh_browse_file "Google Fonts (monospace-compatible install only)" "$list" google
                else printf 'Google Fonts catalog তৈরি করা যায়নি।\n'; pause
                fi
                ;;
            3) termh_refresh_catalogs ;;
            0) break ;;
            *) printf 'ভুল নির্বাচন।\n' ;;
        esac
    done
}

termh_ensure_renderer() {
    if ! command -v awk >/dev/null 2>&1; then
        printf 'এই Termux environment-এ awk নেই; design renderer চালানো যাচ্ছে না।\n'
        return 1
    fi
    return 0
}

# Render FIGlet .flf text-font files with awk. No downloaded executable is run.
termh_render_figlet() {
    local text="$1" font="$2"
    awk -v text="$text" '
        FNR == 1 {
            sub(/\r$/, "")
            split($0, header)
            height = header[2] + 0
            comment_count = header[6] + 0
            hardblank = substr(header[1], 6, 1)
            if (height < 1 || height > 32 || comment_count < 0) {
                print "Invalid FIGlet font header" > "/dev/stderr"
                bad = 1
                exit
            }
            for (code = 32; code <= 126; code++)
                char_index[sprintf("%c", code)] = code - 31
            next
        }
        FNR <= comment_count + 1 { next }
        {
            sub(/\r$/, "")
            if (glyph_count >= 95)
                next
            if (row_index == 0 && endmark == "")
                endmark = substr($0, length($0), 1)

            line = $0
            if (length(line) > 0)
                sub(endmark "$", "", line)
            if (row_index == height - 1 && length(line) > 0 &&
                substr(line, length(line), 1) == endmark)
                sub(endmark "$", "", line)

            glyph[glyph_count + 1, row_index + 1] = line
            row_index++
            if (row_index >= height) {
                glyph_count++
                row_index = 0
            }
        }
        END {
            if (bad)
                exit 1
            if (height < 1 || glyph_count < 95) {
                print "FIGlet font does not contain the ASCII glyph set" > "/dev/stderr"
                exit 1
            }
            for (r = 1; r <= height; r++) {
                output = ""
                for (i = 1; i <= length(text); i++) {
                    ch = substr(text, i, 1)
                    index_no = char_index[ch]
                    if (index_no < 1)
                        index_no = char_index["?"]
                    row = glyph[index_no, r]
                    for (k = 1; k <= length(row); k++) {
                        cell = substr(row, k, 1)
                        if (cell == hardblank)
                            cell = " "
                        output = output cell
                    }
                    output = output " "
                }
                sub(/[ \t]+$/, "", output)
                print output
            }
        }
    ' "$font"
}

termh_install_design() {
    local id="$1" provider file url tmp target label palette encoded_file
    provider="$(printf '%s' "$id" | cut -d: -f1)"
    file="$(printf '%s' "$id" | cut -d: -f2 | cut -d'|' -f1)"
    palette="$(printf '%s' "$id" | awk -F '|' '{print $2}')"
    case "$palette" in 1|2|3|4|5|6) ;; *) printf 'Design palette ID বৈধ নয়।\n'; return 1 ;; esac
    case "$file" in
        ""|*/*|*..*|*[!A-Za-z0-9._\ -]*) printf 'Design ID বৈধ নয়।\n'; return 1 ;;
        *.flf) ;;
        *) printf 'Unsupported design file.\n'; return 1 ;;
    esac
    case "$provider" in
        xero) ;;
        phracker) ;;
        phm) ;;
        *) printf 'এই design source অনুমোদিত নয়।\n'; return 1 ;;
    esac
    if ! termh_ensure_renderer; then return 1; fi
    encoded_file="$(jq -nr --arg value "$file" '$value | @uri')"
    case "$provider" in
        xero) url="https://raw.githubusercontent.com/xero/figlet-fonts/main/$encoded_file" ;;
        phracker) url="https://raw.githubusercontent.com/phracker/figlet-fonts/master/$encoded_file" ;;
        phm) url="https://raw.githubusercontent.com/PhMajerus/FIGfonts/main/fonts/$encoded_file" ;;
    esac
    tmp="$(mktemp "$TERMH_CATALOG_DIR/tmp/design.XXXXXX")" || return 1
    printf '\nDesign "%s" download হচ্ছে...\n' "$(printf '%s' "$file" | sed 's/\.flf$//')"
    if ! termh_api_download "$url" "$tmp"; then
        rm -f "$tmp"; printf 'Design download ব্যর্থ হয়েছে। আগের design অপরিবর্তিত আছে।\n'; return 1
    fi
    if ! head -n 1 "$tmp" | grep -q '^flf2a'; then
        rm -f "$tmp"; printf 'ডাউনলোড করা ফাইলটি FIGlet font নয়।\n'; return 1
    fi
    mkdir -p "$TERMH_DESIGN_DIR" "$CONFIG_DIR"
    target="$TERMH_DESIGN_DIR/current.flf"
    if ! cp "$tmp" "$target.new" || ! mv "$target.new" "$target"; then
        rm -f "$tmp" "$target.new"; printf 'Design save করা যায়নি।\n'; return 1
    fi
    rm -f "$tmp"
    label="$(printf '%s' "$file" | sed 's/\.flf$//') [$provider]"
    printf '%s\n' "$id" > "$CONFIG_DIR/design-id"
    printf '%s\n' "$label" > "$CONFIG_DIR/design-name"
    printf '%s\n' "$palette" > "$CONFIG_DIR/style"
    printf '\nBanner design সক্রিয়: %s — %s\n' "$label" "$(style_name "$palette")"
    termh_render_banner "$(read_value "$CONFIG_DIR/name")" "$(style_code "$palette")" || :
}

termh_render_banner() {
    local name="$1" color="$2" design="$TERMH_DESIGN_DIR/current.flf"
    [ -s "$design" ] || return 1
    termh_ensure_renderer || return 1
    [ -n "$name" ] || name="Termux"
    printf '\033[38;5;%sm' "$color"
    termh_render_figlet "$name" "$design"
    local status=$?
    printf '%s\n' "$RESET"
    return "$status"
}

termh_designs_menu() {
    local list="$TERMH_CATALOG_DIR/tmp/design-list.tsv" choice
    local count_xero count_phracker count_phm count
    termh_catalog_tools || return 0
    while :; do
        count=0
        if [ -s "$TERMH_CATALOG_DIR/design-xero.json" ] &&
           [ -s "$TERMH_CATALOG_DIR/design-phracker.json" ] &&
           [ -s "$TERMH_CATALOG_DIR/design-phm.json" ]; then
            count_xero="$(jq '[.[] | select(.type=="file" and (.name|endswith(".flf")))] | length' "$TERMH_CATALOG_DIR/design-xero.json")"
            count_phracker="$(jq '[.[] | select(.type=="file" and (.name|endswith(".flf")))] | length' "$TERMH_CATALOG_DIR/design-phracker.json")"
            count_phm="$(jq '[.[] | select(.type=="file" and (.name|endswith(".flf")))] | length' "$TERMH_CATALOG_DIR/design-phm.json")"
            count=$((count_xero + count_phracker + count_phm))
        fi
        printf '\n========== BANNER DESIGNS ==========\n'
        [ "$count" -gt 0 ] && printf ' Cached design files: %s | Six colour presets per design\n' "$count"
        printf ' [1] Browse all banner designs\n'
        printf ' [2] Refresh design catalog\n'
        printf ' [0] Back\n'
        read -r -p 'Designs > ' choice || break
        case "$choice" in
            1)
                if termh_catalog_build_designs "$list"; then termh_browse_file "Banner designs" "$list" designs
                else printf 'Design catalog তৈরি করা যায়নি।\n'; pause
                fi
                ;;
            2) rm -f "$TERMH_CATALOG_DIR"/design-*.json; termh_ensure_design_catalogs || pause ;;
            0) break ;;
            *) printf 'ভুল নির্বাচন।\n' ;;
        esac
    done
}
; then
            printf 'Google Fonts catalog root যাচাই করা যায়নি।\n'
            return 1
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

termh_ensure_design_catalogs() {
    local xero="$TERMH_CATALOG_DIR/design-xero.json"
    local phracker="$TERMH_CATALOG_DIR/design-phracker.json"
    local phm="$TERMH_CATALOG_DIR/design-phm.json"
    local tmp="$TERMH_CATALOG_DIR/tmp/design.json"
    if [ -s "$xero" ] && [ -s "$phracker" ] && [ -s "$phm" ]; then return 0; fi
    printf 'Banner design catalog আনা হচ্ছে...\n'
    if ! termh_api_download 'https://api.github.com/repos/xero/figlet-fonts/contents?ref=main' "$tmp"; then
        printf 'Xero design catalog পাওয়া যায়নি।\n'; return 1
    fi
    jq -e 'type == "array"' "$tmp" >/dev/null 2>&1 || return 1
    mv "$tmp" "$xero"
    if ! termh_api_download 'https://api.github.com/repos/phracker/figlet-fonts/contents?ref=master' "$tmp"; then
        printf 'Phracker design catalog পাওয়া যায়নি।\n'; return 1
    fi
    jq -e 'type == "array"' "$tmp" >/dev/null 2>&1 || return 1
    mv "$tmp" "$phracker"
    if ! termh_api_download 'https://api.github.com/repos/PhMajerus/FIGfonts/contents/fonts?ref=main' "$tmp"; then
        printf 'PhMajerus design catalog পাওয়া যায়নি।\n'; return 1
    fi
    jq -e 'type == "array"' "$tmp" >/dev/null 2>&1 || return 1
    mv "$tmp" "$phm"
}

termh_refresh_catalogs() {
    rm -f "$TERMH_CATALOG_DIR/nerd-tree.json" "$TERMH_CATALOG_DIR/nerd-ref" \
        "$TERMH_CATALOG_DIR/google-tree.json" "$TERMH_CATALOG_DIR/google-tree-sha" \
        "$TERMH_CATALOG_DIR"/design-*.json
    printf 'Catalog cache মুছে ফেলা হয়েছে। পরেরবার Fonts/Designs খুললে নতুন তালিকা নামবে।\n'
}

termh_font_magic_ok() {
    local file="$1" magic
    [ -s "$file" ] || return 1
    magic="$(od -An -N4 -tx1 "$file" 2>/dev/null | tr -d ' \n')"
    case "$magic" in 00010000|4f54544f|74727565) return 0 ;; *) return 1 ;; esac
}

termh_install_font_url() {
    local url="$1" label="$2" provider="$3"
    local tmp target backup
    tmp="$(mktemp "$TERMH_CATALOG_DIR/tmp/font.XXXXXX")" || return 1
    target="$HOME/.termux/font.ttf"
    backup="$HOME/.termh/backups/font.ttf.original"
    printf '\n%s ডাউনলোড হচ্ছে...\n' "$label"
    if ! termh_api_download "$url" "$tmp"; then
        rm -f "$tmp"; printf 'ডাউনলোড ব্যর্থ; আগের font অপরিবর্তিত আছে।\n'; return 1
    fi
    if ! termh_font_magic_ok "$tmp"; then
        rm -f "$tmp"; printf 'ফাইলটি বৈধ TTF/OTF নয়; ইনস্টল বাতিল।\n'; return 1
    fi
    mkdir -p "$HOME/.termux" "$HOME/.termh/backups" "$CONFIG_DIR"
    if [ -f "$target" ] && [ ! -f "$backup" ]; then
        if ! cp -p "$target" "$backup"; then
            rm -f "$tmp"; printf 'আগের font backup করা যায়নি; ইনস্টল বাতিল।\n'; return 1
        fi
    fi
    if ! cp "$tmp" "$target.new" || ! mv "$target.new" "$target"; then
        rm -f "$tmp" "$target.new"; printf 'নতুন font বসানো যায়নি।\n'; return 1
    fi
    rm -f "$tmp"
    printf '%s\n' "$label" > "$CONFIG_DIR/font-name"
    printf '%s\n' "$provider" > "$CONFIG_DIR/font-provider"
    printf '\n%s font সফলভাবে সেট হয়েছে।\n' "$label"
    printf 'পরিবর্তন দেখতে Termux অ্যাপ সম্পূর্ণ বন্ধ করে আবার খুলুন।\n'
}

termh_install_nerd_font() {
    local family="$1" ref path label url
    ref="$(cat "$TERMH_CATALOG_DIR/nerd-ref")"
    path="$(jq -r --arg family "$family" '
        [.tree[] | select(.type == "blob"
          and (.path | startswith("patched-fonts/" + $family + "/"))
          and (.path | endswith("NerdFontMono-Regular.ttf"))) | .path]
        | .[0] // empty
    ' "$TERMH_CATALOG_DIR/nerd-tree.json")"
    if [ -z "$path" ]; then printf 'এই family-এর Mono Regular TTF পাওয়া যায়নি।\n'; return 1; fi
    label="$(printf '%s' "$family" | sed -E 's/([a-z])([A-Z])/\1 \2/g') Nerd Font Mono"
    url="https://raw.githubusercontent.com/ryanoasis/nerd-fonts/$ref/$path"
    termh_install_font_url "$url" "$label" "Nerd Fonts"
}

termh_install_google_font() {
    local entry="$1" folder slug meta filename path label encoded url
    folder="$(printf '%s' "$entry" | cut -d: -f1)"
    slug="$(printf '%s' "$entry" | cut -d: -f2-)"
    case "$folder" in ofl|apache|ufl) ;; *) printf 'Google Fonts source বৈধ নয়।\n'; return 1 ;; esac
    case "$slug" in ""|*/*|*..*|*[!a-z0-9-]*) printf 'Google Fonts family ID বৈধ নয়।\n'; return 1 ;; esac
    meta="$TERMH_CATALOG_DIR/tmp/google-meta.pb"
    url="https://raw.githubusercontent.com/google/fonts/main/$folder/$slug/METADATA.pb"
    if ! termh_api_download "$url" "$meta"; then printf 'এই Google Fonts family metadata পাওয়া যায়নি।\n'; return 1; fi
    if ! grep -Eq '^category: "MONOSPACE"$' "$meta"; then
        printf 'এই font MONOSPACE নয়। Terminal layout ঠিক রাখতে এটি ইনস্টল করা হয়নি।\n'
        printf 'শুধু Google Fonts-এর MONOSPACE category-র font TermH ইনস্টল করে।\n'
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
    if [ -z "$filename" ]; then printf 'এই family-তে downloadable TTF পাওয়া যায়নি।\n'; return 1; fi
    path="$(jq -r --arg folder "$folder" --arg slug "$slug" --arg filename "$filename" '
        [ .[$folder][] | select(.type == "blob"
          and (.path | startswith($slug + "/"))
          and ((.path | split("/") | last) == $filename)) | .path]
        | .[0] // empty
    ' "$TERMH_CATALOG_DIR/google-tree.json")"
    if [ -z "$path" ]; then printf 'TTF file path catalog-এ পাওয়া যায়নি।\n'; return 1; fi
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
            jq -r '
                [.tree[] | select(.type == "blob"
                  and (.path | startswith("patched-fonts/"))
                  and (.path | endswith("NerdFontMono-Regular.ttf")))
                  | (.path | split("/")[1])]
                | unique | .[] | [., .] | @tsv
            ' "$TERMH_CATALOG_DIR/nerd-tree.json" > "$out"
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

termh_catalog_build_designs() {
    local out="$1"
    termh_ensure_design_catalogs || return 1
    {
        jq -r '
            .[] | select(.type == "file" and (.name | endswith(".flf"))) as $design
            | ["Neon Cyan", "Matrix Green", "Neon Magenta", "Ice Blue", "Amber Glow", "Monochrome"]
            | to_entries[] as $theme
            | ["xero:" + $design.name + "|" + (($theme.key + 1) | tostring),
               (($design.name | sub("\\.flf$"; "")) + " [Xero] — " + $theme.value)]
            | @tsv
        ' "$TERMH_CATALOG_DIR/design-xero.json"
        jq -r '
            .[] | select(.type == "file" and (.name | endswith(".flf"))) as $design
            | ["Neon Cyan", "Matrix Green", "Neon Magenta", "Ice Blue", "Amber Glow", "Monochrome"]
            | to_entries[] as $theme
            | ["phracker:" + $design.name + "|" + (($theme.key + 1) | tostring),
               (($design.name | sub("\\.flf$"; "")) + " [Phracker] — " + $theme.value)]
            | @tsv
        ' "$TERMH_CATALOG_DIR/design-phracker.json"
        jq -r '
            .[] | select(.type == "file" and (.name | endswith(".flf"))) as $design
            | ["Neon Cyan", "Matrix Green", "Neon Magenta", "Ice Blue", "Amber Glow", "Monochrome"]
            | to_entries[] as $theme
            | ["phm:" + $design.name + "|" + (($theme.key + 1) | tostring),
               (($design.name | sub("\\.flf$"; "")) + " [PhMajerus] — " + $theme.value)]
            | @tsv
        ' "$TERMH_CATALOG_DIR/design-phm.json"
    } | sort -f -k2,2 > "$out"
    [ -s "$out" ]
}

termh_browse_file() {
    local title="$1" source_file="$2" provider="$3"
    local result_file="$TERMH_CATALOG_DIR/tmp/results.$$"
    local query="" page=1 total start end command row selected item_id
    while :; do
        if [ -n "$query" ]; then grep -iF -- "$query" "$source_file" > "$result_file" || :
        else cp "$source_file" "$result_file"
        fi
        total="$(wc -l < "$result_file" | tr -d '[:space:]')"
        [ -n "$total" ] || total=0
        if [ "$total" -eq 0 ]; then
            printf '\nকোনো matching entry পাওয়া যায়নি।\n'
        else
            start=$(( (page - 1) * TERMH_PAGE_SIZE + 1 ))
            end=$(( start + TERMH_PAGE_SIZE - 1 ))
            printf '\n===== %s | Page %s | Total %s =====\n' "$title" "$page" "$total"
            awk -F '\t' -v s="$start" -v e="$end" 'NR >= s && NR <= e {printf " [%2d] %s\n", NR-s+1, $2}' "$result_file"
            printf '%s\n' '----------------------------------------'
        fi
        printf '[number] Select  [n] Next  [p] Previous  [s] Search  [b] Back\n'
        read -r -p 'Catalog > ' command || break
        case "$command" in
            b|B|q|Q|0) break ;;
            n|N) [ "$((page * TERMH_PAGE_SIZE))" -lt "$total" ] && page=$((page + 1)) ;;
            p|P) [ "$page" -gt 1 ] && page=$((page - 1)) ;;
            s|S)
                read -r -p 'নাম দিয়ে Search: ' query || query=""
                query="$(clean_name "$query")"
                page=1
                ;;
            *)
                case "$command" in *[!0-9]*|'') printf 'ভুল নির্বাচন।\n'; continue ;; esac
                selected=$(( (page - 1) * TERMH_PAGE_SIZE + command ))
                if [ "$command" -lt 1 ] || [ "$command" -gt "$TERMH_PAGE_SIZE" ] || [ "$selected" -gt "$total" ]; then
                    printf 'এই page-এ ওই নম্বরটি নেই।\n'; continue
                fi
                row="$(awk -v n="$selected" 'NR == n { print; exit }' "$result_file")"
                item_id="$(printf '%s' "$row" | cut -f1)"
                case "$provider" in
                    nerd) termh_install_nerd_font "$item_id" ;;
                    google) termh_install_google_font "$item_id" ;;
                    designs) termh_install_design "$item_id" ;;
                esac
                pause
                break
                ;;
        esac
    done
    rm -f "$result_file"
}

termh_fonts_menu() {
    local choice list="$TERMH_CATALOG_DIR/tmp/font-list.tsv"
    termh_catalog_tools || return 0
    while :; do
        printf '\n========== FONT CATALOG ==========\n'
        printf ' [1] Nerd Fonts — full patched monospace catalog\n'
        printf ' [2] Google Fonts — 2,000+ family catalog (mono-only install)\n'
        printf ' [3] Refresh online catalogs\n'
        printf ' [0] Back\n'
        read -r -p 'Fonts > ' choice || break
        case "$choice" in
            1)
                if termh_catalog_build_fonts nerd "$list"; then termh_browse_file "Nerd Fonts" "$list" nerd
                else printf 'Nerd Fonts catalog তৈরি করা যায়নি।\n'; pause
                fi
                ;;
            2)
                if termh_catalog_build_fonts google "$list"; then termh_browse_file "Google Fonts (monospace-compatible install only)" "$list" google
                else printf 'Google Fonts catalog তৈরি করা যায়নি।\n'; pause
                fi
                ;;
            3) termh_refresh_catalogs ;;
            0) break ;;
            *) printf 'ভুল নির্বাচন।\n' ;;
        esac
    done
}

termh_ensure_figlet() {
    if command -v figlet >/dev/null 2>&1; then return 0; fi
    if ! command -v pkg >/dev/null 2>&1; then printf 'FIGlet renderer পাওয়া যায়নি।\n'; return 1; fi
    read -r -p 'Banner design render করতে figlet package প্রয়োজন। Install করব? [Y/n] ' answer || return 1
    case "$answer" in n|N|no|NO) return 1 ;; esac
    pkg install figlet -y || return 1
    command -v figlet >/dev/null 2>&1
}

termh_install_design() {
    local id="$1" provider file url tmp target label palette encoded_file
    provider="$(printf '%s' "$id" | cut -d: -f1)"
    file="$(printf '%s' "$id" | cut -d: -f2 | cut -d'|' -f1)"
    palette="$(printf '%s' "$id" | awk -F '|' '{print $2}')"
    case "$palette" in 1|2|3|4|5|6) ;; *) printf 'Design palette ID বৈধ নয়।\n'; return 1 ;; esac
    case "$file" in
        ""|*/*|*..*|*[!A-Za-z0-9._\ -]*) printf 'Design ID বৈধ নয়।\n'; return 1 ;;
        *.flf) ;;
        *) printf 'Unsupported design file.\n'; return 1 ;;
    esac
    case "$provider" in
        xero) ;;
        phracker) ;;
        phm) ;;
        *) printf 'এই design source অনুমোদিত নয়।\n'; return 1 ;;
    esac
    if ! termh_ensure_figlet; then printf 'FIGlet renderer ছাড়া external design ব্যবহার করা যাবে না।\n'; return 1; fi
    encoded_file="$(jq -nr --arg value "$file" '$value | @uri')"
    case "$provider" in
        xero) url="https://raw.githubusercontent.com/xero/figlet-fonts/main/$encoded_file" ;;
        phracker) url="https://raw.githubusercontent.com/phracker/figlet-fonts/master/$encoded_file" ;;
        phm) url="https://raw.githubusercontent.com/PhMajerus/FIGfonts/main/fonts/$encoded_file" ;;
    esac
    tmp="$(mktemp "$TERMH_CATALOG_DIR/tmp/design.XXXXXX")" || return 1
    printf '\nDesign "%s" download হচ্ছে...\n' "$(printf '%s' "$file" | sed 's/\.flf$//')"
    if ! termh_api_download "$url" "$tmp"; then
        rm -f "$tmp"; printf 'Design download ব্যর্থ হয়েছে। আগের design অপরিবর্তিত আছে।\n'; return 1
    fi
    if ! head -n 1 "$tmp" | grep -q '^flf2a'; then
        rm -f "$tmp"; printf 'ডাউনলোড করা ফাইলটি FIGlet font নয়।\n'; return 1
    fi
    mkdir -p "$TERMH_DESIGN_DIR" "$CONFIG_DIR"
    target="$TERMH_DESIGN_DIR/current.flf"
    if ! cp "$tmp" "$target.new" || ! mv "$target.new" "$target"; then
        rm -f "$tmp" "$target.new"; printf 'Design save করা যায়নি।\n'; return 1
    fi
    rm -f "$tmp"
    label="$(printf '%s' "$file" | sed 's/\.flf$//') [$provider]"
    printf '%s\n' "$id" > "$CONFIG_DIR/design-id"
    printf '%s\n' "$label" > "$CONFIG_DIR/design-name"
    printf '%s\n' "$palette" > "$CONFIG_DIR/style"
    printf '\nBanner design সক্রিয়: %s — %s\n' "$label" "$(style_name "$palette")"
    termh_render_banner "$(read_value "$CONFIG_DIR/name")" "$(style_code "$palette")" || :
}

termh_render_banner() {
    local name="$1" color="$2" design="$TERMH_DESIGN_DIR/current.flf" width candidate
    [ -s "$design" ] || return 1
    command -v figlet >/dev/null 2>&1 || return 1
    [ -n "$name" ] || name="Termux"
    width=80
    if command -v tput >/dev/null 2>&1; then
        candidate="$(tput cols 2>/dev/null || printf '80')"
        case "$candidate" in *[!0-9]*|'') ;; *) width="$candidate" ;; esac
    fi
    printf '\033[38;5;%sm' "$color"
    figlet -w "$width" -f "$design" "$name"
    local status=$?
    printf '%s\n' "$RESET"
    return "$status"
}

termh_designs_menu() {
    local list="$TERMH_CATALOG_DIR/tmp/design-list.tsv" choice
    local count_xero count_phracker count_phm count
    termh_catalog_tools || return 0
    while :; do
        count=0
        if [ -s "$TERMH_CATALOG_DIR/design-xero.json" ] &&
           [ -s "$TERMH_CATALOG_DIR/design-phracker.json" ] &&
           [ -s "$TERMH_CATALOG_DIR/design-phm.json" ]; then
            count_xero="$(jq '[.[] | select(.type=="file" and (.name|endswith(".flf")))] | length' "$TERMH_CATALOG_DIR/design-xero.json")"
            count_phracker="$(jq '[.[] | select(.type=="file" and (.name|endswith(".flf")))] | length' "$TERMH_CATALOG_DIR/design-phracker.json")"
            count_phm="$(jq '[.[] | select(.type=="file" and (.name|endswith(".flf")))] | length' "$TERMH_CATALOG_DIR/design-phm.json")"
            count=$((count_xero + count_phracker + count_phm))
        fi
        printf '\n========== BANNER DESIGNS ==========\n'
        [ "$count" -gt 0 ] && printf ' Cached design files: %s | Six colour presets per design\n' "$count"
        printf ' [1] Browse all banner designs\n'
        printf ' [2] Refresh design catalog\n'
        printf ' [0] Back\n'
        read -r -p 'Designs > ' choice || break
        case "$choice" in
            1)
                if termh_catalog_build_designs "$list"; then termh_browse_file "Banner designs" "$list" designs
                else printf 'Design catalog তৈরি করা যায়নি।\n'; pause
                fi
                ;;
            2) rm -f "$TERMH_CATALOG_DIR"/design-*.json; termh_ensure_design_catalogs || pause ;;
            0) break ;;
            *) printf 'ভুল নির্বাচন।\n' ;;
        esac
    done
}
