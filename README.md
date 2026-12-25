# TermH — Termux Banner Setup

একটি ছোট, dependency-light Termux banner manager। কোনো root, Shizuku, Python, Node.js, বা GUI app লাগে না। Bash ও Zsh-এর interactive session-এ ব্যানার স্বয়ংক্রিয়ভাবে দেখায়।

## Install (Termux)

```bash
curl -fsSL https://raw.githubusercontent.com/avirupgaming59-hue/TermH/main/install.sh | bash
```

Installer শেষে setup menu খুলবে:

```text
[1] Set your name
[2] Style
[3] Fonts (10 Nerd Fonts)
[4] Quit
```

পছন্দের নম্বর লিখে Enter চাপুন।

## Features

- Custom name (control characters বাদ দেওয়া হয়; input কখনো execute করা হয় না)
- 6 colour styles: Neon Cyan, Matrix Green, Neon Magenta, Ice Blue, Amber Glow, Monochrome
- 10 Nerd Font choices: Hack, JetBrains Mono, Fira Code, Meslo, Iosevka, DejaVu Sans Mono, Ubuntu Mono, Victor Mono, Roboto Mono, Go Mono
- Font বেছে নিলে কেবল সেই একটি TTF ডাউনলোড হয়; সব font installer-এর সঙ্গে bundle করা নেই
- বিদ্যমান `~/.bashrc` ও `~/.zshrc` overwrite করা হয় না; TermH block যোগ করার আগে backup রাখা হয়
- Config আলাদা `~/.config/termh/`-এ থাকে
- Font `~/.termux/font.ttf`-এ বসে; প্রথম পরিবর্তনের আগে আগের font backup হয়
- No background service; banner render হয় শুধু interactive shell startup-এ

## Commands

```bash
termh            # setup menu
termh --show     # banner preview
termh --version
bash ~/.termh/uninstall.sh
```

Font পরিবর্তনের পর Termux app সম্পূর্ণ বন্ধ করে আবার খুলুন। Font-টি Nerd Fonts প্রকল্পের pinned `v3.5.1` release থেকে নেওয়া হয়।

## Uninstall

```bash
bash ~/.termh/uninstall.sh
```

এটি শুধু TermH-এর startup block ও installed scripts সরায়। আপনার `.bashrc`/`.zshrc`-এর অন্য লাইন, saved config, backup, বা বর্তমান Termux font মুছে দেয় না।

## Resource use

কোনো runtime daemon নেই। প্রতিটি interactive shell-এ একটি ছোট Bash script একবার চালিয়ে কয়েকটি ANSI line print করে। Repository-তে font binary রাখা হয় না; নির্বাচিত font আলাদাভাবে ডাউনলোড হয়।

## Font credits

Fonts are distributed by [Nerd Fonts](https://github.com/ryanoasis/nerd-fonts). Individual font licenses are provided upstream in the Nerd Fonts repository.
