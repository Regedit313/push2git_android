#!/data/data/com.termux/files/usr/bin/bash

APP_DIR="$(cd "$(dirname "$0")" && pwd)"
SHARED="$HOME/storage/shared"
DATA="$SHARED/push2git_data"
CONFIG="$DATA/push2git.json"
UPLOAD="$DATA/REPOS_UPLOAD"
ZIP_UPLOAD="$DATA/ZIPS_UPLOAD"
DOWNLOAD="$DATA/REPOS_DOWNLOAD"
TEMP="$DATA/TEMP"
PRIVATE_TEMP="$HOME/.push2git-work"
GIT_USER=""
GIT_EMAIL=""
GIT_TOKEN=""
OK=0
FAIL=0
SKIP=0
WORK=""
EXTRACTION=""

cleanup_temporary() {
    work_clean
    if [[ -n "$EXTRACTION" && "$EXTRACTION" == "$TEMP"/.extract.* && -d "$EXTRACTION" ]]; then
        rm -rf -- "$EXTRACTION"
    fi
    EXTRACTION=""
}
trap cleanup_temporary EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

pause() { printf '\nAppuie sur Entree pour continuer...'; read -r _ || true; }
message() { printf '\n%s\n' "$*"; }

init_dirs() {
    mkdir -p "$UPLOAD/GLOBAL" "$UPLOAD/APPS" \
        "$ZIP_UPLOAD/GLOBAL" "$ZIP_UPLOAD/APPS" "$DOWNLOAD" "$TEMP"
}

load_config() {
    GIT_USER=""; GIT_EMAIL=""; GIT_TOKEN=""
    [[ -f "$CONFIG" ]] || return 1
    command -v jq >/dev/null 2>&1 || return 1
    jq -e 'type == "object" and (.github_username | type == "string") and (.github_email | type == "string") and (.github_token | type == "string")' "$CONFIG" >/dev/null 2>&1 || return 1
    GIT_USER=$(jq -r '.github_username' "$CONFIG")
    GIT_EMAIL=$(jq -r '.github_email' "$CONFIG")
    GIT_TOKEN=$(jq -r '.github_token' "$CONFIG")
    return 0
}

save_config() {
    local tmp
    init_dirs || return 1
    tmp=$(mktemp "$DATA/.config.XXXXXXXX") || return 1
    if ! jq -n --arg u "$GIT_USER" --arg e "$GIT_EMAIL" --arg t "$GIT_TOKEN" \
        '{github_username:$u,github_email:$e,github_token:$t}' > "$tmp"; then
        rm -f "$tmp"; return 1
    fi
    chmod 600 "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$CONFIG"
}

account_help() {
    clear 2>/dev/null || true
    echo 'Aide - Informations GitHub'
    echo '--------------------------'
    echo
    echo 'Pseudo GitHub'
    echo '   Ouvre ton profil GitHub :'
    echo '   https://github.com'
    echo '   Ton pseudo est dans github.com/TON_PSEUDO'
    echo
    echo 'Adresse e-mail GitHub'
    echo '   https://github.com/settings/emails'
    echo '   Tu peux utiliser ton adresse principale ou ton adresse noreply.'
    echo
    echo 'Token GitHub (Personal Access Token)'
    echo '   https://github.com/settings/tokens'
    echo '   Tokens (classic) > Generate new token (classic).'
    echo '   Donne-lui un nom, choisis une expiration et coche repo.'
    echo '   Copie le token des sa creation : GitHub ne le reaffichera pas.'
    echo '   Un token perdu ou expire doit etre remplace.'
    echo
    echo 'Le token remplace le mot de passe GitHub pour les uploads HTTPS.'
    echo 'Il est enregistre en clair dans push2git_data/push2git.json.'
    echo 'Ne partage pas ce fichier et ne le publie pas sur GitHub.'
    pause
}

