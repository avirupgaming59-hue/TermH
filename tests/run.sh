#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
COUNT=0
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
pass() { COUNT=$((COUNT + 1)); printf 'PASS: %s\n' "$1"; }
eq() { [ "$1" = "$2" ] || fail "$3 (expected [$1], got [$2])"; }
has() { [[ "$2" == *"$1"* ]] || fail "$3"; }

export HOME="$WORK/unit-home" LANG=C.UTF-8 LC_ALL=C.UTF-8
mkdir -p "$HOME/.termh" "$HOME/.config/termh" "$HOME/.termux"
cp "$ROOT/catalogs.sh" "$HOME/.termh/catalogs.sh"
cp "$ROOT/banner.sh" "$HOME/.termh/banner.sh"
source "$ROOT/termh"

eq 1.4.0 "$TERMH_VERSION" "version"
eq PRIMEX "$(clean_name $'PRIME\033[31mX\033[0m')" "ANSI sanitization"
bangla="$(printf 'অ%.0s' {1..40})"
clean_bangla="$(clean_name "$bangla")"
eq 32 "$(printf '%s' "$clean_bangla" | wc -m | tr -d ' ')" "Unicode character truncation"
eq 32 "$(printf '%s' "$clean_bangla" | wc -c | awk '{print int($1/3)}')" "Unicode byte integrity"
pass "name sanitization and Unicode"

eq 80 "$(termh_banner_normalize_number 00080)" "leading-zero normalization"
eq 0 "$(termh_banner_normalize_number 000)" "zero normalization"
if termh_banner_normalize_number 999999999999 >/dev/null 2>&1; then fail "large numeric input accepted"; fi
printf '00080\n' | termh_banner_prompt_width >/dev/null
eq 80 "$(termh_banner_read width)" "width prompt"
termh_banner_write width 00080
termh_banner_write alignment center
termh_banner_write color 00042
termh_banner_write top '=-'
termh_banner_write bottom '=-'
termh_banner_write left '['
termh_banner_write right ']'
termh_banner_write enabled 1
printf 'PRIME\n' > "$CONFIG_DIR/name"
rendered="$(termh_render_custom_banner 1)"
has '38;5;42m' "$rendered" "banner color"
has PRIME "$rendered" "banner text"
[[ "$rendered" == *$'\033[0m'* ]] || fail "banner reset sequence"
termh_banner_write width 999999999999
if termh_render_custom_banner 1 >/dev/null 2>&1; then fail "renderer accepted invalid width"; fi
pass "banner input validation and rendering"

mkdir -p "$WORK/fixture/mono" "$WORK/fixture/short" "$WORK/fixture/plain"
printf 'wide' > "$WORK/fixture/plain/ExampleNerdFont-Regular.ttf"
printf 'short' > "$WORK/fixture/short/ExampleNFM-Regular.otf"
printf 'bold' > "$WORK/fixture/mono/ExampleNerdFontMono-Bold.ttf"
printf 'regular' > "$WORK/fixture/mono/ExampleNerdFontMono-Regular.ttf"
tar -cJf "$WORK/all.tar.xz" -C "$WORK/fixture" .
picked="$(termh_select_nerd_font_entry "$WORK/all.tar.xz")"
has ExampleNerdFontMono-Regular.ttf "$picked" "Mono Regular preference"
tar -cJf "$WORK/short.tar.xz" -C "$WORK/fixture/short" .
picked="$(termh_select_nerd_font_entry "$WORK/short.tar.xz")"
has ExampleNFM-Regular.otf "$picked" "NFM OTF support"
tar -cJf "$WORK/plain.tar.xz" -C "$WORK/fixture/plain" .
eq "" "$(termh_select_nerd_font_entry "$WORK/plain.tar.xz")" "never select a non-Mono variant"
pass "Nerd Font archive file selection"

printf '\000\001\000\000TESTFONT' > "$WORK/good.ttf"
printf 'OTTOFONT' > "$WORK/good.otf"
printf 'NOTFONT' > "$WORK/bad.ttf"
termh_font_magic_ok "$WORK/good.ttf" || fail "TTF signature rejected"
termh_font_magic_ok "$WORK/good.otf" || fail "OTF signature rejected"
if termh_font_magic_ok "$WORK/bad.ttf"; then fail "invalid font signature accepted"; fi
printf 'ORIGINAL' > "$HOME/.termux/font.ttf"
termh_commit_font_file "$WORK/good.ttf" "TTF fixture" "Nerd Fonts" >/dev/null
eq ORIGINAL "$(cat "$HOME/.termh/backups/font.ttf.original")" "original font backup"
termh_commit_font_file "$WORK/good.otf" "OTF fixture" "Nerd Fonts" >/dev/null
eq ORIGINAL "$(cat "$HOME/.termh/backups/font.ttf.original")" "backup not overwritten"
eq "$(cat "$WORK/good.otf")" "$(cat "$HOME/.termux/font.ttf")" "OTF installed"
pass "font signature and backup handling"

