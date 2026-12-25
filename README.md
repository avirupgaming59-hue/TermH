# TermH — Termux Font Catalog and Custom Banner Builder

TermH is a lightweight Bash tool for Termux. It provides online font catalogs and a banner builder in which every visual setting is chosen by the user. It does not use pre-made banner templates or downloaded executable binaries.

## Install or update

Run inside Termux:

```bash
curl -fsSL https://raw.githubusercontent.com/avirupgaming59-hue/TermH/main/install.sh | bash
```

The installer saves timestamped backups before adding its marked startup block to .bashrc and .zshrc. It does not replace existing shell configuration. TermH shell scripts are launched through the Bash interpreter; they are not compiled executables.

## Main menu

```text
[1] Set your name
[2] Font Catalogs
[3] Build / Customize Banner
[4] Preview Banner
[5] Quit
```

## Font catalogs

Both font catalogs use numbered pages containing **50 entries per page**. The browser shows the current page, total page count, visible entry range, and total number of matching results. Use n for the next page, p for the previous page, s to search, or enter an item number to install it.

| Catalog | Current family count | Page layout |
|---|---:|---|
| Nerd Fonts Mono families | 51 | 50 on page 1; 1 on page 2 |
| Google Fonts families | 2,000+ | 50 per page |

Counts are built from upstream repository indexes and may change as the upstream catalogs are updated.

**Nerd Fonts:** TermH reads the official Nerd Fonts release tree and lists families that have a NerdFontMono-Regular.ttf file.

**Google Fonts:** TermH indexes the official ofl, apache, and ufl family collections. For terminal use, it installs only fonts whose metadata declares the MONOSPACE category. Other proportional families remain visible in the catalog but are not installed, because proportional fonts can break terminal column alignment.

Only the selected font file is downloaded. Font files are not bundled with TermH. Downloads are checked for a valid TTF/OTF signature and a maximum size of 32 MB. The original ~/.termux/font.ttf is backed up before the first replacement. Fully close and reopen Termux to apply the selected font.

The first catalog visit downloads and caches the upstream index under ~/.termh/catalogs/. jq is installed through Termux pkg only when a user opens a catalog and jq is missing. The Google Fonts index is several MB; it is not downloaded during basic installation.

## User-controlled banner builder

TermH does **not** include a gallery of pre-designed banners. It does not ship FIGlet design files, fixed banner templates, or preset design-and-colour combinations.

The user builds the banner from individual settings:

- Top and bottom border patterns (each is independently entered)
- Left and right border characters
- Banner width from 20 to 100 columns
- Left, center, or right text alignment
- Any ANSI 256-colour code from 0 to 255
- Optional header, subtitle, and two additional text lines
- Optional shell information and date/time

Preview the result, adjust any setting, and choose **Save and enable banner**. The saved configuration is rendered in each new interactive Bash or Zsh session. If no custom banner has been enabled, TermH does not display a pre-made design.

The renderer uses the AWK interpreter available in the Termux environment. It does not install or launch FIGlet, native executables, or any downloaded binary program.

## Download URL handling

The menu displays catalog names, not download URLs. Download locations are constructed internally from fixed upstream providers and cannot be entered through the menu. TermH is open-source, so a device owner can still inspect or edit local source files; an open-source local program cannot make its URLs cryptographically secret from its owner.

## Commands

```bash
termh                       # open setup menu
termh --show                # display the enabled custom banner
termh --version             # show version
termh --refresh-catalogs    # clear cached font indexes
bash ~/.termh/uninstall.sh  # uninstall TermH
```

## Uninstall

```bash
bash ~/.termh/uninstall.sh
```

The uninstaller removes TermH startup hooks and installed program scripts. It preserves the user's saved banner configuration, font choice, downloaded font, and original-font backup.

## Upstream sources and licenses

- Nerd Fonts: https://github.com/ryanoasis/nerd-fonts
- Google Fonts: https://github.com/google/fonts

Downloaded font files retain their upstream licenses. Review the license in the selected upstream family directory before redistribution.