account_change() {
    local field="$1" title="$2" value old_user="$GIT_USER" old_email="$GIT_EMAIL" old_token="$GIT_TOKEN"
    clear 2>/dev/null || true
    echo "Modifier $title"
    echo '------------------------'
    case "$field" in
        username) printf 'Valeur actuelle : %s\n' "${GIT_USER:-(non configure)}" ;;
        email) printf 'Valeur actuelle : %s\n' "${GIT_EMAIL:-(non configure)}" ;;
        token) [[ -n "$GIT_TOKEN" ]] && echo 'Token actuel : enregistre (masque)' || echo 'Token actuel : absent' ;;
    esac
    echo
    echo '0 ou Entree = Retour sans modification'
    echo
    if [[ "$field" == token ]]; then
        read -r -s -p 'Nouvelle valeur : ' value || return
        echo
    else
        read -r -p 'Nouvelle valeur : ' value || return
    fi
    [[ -n "$value" && "$value" != 0 ]] || return
    case "$field" in
        username)
            valid_owner "$value" || { message 'Pseudo invalide.'; pause; return; }
            GIT_USER="$value" ;;
        email)
            [[ "$value" == *'@'* && "$value" != *[[:space:]]* ]] || { message 'Email invalide.'; pause; return; }
            GIT_EMAIL="$value" ;;
        token) GIT_TOKEN="$value" ;;
    esac
    if save_config; then
        message "$title mis a jour dans push2git.json."
    else
        GIT_USER="$old_user"; GIT_EMAIL="$old_email"; GIT_TOKEN="$old_token"
        message 'Echec enregistrement. Configuration precedente conservee.'
    fi
    pause
}

config_menu() {
    local choice
    if ! command -v jq >/dev/null 2>&1; then
        message 'jq est absent. Lance le choix 9 (Setup / Update).'; pause; return
    fi
    while true; do
        if [[ -e "$CONFIG" ]] && ! load_config; then
            message 'JSON de configuration invalide ou illisible.'
            printf 'Fichier conserve : %s\n' "$CONFIG"
            echo 'Corrige ce fichier avant de modifier les identifiants.'
            pause
            return
        fi
        load_config || true
        clear 2>/dev/null || true
        echo 'GitHub Account / Configuration'
        echo '------------------------------'
        echo
        printf 'Pseudo : %s\n' "${GIT_USER:-(non configure)}"
        printf 'Email  : %s\n' "${GIT_EMAIL:-(non configure)}"
        if [[ -n "$GIT_TOKEN" ]]; then
            echo 'Token  : enregistre (masque)'
        else
            echo 'Token  : absent'
        fi
        echo
        echo '1) Configurer / Modifier Username'
        echo '2) Configurer / Modifier Email'
        echo '3) Configurer / Modifier Token'
        echo '5) Aide - Recuperer mes informations GitHub'
        echo
        echo '0) Retour (ou Entree)'
        echo
        read -r -p 'Choix : ' choice || return
        case "$choice" in
            1) account_change username 'Username' ;;
            2) account_change email 'Email' ;;
            3) account_change token 'Token' ;;
            5) account_help ;;
            0|"") return ;;
            *) message 'Choix invalide.'; pause ;;
        esac
    done
}

need_tools() {
    local tool
    for tool in "$@"; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            message "Commande manquante : $tool. Lance le choix 9."
            return 1
        fi
    done
    if ! init_dirs; then
        message 'Stockage indisponible. Lance le choix 9 (Setup / Update).'
        return 1
    fi
}

need_account() {
    if ! load_config || [[ -z "$GIT_USER" || -z "$GIT_EMAIL" || -z "$GIT_TOKEN" ]]; then
        message 'Compte GitHub incomplet : configure pseudo, email et token au choix 1.'
        return 1
    fi
}

valid_name() { [[ "$1" =~ ^[A-Za-z0-9._-]+$ && "$1" != . && "$1" != .. && "$1" != -* ]]; }
valid_owner() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ && ${#1} -le 39 ]]; }

# Menus : 0/Entree = retour. Champs avec defaut : Entree = valeur annoncee.
# Les invites ne declenchent jamais un upload sans confirmation explicite.
prompt_required_name() {
    local title="$1" value
    PROMPT_VALUE=""
    echo '0 ou Entree = Retour'
    echo
    while true; do
        read -r -p "$title : " value || return 1
        [[ -n "$value" && "$value" != 0 ]] || return 1
        if valid_name "$value"; then
            PROMPT_VALUE="$value"
            return 0
        fi
        echo 'Nom invalide : utilise uniquement lettres, chiffres, point, tiret ou underscore.'
        echo
    done
}

choose_owner() {
    local purpose="$1" choice value
    PROMPT_VALUE=""
    while true; do
        clear 2>/dev/null || true
        echo "$purpose - Proprietaire du depot"
        echo '--------------------------------'
        echo
        if [[ -n "$GIT_USER" ]]; then
            printf 'Compte enregistre : %s\n' "$GIT_USER"
            echo
            echo '1) Utiliser mon pseudo GitHub'
            echo '2) Autre proprietaire GitHub'
        else
            echo '1) Saisir le proprietaire GitHub'
        fi
        echo
        echo '0) Retour (ou Entree)'
        echo
        read -r -p 'Choix : ' choice || return 1
        case "$choice" in
            1)
                if [[ -n "$GIT_USER" ]]; then PROMPT_VALUE="$GIT_USER"; return 0; fi
                ;;
            2)
                [[ -n "$GIT_USER" ]] || { echo 'Choix invalide.'; pause; continue; }
                ;;
            0|"") return 1 ;;
            *) echo 'Choix invalide.'; pause; continue ;;
        esac
        echo
        echo '0 ou Entree = Retour'
        while true; do
            read -r -p 'Proprietaire GitHub : ' value || return 1
            [[ -n "$value" && "$value" != 0 ]] || return 1
            if valid_owner "$value"; then PROMPT_VALUE="$value"; return 0; fi
            echo 'Pseudo invalide.'
        done
    done
}

