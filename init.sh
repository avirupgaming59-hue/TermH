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

if [ -r "$HOME/.termh/bin/termh" ]; then
    termh() {
        bash "$HOME/.termh/bin/termh" "$@"
    }
    termh --show 2>/dev/null || :
fi
