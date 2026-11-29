#!/data/data/com.termux/files/usr/bin/bash

DATA="$HOME/storage/shared/push2git_data"
echo
echo 'push2git_android - Setup / Update'
echo

if [[ ! -d "$HOME/storage/shared" ]]; then
    echo 'Setting up Android storage...'
    if ! command -v termux-setup-storage >/dev/null 2>&1; then
        echo 'termux-setup-storage command not found.'
    elif ! termux-setup-storage; then
        echo 'Storage permission not confirmed.'
    fi
fi

if ! pkg update -y; then
    echo 'Package update failed.'
fi
if ! pkg install -y git jq curl unzip; then
    echo 'Installation incomplete: check the messages above.'
fi

if mkdir -p "$DATA/REPOS_UPLOAD/GLOBAL" "$DATA/REPOS_UPLOAD/APPS" \
    "$DATA/ZIPS_UPLOAD/GLOBAL" "$DATA/ZIPS_UPLOAD/APPS" \
    "$DATA/REPOS_DOWNLOAD" "$DATA/TEMP"; then
    echo 'push2git_data folders initialized.'
else
    echo 'Unable to create folders: check storage permissions.'
fi

if command -v git >/dev/null 2>&1; then
    git config --global --get-all safe.directory 2>/dev/null | grep -Fxq '*' || git config --global --add safe.directory '*' || echo 'Git configuration failed.'
fi

for tool in git jq curl unzip; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Command still missing: $tool"
    fi
done

echo
read -r -p 'Press Enter to return to the menu...' _ || true