git_trust() {
    git config --global --get-all safe.directory 2>/dev/null | grep -Fxq '*' ||
        git config --global --add safe.directory '*'
}
work_new() {
    git_trust || return 1
    mkdir -p "$PRIVATE_TEMP" && chmod 700 "$PRIVATE_TEMP" || return 1
    WORK=$(mktemp -d "$PRIVATE_TEMP/.work.XXXXXXXX") || return 1
}
work_clean() {
    if [[ -n "${WORK:-}" && "$WORK" == "$PRIVATE_TEMP"/.work.* && -d "$WORK" ]]; then
        rm -rf -- "$WORK"
    fi
    WORK=""
    unset GIT_ASKPASS GIT_TERMINAL_PROMPT P2G_USER P2G_TOKEN
}

make_auth() {
    local askpass="$WORK/askpass.sh"
    cat > "$askpass" <<'ASKPASS'
#!/data/data/com.termux/files/usr/bin/bash
case "$1" in
    *Username*|*username*) printf '%s\n' "$P2G_USER" ;;
    *Password*|*password*) printf '%s\n' "$P2G_TOKEN" ;;
    *) exit 1 ;;
esac
ASKPASS
    chmod 700 "$askpass" || return 1
    export P2G_USER="$GIT_USER" P2G_TOKEN="$GIT_TOKEN"
    export GIT_ASKPASS="$askpass" GIT_TERMINAL_PROMPT=0
}

make_api_config() {
    local api_cfg="$WORK/api.conf"
    # Token transmitted as a header through curl configuration, not in the URL.
    printf 'header = "Authorization: Bearer %s"\n' "$GIT_TOKEN" > "$api_cfg"
    printf 'header = "Accept: application/vnd.github+json"\n' >> "$api_cfg"
    printf 'header = "X-GitHub-Api-Version: 2022-11-28"\n' >> "$api_cfg"
    chmod 600 "$api_cfg" 2>/dev/null || true
    API_CFG="$api_cfg"
}

repo_status() {
    local owner="$1" repo="$2" code
    code=$(curl -sS -L --connect-timeout 15 --max-time 60 -o "$WORK/api.response" -w '%{http_code}' \
        --config "$API_CFG" "https://api.github.com/repos/$owner/$repo") || return 1
    case "$code" in
        200) return 0 ;;
        404) return 4 ;;
        *) message "GitHub API : erreur HTTP $code pour $owner/$repo"; return 1 ;;
    esac
}

create_repo() {
    local owner="$1" repo="$2" code visibility
    if [[ "${owner,,}" != "${GIT_USER,,}" ]]; then
        message "Depot $owner/$repo introuvable ou inaccessible."
        echo 'Creation automatique reservee a ton propre compte GitHub.'
        return 1
    fi
    code=$(curl -sS --connect-timeout 15 --max-time 60 -o "$WORK/user.response" -w '%{http_code}' --config "$API_CFG" https://api.github.com/user) || return 1
    local login
    login=$(jq -r '.login // empty' "$WORK/user.response") || return 1
    [[ "$code" == 200 && "${login,,}" == "${owner,,}" ]] || { message 'Token incompatible avec le compte demande.'; return 1; }
    while true; do
        echo
        echo "Depot $owner/$repo absent (ou inaccessible) sur GitHub."
        echo 'Verifie le compte et les droits du token avant de creer un depot.'
        echo
        echo '1) Creer un depot PUBLIC sur mon compte'
        echo '2) Creer un depot PRIVE sur mon compte'
        echo
        echo '0) Annuler (ou Entree)'
        echo
        read -r -p 'Choix : ' visibility || return 1
        case "$visibility" in
            1) visibility=false; break ;;
            2) visibility=true; break ;;
            0|"") return 1 ;;
            *) echo 'Choix invalide. Aucun depot cree.' ;;
        esac
    done
    jq -n --arg name "$repo" --argjson private "$visibility" \
        '{name:$name,private:$private,auto_init:false}' > "$WORK/create.json" || return 1
    code=$(curl -sS --connect-timeout 15 --max-time 60 -o "$WORK/create.response" -w '%{http_code}' \
        --config "$API_CFG" -X POST -H 'Content-Type: application/json' \
        --data-binary "@$WORK/create.json" 'https://api.github.com/user/repos') || return 1
    if [[ "$code" != 201 ]]; then
        message "Creation impossible (HTTP $code). Verifie les autorisations du token."
        return 1
    fi
    echo "Depot cree : $owner/$repo"
}

