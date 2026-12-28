# Shared startup for Vicinae pickers launched from Hammerspoon.
VICINAE_APP="/Applications/Vicinae.app"
VICINAE_CLI="$VICINAE_APP/Contents/MacOS/vicinae-cli"

vicinae_start() {
    local attempt
    "$VICINAE_CLI" ping >/dev/null 2>&1 && return 0
    open -gj -a "$VICINAE_APP" || return 1
    for ((attempt = 0; attempt < 50; attempt++)); do
        "$VICINAE_CLI" ping >/dev/null 2>&1 && return 0
        sleep 0.1
    done
    "$VICINAE_CLI" ping >/dev/null
}