mkdir -p "$TERMH_CATALOG_DIR/tmp"
for n in $(seq 1 52); do printf 'family%s\tFamily %s\n' "$n" "$n"; done > "$WORK/families.tsv"
chosen="$WORK/chosen"
termh_install_nerd_font() { printf '%s' "$1" > "$chosen"; }
pause() { :; }
printf 'n\n2\n' | termh_browse_file Fixture "$WORK/families.tsv" nerd >/dev/null
eq family52 "$(cat "$chosen")" "page 2 index mapping"
printf '99999999999999999999\n1\n' | termh_browse_file Fixture "$WORK/families.tsv" nerd >/dev/null
eq family1 "$(cat "$chosen")" "huge choice rejected without arithmetic overflow"
pass "catalog pagination and input bounds"

# Exercise the real installer without network access or package installation.
STUB="$WORK/stub"; IH="$WORK/install-home"; PREFIX_DIR="$WORK/prefix"; ITMP="$WORK/install-tmp"
mkdir -p "$STUB" "$IH" "$PREFIX_DIR" "$ITMP"
cat > "$STUB/curl" <<'MOCK'
#!/usr/bin/env bash
set -eu
out=""
url=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        -*) shift ;;
        *) url="$1"; shift ;;
    esac
done
file="${url##*/}"
cp "$REPO_ROOT/$file" "$out"
MOCK
chmod +x "$STUB/curl"
printf 'user bash config\n' > "$IH/.bashrc"
printf 'user zsh config\n' > "$IH/.zshrc"
REPO_ROOT="$ROOT" HOME="$IH" PREFIX="$PREFIX_DIR" TMPDIR="$ITMP" PATH="$STUB:$PATH" bash "$ROOT/install.sh" > "$WORK/install1.log"
[ -s "$IH/.termh/bin/termh" ] || fail "installer command missing"
eq "TermH 1.4.0" "$(HOME="$IH" bash "$IH/.termh/bin/termh" --version)" "installed app version"
backups="$(find "$IH/.termh/backups" -name '*.bak' -type f | wc -l | tr -d ' ')"
eq 2 "$backups" "both shell configs backed up"
REPO_ROOT="$ROOT" HOME="$IH" PREFIX="$PREFIX_DIR" TMPDIR="$ITMP" PATH="$STUB:$PATH" bash "$ROOT/install.sh" > "$WORK/install2.log"
eq "$backups" "$(find "$IH/.termh/backups" -name '*.bak' -type f | wc -l | tr -d ' ')" "repeat install"
eq 1 "$(grep -Fc '# >>> TermH Banner >>>' "$IH/.bashrc")" "single Bash hook"
eq 1 "$(grep -Fc '# >>> TermH Banner >>>' "$IH/.zshrc")" "single Zsh hook"
pass "installer and repeat-install integration"

mkdir -p "$IH/.config/termh/banner" "$IH/.termux"
printf 'user-banner\n' > "$IH/.config/termh/banner/header"
printf 'user-font\n' > "$IH/.termux/font.ttf"
HOME="$IH" bash "$ROOT/uninstall.sh" > "$WORK/uninstall.log"
has 'user bash config' "$(cat "$IH/.bashrc")" "Bash config preserved"
has 'user zsh config' "$(cat "$IH/.zshrc")" "Zsh config preserved"
if grep -Fq '# >>> TermH Banner >>>' "$IH/.bashrc"; then fail "Bash hook remains"; fi
if grep -Fq '# >>> TermH Banner >>>' "$IH/.zshrc"; then fail "Zsh hook remains"; fi
eq user-banner "$(cat "$IH/.config/termh/banner/header")" "banner config preservation"
eq user-font "$(cat "$IH/.termux/font.ttf")" "font preservation"
[ ! -e "$IH/.termh/bin/termh" ] || fail "program files not removed"
pass "uninstaller and user-data preservation"

BH="$WORK/broken-home"
mkdir -p "$BH"
printf 'before\n# >>> TermH Banner >>>\nuser custom config\nmissing end marker\n' > "$BH/.bashrc"
printf 'zsh before\n# <<< TermH Banner <<<\nzsh after\n' > "$BH/.zshrc"
cp "$BH/.bashrc" "$WORK/before-bashrc"
cp "$BH/.zshrc" "$WORK/before-zshrc"
HOME="$BH" bash "$ROOT/uninstall.sh" > "$WORK/uninstall-broken.log"
cmp -s "$WORK/before-bashrc" "$BH/.bashrc" || fail "malformed Bash config changed"
cmp -s "$WORK/before-zshrc" "$BH/.zshrc" || fail "orphan Zsh marker config changed"
pass "malformed startup markers safely preserved"

printf '\nAll %s regression groups passed.\n' "$COUNT"
