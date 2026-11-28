#!/data/data/com.termux/files/usr/bin/bash

DATA="$HOME/storage/shared/push2git_data"
echo
echo 'push2git_android - Setup / Update'
echo

if [[ ! -d "$HOME/storage/shared" ]]; then
    echo 'Configuration du stockage Android...'
    if ! command -v termux-setup-storage >/dev/null 2>&1; then
        echo 'Commande termux-setup-storage introuvable.'
    elif ! termux-setup-storage; then
        echo 'Autorisation de stockage non confirmee.'
    fi
fi

if ! pkg update -y; then
    echo 'Echec de la mise a jour des paquets.'
fi
if ! pkg install -y git jq curl unzip; then
    echo 'Installation incomplete : verifie les messages ci-dessus.'
fi

if mkdir -p "$DATA/REPOS_UPLOAD/GLOBAL" "$DATA/REPOS_UPLOAD/APPS" \
    "$DATA/ZIPS_UPLOAD/GLOBAL" "$DATA/ZIPS_UPLOAD/APPS" \
    "$DATA/REPOS_DOWNLOAD" "$DATA/TEMP"; then
    echo 'Dossiers push2git_data initialises.'
else
    echo 'Impossible de creer les dossiers : verifier les autorisations de stockage.'
fi

if command -v git >/dev/null 2>&1; then
    git config --global --get-all safe.directory 2>/dev/null | grep -Fxq '*' || git config --global --add safe.directory '*' || echo 'Configuration Git impossible.'
fi

for tool in git jq curl unzip; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Commande toujours manquante : $tool"
    fi
done

echo
read -r -p 'Appuie sur Entree pour revenir au menu...' _ || true
