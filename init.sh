# TermH interactive-shell startup hook. Compatible with Bash and Zsh.
case "$-" in
    *i*) ;;
    *) return 0 2>/dev/null || exit 0 ;;
esac

# Avoid duplicate output when this file is sourced more than once.
if [ -n "${TERMH_INIT_DONE:-}" ]; then
    return 0 2>/dev/null || exit 0
fi
TERMH_INIT_DONE=1

case ":${PATH:-}:" in
    *":$HOME/.termh/bin:"*) ;;
    *) PATH="$HOME/.termh/bin${PATH:+:$PATH}"; export PATH ;;
esac

if [ -x "$HOME/.termh/bin/termh" ]; then
    "$HOME/.termh/bin/termh" --show 2>/dev/null || :
fi
