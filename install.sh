#!/bin/sh
set -eu

extension_id='mawaqit@akramb.com'
# MAWAQIT_ZIP: install another build instead (a URL, or file:///path for a local one).
release_url="${MAWAQIT_ZIP:-https://github.com/akramboussanni/mawaqit-bar/releases/latest/download/${extension_id}.shell-extension.zip}"

if [ "$(id -u)" -eq 0 ]; then
    echo 'Run this as your normal GNOME user, without sudo.' >&2
    exit 1
fi
for command_name in curl gnome-extensions gsettings; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "Required command missing: $command_name" >&2
        exit 1
    fi
done

install_tmp=$(mktemp -d)
trap 'rm -rf "$install_tmp"' EXIT
trap 'exit 1' HUP INT TERM

printf 'Downloading Mawaqit GNOME…\n'
curl --fail --show-error --location --retry 2 --connect-timeout 15 --max-time 120 \
    "$release_url" --output "$install_tmp/mawaqit.shell-extension.zip"
gnome-extensions install --force "$install_tmp/mawaqit.shell-extension.zip"

# GNOME loads an extension only when metadata.json lists its major version.
# Older than supported: stop. Newer: list it in this copy (untested, said so),
# since a new GNOME rarely breaks the extension, but an unlisted one always
# leaves it OUT OF DATE.
metadata="${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$extension_id/metadata.json"
shell_major=$(gnome-shell --version 2>/dev/null | sed -n 's/^GNOME Shell \([0-9][0-9]*\).*/\1/p')
if [ -n "$shell_major" ] && [ -f "$metadata" ]; then
    supported=$(sed -n '/"shell-version"/,/]/p' "$metadata" | grep -o '"[0-9][0-9]*"' | tr -d '"' | sort -n)
    oldest=$(printf '%s\n' "$supported" | head -n 1)
    newest=$(printf '%s\n' "$supported" | tail -n 1)
    if printf '%s\n' "$supported" | grep -qx "$shell_major"; then
        :
    elif [ -n "$oldest" ] && [ "$shell_major" -lt "$oldest" ]; then
        gnome-extensions uninstall "$extension_id" 2>/dev/null || true
        echo "Mawaqit GNOME needs GNOME Shell $oldest or newer; this is GNOME Shell $shell_major." >&2
        exit 1
    else
        sed "s/\"shell-version\": *\[/&\"$shell_major\", /" "$metadata" > "$install_tmp/metadata.json"
        cat "$install_tmp/metadata.json" > "$metadata"
        printf 'GNOME Shell %s is newer than this release was tested on (up to %s); enabled it anyway.\n' "$shell_major" "$newest"
        printf 'If it misbehaves, please open an issue: https://github.com/akramboussanni/mawaqit-bar/issues\n'
    fi
fi

# A running Shell may not discover a newly installed UUID until the next login.
if ! gnome-extensions enable "$extension_id" 2>"$install_tmp/enable-error"; then
    enabled_list=$(gsettings get org.gnome.shell enabled-extensions)
    case "$enabled_list" in
        *"'$extension_id'"*) ;;
        '[]'|'@as []')
            gsettings set org.gnome.shell enabled-extensions "['$extension_id']"
            ;;
        \[*\])
            gsettings set org.gnome.shell enabled-extensions "${enabled_list%]}, '$extension_id']"
            ;;
        *)
            cat "$install_tmp/enable-error" >&2
            echo 'Could not read GNOME enabled extensions.' >&2
            exit 1
            ;;
    esac
fi
printf 'Installed and enabled Mawaqit GNOME. Log out and back in to load it.\n'