prepare_git() {
    local directory="$1"
    git -C "$directory" config user.name "$GIT_USER" || return 1
    git -C "$directory" config user.email "$GIT_EMAIL" || return 1
    git -C "$directory" config core.filemode false || return 1
}

copy_contents() {
    local src="$1" dest="$2"
    mkdir -p "$dest" || return 1
    cp -a "$src"/. "$dest"/ || return 1
    # Git metadata, if it exists in a copied source, must never be reused.
    find "$dest" -name .git -prune -exec rm -rf -- {} +
}

verify_remote() {
    local local_head remote_head
    local_head=$(git -C "$1" rev-parse HEAD) || return 1
    remote_head=$(git -C "$1" ls-remote origin "refs/heads/$2") || return 1
    [[ "${remote_head%%$'\t'*}" == "$local_head" ]]
}

upload_full() {
    local src="$1" owner="$2" repo="$3" target="$WORK/repository"
    git clone -q "https://github.com/$owner/$repo.git" "$target" || return 1
    local branch
    branch=$(git -C "$target" symbolic-ref --quiet --short HEAD) || return 1
    if ! git -C "$target" rev-parse --verify HEAD >/dev/null 2>&1; then
        branch=main
        git -C "$target" symbolic-ref HEAD refs/heads/main || return 1
    fi
    prepare_git "$target" || return 1
    find "$target" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf -- {} + || return 1
    # Remove source metadata before copying into the existing Git checkout.
    copy_contents "$src" "$WORK/content" || return 1
    cp -a "$WORK/content"/. "$target"/ || return 1
    git -C "$target" add -f -A || return 1
    if ! git -C "$target" diff --cached --quiet; then
        git -C "$target" commit -qm 'Update' || return 1
    fi
    git -C "$target" rev-parse --verify HEAD >/dev/null || return 1
    git -C "$target" push origin "HEAD:refs/heads/$branch" || return 1
    verify_remote "$target" "$branch"
}

upload_app() {
    local src="$1" owner="$2" repo="$3" target="$WORK/repository" created="$4" branch
    if [[ "$created" == yes ]]; then
        mkdir -p "$target" || return 1
        git -C "$target" init -q || return 1
        git -C "$target" checkout -q -b main || return 1
        git -C "$target" remote add origin "https://github.com/$owner/$repo.git" || return 1
    else
        # An existing repository may be empty (for example after a failed first upload).
        # Clone its default branch rather than assuming it is named main.
        git clone -q "https://github.com/$owner/$repo.git" "$target" || return 1
        branch=$(git -C "$target" symbolic-ref --quiet --short HEAD) || return 1
        if ! git -C "$target" rev-parse --verify HEAD >/dev/null 2>&1; then
            # GitHub's empty repository has no commits yet; use our usual main branch.
            git -C "$target" symbolic-ref HEAD refs/heads/main || return 1
            branch=main
        fi
    fi
    [[ "$created" == yes ]] && branch=main
    prepare_git "$target" || return 1
    rm -rf -- "$target/$repo" || return 1
    copy_contents "$src" "$target/$repo" || return 1
    git -C "$target" add -f -A -- "$repo" || return 1
    if git -C "$target" diff --cached --quiet; then
        echo 'Aucun changement : verification du depot distant.'
        verify_remote "$target" "$branch"
        return $?
    fi
    git -C "$target" commit -qm 'Update app' || return 1
    git -C "$target" push origin "HEAD:refs/heads/$branch" || return 1
    verify_remote "$target" "$branch"
}

run_upload() {
    local src="$1" owner="$2" repo="$3" mode="$4" state created=no
    valid_owner "$owner" && valid_name "$repo" || { echo "Compte/depot invalide : $owner/$repo"; return 1; }
    [[ -d "$src" && ! -L "$src" ]] || return 1
    if [[ -n "$(find "$src" -name .git -prune -o -type l -print -quit)" ]]; then
        echo "Liens symboliques non pris en charge : source conservee."; return 1
    fi
    if [[ -z "$(find "$src" -name .git -prune -o -type f -print -quit)" ]]; then
        echo "Source vide : $repo. Aucune publication, copie conservee."
        return 1
    fi
    work_new || return 1
    make_auth || { work_clean; return 1; }
    make_api_config || { work_clean; return 1; }
    repo_status "$owner" "$repo"
    state=$?
    if (( state == 4 )); then
        if ! create_repo "$owner" "$repo"; then work_clean; return 1; fi
        created=yes
    elif (( state != 0 )); then
        work_clean; return 1
    fi
    if [[ "$mode" == APPS ]]; then
        upload_app "$src" "$owner" "$repo" "$created"
    else
        upload_full "$src" "$owner" "$repo"
    fi
    state=$?
    work_clean
    return "$state"
}

