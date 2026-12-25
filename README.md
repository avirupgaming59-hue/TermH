# TermH — Termux Banner & Font Catalog

TermH is a lightweight Bash-based banner manager for Termux. It supports Bash and Zsh interactive shells, installs only the font/design selected by the user, and does not run any background service.

## Install

Run inside Termux:

\`\`\`bash
curl -fsSL https://raw.githubusercontent.com/avirupgaming59-hue/TermH/main/install.sh | bash
\`\`\`

The installer adds a marked TermH block to \`.bashrc\` and \`.zshrc\`, saving a timestamped backup before changing either file. It does not replace existing shell configuration.

## Main menu

\`\`\`text
[1] Set your name
[2] Style
[3] Fonts (Nerd Fonts + Google Fonts)
[4] Banner Designs (4,000+ presets)
[5] Quit
\`\`\`

## Font catalogs

**Nerd Fonts:** the catalog is generated from the official Nerd Fonts release tree. It detects all available \`NerdFontMono-Regular.ttf\` families instead of keeping a manually maintained ten-font list.

**Google Fonts:** the catalog indexes the official \`ofl\`, \`apache\`, and \`ufl\` family collections (2,000+ family entries). The catalog is searchable and paginated. For terminal use, TermH installs only entries whose upstream metadata explicitly declares \`MONOSPACE\`; proportional fonts are refused because they can break fixed-width terminal alignment.

Only the selected TTF is downloaded. Font binaries are not bundled in this repository. TermH checks the downloaded file signature and backs up the original \`~/.termux/font.ttf\` before the first replacement. Restart Termux completely to apply a new terminal font.

The first catalog use downloads and caches a JSON tree index under \`~/.termh/catalogs/\`. \`jq\` is requested and installed through Termux \`pkg\` only when the user opens a catalog and \`jq\` is missing. The Google Fonts tree index is several MB; it is not downloaded during basic installation.

## Banner designs

TermH indexes FIGlet \`.flf\` designs from three public collections:

- \`xero/figlet-fonts\`
- \`phracker/figlet-fonts\`
- \`PhMajerus/FIGfonts\`

The catalog currently contains about 672 source design files. Six colour presets are generated for each entry, giving 4,032 selectable design/colour combinations before duplicate names across sources are considered. Search and page navigation are included. The `.flf` designs are downloaded as plain-text data files and parsed locally with AWK.

Only the chosen \`.flf\` is downloaded. TermH checks the FIGlet file header before activating it. The \`figlet\` renderer is installed from Termux packages only when the user chooses a banner design and confirms the installation.

## Safety and privacy

- Download destinations are built internally from a fixed list of upstream repositories. The interface never asks the user to paste or edit a download URL.
- This is open-source software: users with access to the local files can inspect or modify its source. A URL cannot be made cryptographically secret or impossible for the device owner to edit.
- Downloaded font and FIGlet files are treated as data, not executed as scripts.
- Failed or invalid font downloads do not replace the current font.
- Existing \`.bashrc\` and \`.zshrc\` content outside TermH's marked block is preserved.
- No root, Shizuku, Python, Node.js, FIGlet executable, or background daemon is required. TTF font files are binary font assets for Termux to load; they are not executable programs.

## Commands

\`\`\`bash
termh                       # open setup menu
termh --show                # preview the current banner
termh --version             # show version
termh --refresh-catalogs    # clear catalog cache; it will be refreshed next use
bash ~/.termh/uninstall.sh  # uninstall TermH
\`\`\`

## Uninstall

\`\`\`bash
bash ~/.termh/uninstall.sh
\`\`\`

Uninstall removes only TermH's startup blocks and installed program scripts. It keeps the user's saved configuration, downloaded font, original-font backup, and selected banner design.

## Upstream sources and licences

- [Nerd Fonts](https://github.com/ryanoasis/nerd-fonts) — each font retains its upstream licence.
- [Google Fonts](https://github.com/google/fonts) — family folders include their corresponding OFL, Apache, or UFL licence files.
- [Xero FIGlet fonts](https://github.com/xero/figlet-fonts)
- [Phracker FIGlet fonts](https://github.com/phracker/figlet-fonts)
- [PhMajerus FIGfonts](https://github.com/PhMajerus/FIGfonts)

Review each upstream repository and its font-specific licence before redistributing downloaded files.