show_queue_counts() {
    local d path count
    for d in "$UPLOAD/GLOBAL" "$UPLOAD/APPS" "$ZIP_UPLOAD/GLOBAL" "$ZIP_UPLOAD/APPS"; do
        count=0
        for path in "$d"/*; do
            [[ -f "$path" || -d "$path" ]] && ((count+=1))
        done
        printf '%s : %d element(s)\n' "${d#"$DATA"/}" "$count"
    done
}

confirm_batch() {
    local type="$1" mode="$2" answer title
    clear 2>/dev/null || true
    if [[ "$type" == MANUAL ]]; then
        title='Upload Repository (manuel)'
    elif [[ "$type" == ALL ]]; then
        title='Upload ALL'
    else
        title="Upload $type / $mode"
    fi
    echo "$title"
    printf '%*s\n' "${#title}" '' | tr ' ' '-'
    echo
    echo "Compte : $GIT_USER"
    echo
    if [[ "$type" == MANUAL ]]; then
        printf 'Source : %s\nDepot : %s\n\n' "$3" "$4"
    elif [[ "$type" == ALL ]]; then
        echo 'Elements en attente :'
        show_queue_counts
        echo
    fi
    if [[ "$mode" == GLOBAL || "$mode" == ALL || "$type" == ZIPS ]]; then
        echo 'ATTENTION :'
    fi
    if [[ "$mode" == GLOBAL || "$mode" == ALL ]]; then
        [[ "$mode" == ALL ]] && echo 'GLOBAL :'
        [[ "$type" == ZIPS ]] && echo 'Publie le contenu complet du ZIP.'
        echo 'Remplace tout le contenu du depot,'
        echo 'README compris.'
        echo "L'historique Git est conserve."
    fi
    if [[ "$mode" == APPS || "$mode" == ALL ]]; then
        if [[ "$type" == REPOS || "$type" == ALL ]]; then
            [[ "$mode" == ALL ]] && printf '\nREPOS / APPS :\n'
            echo 'Remplace uniquement le dossier'
            echo "de l'application dans le depot."
            echo 'Le README a la racine est conserve.'
        fi
        if [[ "$type" == ZIPS || "$type" == ALL ]]; then
            [[ "$mode" == ALL ]] && printf '\nZIPS / APPS :\n'
            echo "Detecte automatiquement l'application."
            echo 'Remplace le depot complet,'
            echo 'README compris.'
            echo "L'historique Git est conserve."
        fi
    fi
    echo
    echo '1) Confirmer la publication'
    echo
    echo '0) Annuler (ou Entree)'
    echo
    while true; do
        read -r -p 'Choix : ' answer || return 1
        case "$answer" in
            1) return 0 ;;
            0|"") echo 'Publication annulee.'; return 1 ;;
            *) echo 'Choix invalide : 1 pour publier, 0 ou Entree pour annuler.' ;;
        esac
    done
}
batch_repos() {
    local mode="$1" directory item repo found=0
    directory="$UPLOAD/$mode"
    [[ -d "$directory" ]] || return 0
    for item in "$directory"/*; do
        [[ -d "$item" && ! -L "$item" ]] || continue
        found=1
        repo=$(basename "$item")
        printf '\n=== %s : %s ===\n' "$mode" "$repo"
        if run_upload "$item" "$GIT_USER" "$repo" "$mode"; then
            if rm -rf -- "$item"; then
                echo "[OK] $repo : publie et supprime de REPOS_UPLOAD"
                ((OK+=1))
            else
                echo "[ERREUR] $repo : publication OK, nettoyage impossible"
                ((FAIL+=1))
            fi
        else
            echo "[ERREUR] $repo : copie conservee"
            ((FAIL+=1))
        fi
    done
    if (( ! found )); then echo "Aucun dossier dans REPOS_UPLOAD/$mode"; fi
}

# Github ZIP: the enclosing directory is usually <repo>-main (or -master).
# Never unwrap the application folder itself: that is repo content, not a wrapper.
zip_root() {
    local extracted="$1" zipfile="$2" mode="$3" folder stem candidate
    if [[ "$mode" == GLOBAL ]]; then
        printf '%s' "$extracted"
        return
    fi
    shopt -s nullglob dotglob
    local entries=("$extracted"/*)
    shopt -u nullglob dotglob
    if (( ${#entries[@]} == 1 )) && [[ -d "${entries[0]}" && ! -L "${entries[0]}" ]]; then
        folder="${entries[0]##*/}"
        stem="${zipfile##*/}"
        stem="${stem%.[zZ][iI][pP]}"
        # With one top-level folder, it is an envelope only when its name
        # matches the archive name or the usual GitHub name for that repo.
        if [[ "$folder" == "$stem" ]]; then
            if [[ "$mode" == APPS && "$folder" == *_android ]]; then
                printf '%s' "$extracted"
            else
                printf '%s' "${entries[0]}"
            fi
            return
        fi
        candidate="${stem%-main}"
        candidate="${candidate%-master}"
        if [[ "$folder" == "$candidate-main" || "$folder" == "$candidate-master" ]]; then
            printf '%s' "${entries[0]}"
            return
        fi
    fi
    printf '%s' "$extracted"
}

zip_safe() {
    local zip="$1" entry
    unzip -tqq "$zip" >/dev/null 2>&1 || return 1
    while IFS= read -r entry; do
        case "$entry" in
            /*|../*|*/../*|*/..|..|*\\*) return 1 ;;
        esac
    done < <(unzip -Z -1 "$zip")
}

zip_name_global() {
    local filename="$1" value
    value="${filename##*/}"
    value="${value%.[zZ][iI][pP]}"
    printf '%s' "$value"
}

# ZIP extraction stays in a separate workspace from Git operations.
batch_zips_safe() {
    local mode="$1" directory item extraction root app repo found=0 publish_root
    directory="$ZIP_UPLOAD/$mode"
    [[ -d "$directory" ]] || return 0
    shopt -s nullglob nocaseglob
    local files=("$directory"/*.zip)
    shopt -u nullglob nocaseglob
    for item in "${files[@]}"; do
        [[ -f "$item" && ! -L "$item" ]] || continue
        found=1
        printf '\n=== ZIP %s : %s ===\n' "$mode" "$(basename "$item")"
        extraction=$(mktemp -d "$TEMP/.extract.XXXXXXXX") || { ((FAIL+=1)); continue; }
        EXTRACTION="$extraction"
        if ! zip_safe "$item" || ! unzip -q "$item" -d "$extraction"; then
            echo '[ERREUR] ZIP invalide ou extraction impossible, archive conservee.'
            rm -rf -- "$extraction"; EXTRACTION=""; ((FAIL+=1)); continue
        fi
        if [[ -n "$(find "$extraction" -type l -print -quit)" ]]; then
            echo '[ERREUR] Liens symboliques dans le ZIP : archive conservee.'
            rm -rf -- "$extraction"; EXTRACTION=""; ((FAIL+=1)); continue
        fi
        root=$(zip_root "$extraction" "$item" "$mode")
        publish_root="$root"
        if [[ "$mode" == APPS ]]; then
            app=$(find "$root" -type d -name '*_android' -prune -print | awk '{n=gsub(/\//,"/"); if (!seen || n<min) {min=n; best=$0; count=1; seen=1} else if(n==min) count++} END {if(count==1) print best}')
            if [[ -z "$app" ]]; then
                echo '[ERREUR] Aucun dossier *_android, ZIP conserve.'
                rm -rf -- "$extraction"; EXTRACTION=""; ((FAIL+=1)); continue
            fi
            repo=$(basename "$app")
            # Une archive contenant uniquement le dossier de l'application
            # doit conserver ce dossier au niveau racine du depot.
            if [[ "$app" == "$root" ]]; then
                publish_root="$extraction/.publish"
                mkdir -p "$publish_root/$repo" || {
                    rm -rf -- "$extraction"; EXTRACTION=""; ((FAIL+=1)); continue;
                }
                cp -a "$app"/. "$publish_root/$repo"/ || {
                    rm -rf -- "$extraction"; EXTRACTION=""; ((FAIL+=1)); continue;
                }
            fi
        else
            repo=$(zip_name_global "$item")
        fi
        echo "Depot cible : $GIT_USER/$repo"
        if run_upload "$publish_root" "$GIT_USER" "$repo" GLOBAL; then
            if rm -f -- "$item"; then
                echo "[OK] $repo : ZIP publie et supprime"
                ((OK+=1))
            else
                echo "[ERREUR] $repo : publication OK, ZIP non supprime"
                ((FAIL+=1))
            fi
        else
            echo "[ERREUR] $repo : ZIP conserve"
            ((FAIL+=1))
        fi
        rm -rf -- "$extraction"
        EXTRACTION=""
    done
    if (( ! found )); then echo "Aucun ZIP dans ZIPS_UPLOAD/$mode"; fi
}

summary() {
    echo
    printf 'Bilan : %d reussite(s), %d echec(s).\n' "$OK" "$FAIL"
    pause
}

upload_menu() {
    local type="$1" choice selected
    while true; do
        clear 2>/dev/null || true
        echo "Upload $type"
        echo '----------------'
        echo
        echo '1) Upload GLOBAL'
        echo '2) Upload APPS'
        echo '3) Upload ALL (GLOBAL + APPS)'
        echo
        echo '0) Retour (ou Entree)'
        echo
        read -r -p 'Choix : ' choice || return
        case "$choice" in
            1) selected=GLOBAL ;;
            2) selected=APPS ;;
            3) selected=ALL ;;
            0|"") return ;;
            *) message 'Choix invalide.'; pause; continue ;;
        esac
        need_tools git jq curl || { pause; continue; }
        if [[ "$type" == ZIPS ]]; then
            need_tools unzip || { pause; continue; }
        fi
        need_account || { pause; continue; }
        confirm_batch "$type" "$selected" || continue
        OK=0; FAIL=0
        if [[ "$type" == REPOS ]]; then
            [[ "$selected" == GLOBAL || "$selected" == ALL ]] && batch_repos GLOBAL
            [[ "$selected" == APPS || "$selected" == ALL ]] && batch_repos APPS
        else
            [[ "$selected" == GLOBAL || "$selected" == ALL ]] && batch_zips_safe GLOBAL
            [[ "$selected" == APPS || "$selected" == ALL ]] && batch_zips_safe APPS
        fi
        summary
    done
}
upload_everything() {
    need_tools git jq curl unzip || { pause; return; }
    need_account || { pause; return; }
    confirm_batch ALL ALL || return
    OK=0; FAIL=0
    batch_repos GLOBAL
    batch_repos APPS
    batch_zips_safe GLOBAL
    batch_zips_safe APPS
    summary
}

download_repo() {
    local owner repo folder choice dest_source
    need_tools git || { pause; return; }
    # The account is only a suggested owner. Public downloads work without JSON.
    load_config || true
    choose_owner 'Download Repository' || return
    owner="$PROMPT_VALUE"
    clear 2>/dev/null || true
    echo 'Download Repository'
    echo '-------------------'
    echo
    echo "Proprietaire : $owner"
    echo
    prompt_required_name 'Repository Name' || return
    repo="$PROMPT_VALUE"
    while true; do
        clear 2>/dev/null || true
        echo 'Download Repository - Destination'
        echo '---------------------------------'
        echo
        echo "Depot : $owner/$repo"
        echo 'Destination : REPOS_DOWNLOAD/'
        echo
        echo '1) Utiliser le nom du depot comme dossier'
        echo '2) Choisir un autre nom de dossier'
        echo
        echo '0) Retour (ou Entree)'
        echo
        read -r -p 'Choix : ' choice || return
        case "$choice" in
            1) folder="$repo"; break ;;
            2)
                echo
                prompt_required_name 'Nom du dossier' || return
                folder="$PROMPT_VALUE"; break ;;
            0|"") return ;;
            *) message 'Choix invalide.'; pause ;;
        esac
    done
    if [[ -e "$DOWNLOAD/$folder" ]]; then
        message "Ce dossier existe deja : REPOS_DOWNLOAD/$folder"; pause; return
    fi
    clear 2>/dev/null || true
    echo 'Confirmation Download'
    echo '---------------------'
    echo
    echo "Depot : $owner/$repo"
    echo "Destination : REPOS_DOWNLOAD/$folder"
    echo
    echo '1) Confirmer le download'
    echo
    echo '0) Annuler (ou Entree)'
    echo
    while true; do
        read -r -p 'Choix : ' choice || return
        case "$choice" in
            1) break ;;
            0|"") return ;;
            *) echo 'Choix invalide.' ;;
        esac
    done
    work_new || { message 'Impossible de preparer TEMP.'; pause; return; }
    # Try anonymously first. This also avoids sending your token to unknown owners.
    if GIT_TERMINAL_PROMPT=0 GIT_ASKPASS="$(command -v false)" git -c credential.helper= -c core.askPass= -c credential.interactive=never \
        -c http.extraHeader= -c url.https://github.com/.insteadOf= \
        clone -q "https://github.com/$owner/$repo.git" "$WORK/download" \
        </dev/null 2>/dev/null; then
        :
    else
        # Private repositories accessible by the saved token can also be downloaded.
        if [[ -n "$GIT_USER" && -n "$GIT_TOKEN" ]]; then
            make_auth || { work_clean; pause; return; }
            rm -rf -- "$WORK/download"
            git clone -q "https://github.com/$owner/$repo.git" "$WORK/download" || {
                message 'Download echoue : depot inexistant, prive ou reseau inaccessible.'
                work_clean; pause; return
            }
        else
            message 'Download echoue : depot introuvable, prive ou reseau inaccessible.'
            echo 'La configuration GitHub enregistree n a pas ete modifiee.'
            work_clean; pause; return
        fi
    fi
    if [[ -e "$DOWNLOAD/$folder" ]]; then
        message 'Destination devenue indisponible : aucun dossier ecrase.'
        work_clean; pause; return
    fi
    # Android shared storage does not always support git metadata; keep the files.
    rm -rf -- "$WORK/download/.git"
    local staged="$DOWNLOAD/.download.$folder.$$"
    if cp -a "$WORK/download" "$staged" && mv -nT "$staged" "$DOWNLOAD/$folder" && [[ ! -e "$staged" ]]; then
        message "Telecharge : REPOS_DOWNLOAD/$folder"
    else
        rm -rf -- "$staged"
        message 'Copie du download echouee. Aucun dossier incomplet conserve.'
    fi
    work_clean
    pause
}

manual_upload() {
    local owner repo folder
    need_tools git jq curl || { pause; return; }
    need_account || { pause; return; }
    choose_owner 'Upload Repository (manuel)' || return
    owner="$PROMPT_VALUE"
    clear 2>/dev/null || true
    echo 'Upload Repository (manuel)'
    echo '-------------------------'
    echo
    printf 'Compte authentifie : %s\n' "$GIT_USER"
    printf 'Proprietaire du depot : %s\n' "$owner"
    echo
    prompt_required_name 'Repository Name' || return
    repo="$PROMPT_VALUE"
    clear 2>/dev/null || true
    echo 'Upload Repository - Dossier local'
    echo '---------------------------------'
    echo
    echo 'Dossier dans le stockage Android.'
    echo 'Saisis son chemin relatif (espaces acceptes).'
    echo
    read -r -p 'Local Folder Name : ' folder || return
    [[ -n "$folder" && "$folder" != 0 && "$folder" != /* ]] || return
    local resolved shared_real
    shared_real=$(realpath "$SHARED") || return
    resolved=$(realpath -e "$SHARED/$folder") || { message 'Dossier introuvable.'; pause; return; }
    [[ "$resolved" == "$shared_real/"* && "$resolved" != "$shared_real/push2git_data" && "$resolved" != "$shared_real/push2git_data/"* ]] || { message 'Dossier non autorise.'; pause; return; }
    if [[ "$SHARED/$folder" == "$DATA" || "$folder" == push2git_data ]]; then
        message 'Publication du dossier push2git_data interdite (token personnel).'; pause; return
    fi
    if [[ ! -d "$SHARED/$folder" || -L "$SHARED/$folder" ]]; then
        message "Dossier local introuvable : $SHARED/$folder"; pause; return
    fi
    confirm_batch MANUAL GLOBAL "$SHARED/$folder" "$owner/$repo" || return
    if run_upload "$SHARED/$folder" "$owner" "$repo" GLOBAL; then
        message 'Publication reussie. Le dossier original est conserve.'
    else
        message 'Publication echouee. Le dossier original est conserve.'
    fi
    pause
}

main() {
    local choice storage_error
    while true; do
        if ! init_dirs; then
            storage_error=1
        else
            storage_error=0
        fi
        clear 2>/dev/null || true
        echo 'push2git_android'
        echo '----------------'
        if (( storage_error )); then
            echo 'Stockage indisponible : utilise le choix 9 (Setup / Update).'
            echo
        fi
        echo
        echo '1) GitHub Account / Configuration'
        echo '2) Download Repository'
        echo '3) Upload / Replace Repo (manuel)'
        echo '5) Upload REPOS'
        echo '6) Upload ZIPS'
        echo '7) Upload ALL'
        echo '9) Setup / Update'
        echo
        echo '0) Quitter (ou Entree)'
        echo
        read -r -p 'Choix : ' choice || break
        case "$choice" in
            1) config_menu ;;
            2) download_repo ;;
            3) manual_upload ;;
            5) upload_menu REPOS ;;
            6) upload_menu ZIPS ;;
            7) upload_everything ;;
            9) bash "$APP_DIR/push2git_setup.sh" ;;
            0|"") break ;;
            *) message 'Choix invalide.'; pause ;;
        esac
    done
}

main "$@"
