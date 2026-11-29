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

pause() { printf '\nPress Enter to continue...'; read -r _ || true; }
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
    echo 'Help - GitHub Information'
    echo '--------------------------'
    echo
    echo 'GitHub Username'
    echo '   Open your GitHub profile:'
    echo '   https://github.com'
    echo '   Your username is in github.com/YOUR_USERNAME'
    echo
    echo 'GitHub Email Address'
    echo '   https://github.com/settings/emails'
    echo '   You can use your primary or noreply email address.'
    echo
    echo 'GitHub Token (Personal Access Token)'
    echo '   https://github.com/settings/tokens'
    echo '   Tokens (classic) > Generate new token (classic).'
    echo '   Give it a name, choose an expiration and select repo.'
    echo '   Copy the token when created: GitHub will not show it again.'
    echo '   A lost or expired token must be replaced.'
    echo
    echo 'The token replaces your GitHub password for HTTPS uploads.'
    echo 'It is stored in plain text in push2git_data/push2git.json.'
    echo 'Do not share this file or publish it on GitHub.'
    pause
}

account_change() {
    local field="$1" title="$2" value old_user="$GIT_USER" old_email="$GIT_EMAIL" old_token="$GIT_TOKEN"
    clear 2>/dev/null || true
    echo "Edit $title"
    echo '------------------------'
    case "$field" in
        username) printf 'Current value: %s\n' "${GIT_USER:-(not configured)}" ;;
        email) printf 'Current value: %s\n' "${GIT_EMAIL:-(not configured)}" ;;
        token) [[ -n "$GIT_TOKEN" ]] && echo 'Current token: saved (hidden)' || echo 'Current token: missing' ;;
    esac
    echo
    echo '0 or Enter = Back without changes'
    echo
    if [[ "$field" == token ]]; then
        read -r -s -p 'New value: ' value || return
        echo
    else
        read -r -p 'New value: ' value || return
    fi
    [[ -n "$value" && "$value" != 0 ]] || return
    case "$field" in
        username)
            valid_owner "$value" || { message 'Invalid username.'; pause; return; }
            GIT_USER="$value" ;;
        email)
            [[ "$value" == *'@'* && "$value" != *[[:space:]]* ]] || { message 'Invalid email.'; pause; return; }
            GIT_EMAIL="$value" ;;
        token) GIT_TOKEN="$value" ;;
    esac
    if save_config; then
        message "$title updated in push2git.json."
    else
        GIT_USER="$old_user"; GIT_EMAIL="$old_email"; GIT_TOKEN="$old_token"
        message 'Save failed. Previous configuration kept.'
    fi
    pause
}

config_menu() {
    local choice
    if ! command -v jq >/dev/null 2>&1; then
        message 'jq is missing. Run option 9 (Setup / Update).'; pause; return
    fi
    while true; do
        if [[ -e "$CONFIG" ]] && ! load_config; then
            message 'Configuration JSON is invalid or unreadable.'
            printf 'File kept: %s\n' "$CONFIG"
            echo 'Fix this file before changing credentials.'
            pause
            return
        fi
        load_config || true
        clear 2>/dev/null || true
        echo 'GitHub Account / Configuration'
        echo '------------------------------'
        echo
        printf 'Username: %s\n' "${GIT_USER:-(not configured)}"
        printf 'Email  : %s\n' "${GIT_EMAIL:-(not configured)}"
        if [[ -n "$GIT_TOKEN" ]]; then
            echo 'Token  : saved (hidden)'
        else
            echo 'Token  : missing'
        fi
        echo
        echo '1) Configure / Edit Username'
        echo '2) Configure / Edit Email'
        echo '3) Configure / Edit Token'
        echo '5) Help - Find my GitHub credentials'
        echo
        echo '0) Back (or Enter)'
        echo
        read -r -p 'Choice: ' choice || return
        case "$choice" in
            1) account_change username 'Username' ;;
            2) account_change email 'Email' ;;
            3) account_change token 'Token' ;;
            5) account_help ;;
            0|"") return ;;
            *) message 'Invalid choice.'; pause ;;
        esac
    done
}

need_tools() {
    local tool
    for tool in "$@"; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            message "Missing command: $tool. Run option 9."
            return 1
        fi
    done
    if ! init_dirs; then
        message 'Storage unavailable. Run option 9 (Setup / Update).'
        return 1
    fi
}

need_account() {
    if ! load_config || [[ -z "$GIT_USER" || -z "$GIT_EMAIL" || -z "$GIT_TOKEN" ]]; then
        message 'GitHub account incomplete: configure username, email and token in option 1.'
        return 1
    fi
}

valid_name() { [[ "$1" =~ ^[A-Za-z0-9._-]+$ && "$1" != . && "$1" != .. && "$1" != -* ]]; }
valid_owner() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ && ${#1} -le 39 ]]; }

# Menus: 0/Enter = back. Fields with defaults: Enter = displayed value.
# Prompts never start an upload without explicit confirmation.
prompt_required_name() {
    local title="$1" value
    PROMPT_VALUE=""
    echo '0 or Enter = Back'
    echo
    while true; do
        read -r -p "$title : " value || return 1
        [[ -n "$value" && "$value" != 0 ]] || return 1
        if valid_name "$value"; then
            PROMPT_VALUE="$value"
            return 0
        fi
        echo 'Invalid name: use only letters, digits, dots, hyphens or underscores.'
        echo
    done
}

choose_owner() {
    local purpose="$1" choice value
    PROMPT_VALUE=""
    while true; do
        clear 2>/dev/null || true
        echo "$purpose - Repository owner"
        echo '--------------------------------'
        echo
        if [[ -n "$GIT_USER" ]]; then
            printf 'Saved account: %s\n' "$GIT_USER"
            echo
            echo '1) Use my GitHub username'
            echo '2) Other GitHub owner'
        else
            echo '1) Enter GitHub owner'
        fi
        echo
        echo '0) Back (or Enter)'
        echo
        read -r -p 'Choice: ' choice || return 1
        case "$choice" in
            1)
                if [[ -n "$GIT_USER" ]]; then PROMPT_VALUE="$GIT_USER"; return 0; fi
                ;;
            2)
                [[ -n "$GIT_USER" ]] || { echo 'Invalid choice.'; pause; continue; }
                ;;
            0|"") return 1 ;;
            *) echo 'Invalid choice.'; pause; continue ;;
        esac
        echo
        echo '0 or Enter = Back'
        while true; do
            read -r -p 'GitHub owner: ' value || return 1
            [[ -n "$value" && "$value" != 0 ]] || return 1
            if valid_owner "$value"; then PROMPT_VALUE="$value"; return 0; fi
            echo 'Invalid username.'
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
        *) message "GitHub API: HTTP error $code for $owner/$repo"; return 1 ;;
    esac
}

create_repo() {
    local owner="$1" repo="$2" code visibility
    if [[ "${owner,,}" != "${GIT_USER,,}" ]]; then
        message "Repository $owner/$repo not found or inaccessible."
        echo 'Automatic creation is limited to your own GitHub account.'
        return 1
    fi
    code=$(curl -sS --connect-timeout 15 --max-time 60 -o "$WORK/user.response" -w '%{http_code}' --config "$API_CFG" https://api.github.com/user) || return 1
    local login
    login=$(jq -r '.login // empty' "$WORK/user.response") || return 1
    [[ "$code" == 200 && "${login,,}" == "${owner,,}" ]] || { message 'Token does not match the requested account.'; return 1; }
    while true; do
        echo
        echo "Repository $owner/$repo missing (or inaccessible) on GitHub."
        echo 'Check the account and token permissions before creating a repository.'
        echo
        echo '1) Create a PUBLIC repository on my account'
        echo '2) Create a PRIVATE repository on my account'
        echo
        echo '0) Cancel (or Enter)'
        echo
        read -r -p 'Choice: ' visibility || return 1
        case "$visibility" in
            1) visibility=false; break ;;
            2) visibility=true; break ;;
            0|"") return 1 ;;
            *) echo 'Invalid choice. No repository created.' ;;
        esac
    done
    jq -n --arg name "$repo" --argjson private "$visibility" \
        '{name:$name,private:$private,auto_init:false}' > "$WORK/create.json" || return 1
    code=$(curl -sS --connect-timeout 15 --max-time 60 -o "$WORK/create.response" -w '%{http_code}' \
        --config "$API_CFG" -X POST -H 'Content-Type: application/json' \
        --data-binary "@$WORK/create.json" 'https://api.github.com/user/repos') || return 1
    if [[ "$code" != 201 ]]; then
        message "Creation failed (HTTP $code). Check token permissions."
        return 1
    fi
    echo "Repository created: $owner/$repo"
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
        echo 'No changes: checking remote repository.'
        verify_remote "$target" "$branch"
        return $?
    fi
    git -C "$target" commit -qm 'Update app' || return 1
    git -C "$target" push origin "HEAD:refs/heads/$branch" || return 1
    verify_remote "$target" "$branch"
}

run_upload() {
    local src="$1" owner="$2" repo="$3" mode="$4" state created=no
    valid_owner "$owner" && valid_name "$repo" || { echo "Invalid account/repository: $owner/$repo"; return 1; }
    [[ -d "$src" && ! -L "$src" ]] || return 1
    if [[ -n "$(find "$src" -name .git -prune -o -type l -print -quit)" ]]; then
        echo "Symbolic links not supported: source kept."; return 1
    fi
    if [[ -z "$(find "$src" -name .git -prune -o -type f -print -quit)" ]]; then
        echo "Empty source: $repo. Nothing uploaded, copy kept."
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
        printf '%s : %d item(s)\n' "${d#"$DATA"/}" "$count"
    done
}

confirm_batch() {
    local type="$1" mode="$2" answer title
    clear 2>/dev/null || true
    if [[ "$type" == MANUAL ]]; then
        title='Upload Repository (manual)'
    elif [[ "$type" == ALL ]]; then
        title='Upload ALL'
    else
        title="Upload $type / $mode"
    fi
    echo "$title"
    printf '%*s\n' "${#title}" '' | tr ' ' '-'
    echo
    echo "Account: $GIT_USER"
    echo
    if [[ "$type" == MANUAL ]]; then
        printf 'Source : %s\nRepository: %s\n\n' "$3" "$4"
    elif [[ "$type" == ALL ]]; then
        echo 'Pending items:'
        show_queue_counts
        echo
    fi
    if [[ "$mode" == GLOBAL || "$mode" == ALL || "$type" == ZIPS ]]; then
        echo 'WARNING:'
    fi
    if [[ "$mode" == GLOBAL || "$mode" == ALL ]]; then
        [[ "$mode" == ALL ]] && echo 'GLOBAL :'
        [[ "$type" == ZIPS ]] && echo 'Uploads the entire ZIP contents.'
        echo 'Replaces all repository contents,'
        echo 'including README.'
        echo "Git history is preserved."
    fi
    if [[ "$mode" == APPS || "$mode" == ALL ]]; then
        if [[ "$type" == REPOS || "$type" == ALL ]]; then
            [[ "$mode" == ALL ]] && printf '\nREPOS / APPS :\n'
            echo 'Replaces only the application folder'
            echo "in the repository."
            echo 'The root README is preserved.'
        fi
        if [[ "$type" == ZIPS || "$type" == ALL ]]; then
            [[ "$mode" == ALL ]] && printf '\nZIPS / APPS :\n'
            echo "Automatically detects the application."
            echo 'Replaces the entire repository,'
            echo 'including README.'
            echo "Git history is preserved."
        fi
    fi
    echo
    echo '1) Confirm upload'
    echo
    echo '0) Cancel (or Enter)'
    echo
    while true; do
        read -r -p 'Choice: ' answer || return 1
        case "$answer" in
            1) return 0 ;;
            0|"") echo 'Upload canceled.'; return 1 ;;
            *) echo 'Invalid choice: 1 to upload, 0 or Enter to cancel.' ;;
        esac
    done
}
batch_repos() {
    local mode="$1" directory item repo app source found=0
    directory="$UPLOAD/$mode"
    [[ -d "$directory" ]] || return 0
    for item in "$directory"/*; do
        [[ -d "$item" && ! -L "$item" ]] || continue
        found=1
        source="$item"
        if [[ "$mode" == APPS ]]; then
            app=$(app_root "$item")
            if [[ -z "$app" ]]; then
                echo '[ERROR] Application missing or ambiguous, folder kept.'
                ((FAIL+=1)); continue
            fi
            if [[ "$app" != "$item" ]] && [[ -n "$(find "$item" -type f ! -path "$app/*" ! -name README.md -print -quit)" ]]; then
                echo '[ERROR] Files outside application, folder kept.'
                ((FAIL+=1)); continue
            fi
            source="$app"
        fi
        repo=$(basename "$source")
        printf '\n=== %s : %s ===\n' "$mode" "$repo"
        if run_upload "$source" "$GIT_USER" "$repo" "$mode"; then
            if rm -rf -- "$item"; then
                echo "[OK] $repo : uploaded and removed from REPOS_UPLOAD"
                ((OK+=1))
            else
                echo "[ERROR] $repo : upload OK, cleanup failed"
                ((FAIL+=1))
            fi
        else
            echo "[ERROR] $repo : copy kept"
            ((FAIL+=1))
        fi
    done
    if (( ! found )); then echo "No folders in REPOS_UPLOAD/$mode"; fi
}

# Find the unique shallowest application, ignoring nested sub-applications.
app_root() {
    find "$1" -type d -name '*_android' -prune -print | awk '{n=gsub(/\//,"/"); if (!seen || n<min) {min=n; best=$0; count=1; seen=1} else if(n==min) count++} END {if(count==1) print best}'
}

# Only discard enclosing directories that contain nothing else.
app_publish_root() {
    local base="$1" app="$2" parent current entry
    parent=$(dirname "$app")
    current="$parent"
    while [[ "$current" != "$base" ]]; do
        entry="$current"
        current=$(dirname "$current")
        if [[ -n "$(find "$current" -mindepth 1 -maxdepth 1 ! -path "$entry" -print -quit)" ]]; then
            return 1
        fi
    done
    printf '%s' "$parent"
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
            echo '[ERROR] Invalid ZIP or extraction failed, archive kept.'
            rm -rf -- "$extraction"; EXTRACTION=""; ((FAIL+=1)); continue
        fi
        if [[ -n "$(find "$extraction" -type l -print -quit)" ]]; then
            echo '[ERROR] Symbolic links in ZIP: archive kept.'
            rm -rf -- "$extraction"; EXTRACTION=""; ((FAIL+=1)); continue
        fi
        publish_root="$extraction"
        if [[ "$mode" == APPS ]]; then
            app=$(app_root "$extraction")
            if [[ -z "$app" ]]; then
                echo '[ERROR] Application missing or ambiguous, ZIP kept.'
                rm -rf -- "$extraction"; EXTRACTION=""; ((FAIL+=1)); continue
            fi
            repo=$(basename "$app")
            if ! publish_root=$(app_publish_root "$extraction" "$app"); then
                echo '[ERROR] Wrapper contains other files, ZIP kept.'
                rm -rf -- "$extraction"; EXTRACTION=""; ((FAIL+=1)); continue
            fi
        else
            repo=$(zip_name_global "$item")
        fi
        echo "Target repository: $GIT_USER/$repo"
        if run_upload "$publish_root" "$GIT_USER" "$repo" GLOBAL; then
            if rm -f -- "$item"; then
                echo "[OK] $repo : ZIP uploaded and removed"
                ((OK+=1))
            else
                echo "[ERROR] $repo : upload OK, ZIP not removed"
                ((FAIL+=1))
            fi
        else
            echo "[ERROR] $repo : ZIP kept"
            ((FAIL+=1))
        fi
        rm -rf -- "$extraction"
        EXTRACTION=""
    done
    if (( ! found )); then echo "No ZIP files in ZIPS_UPLOAD/$mode"; fi
}

summary() {
    echo
    printf 'Summary: %d succeeded, %d failed.\n' "$OK" "$FAIL"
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
        echo '0) Back (or Enter)'
        echo
        read -r -p 'Choice: ' choice || return
        case "$choice" in
            1) selected=GLOBAL ;;
            2) selected=APPS ;;
            3) selected=ALL ;;
            0|"") return ;;
            *) message 'Invalid choice.'; pause; continue ;;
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
    echo "Owner: $owner"
    echo
    prompt_required_name 'Repository Name' || return
    repo="$PROMPT_VALUE"
    while true; do
        clear 2>/dev/null || true
        echo 'Download Repository - Destination'
        echo '---------------------------------'
        echo
        echo "Repository: $owner/$repo"
        echo 'Destination : REPOS_DOWNLOAD/'
        echo
        echo '1) Use repository name as folder name'
        echo '2) Choose another folder name'
        echo
        echo '0) Back (or Enter)'
        echo
        read -r -p 'Choice: ' choice || return
        case "$choice" in
            1) folder="$repo"; break ;;
            2)
                echo
                prompt_required_name 'Folder name' || return
                folder="$PROMPT_VALUE"; break ;;
            0|"") return ;;
            *) message 'Invalid choice.'; pause ;;
        esac
    done
    if [[ -e "$DOWNLOAD/$folder" ]]; then
        message "This folder already exists: REPOS_DOWNLOAD/$folder"; pause; return
    fi
    clear 2>/dev/null || true
    echo 'Confirm Download'
    echo '---------------------'
    echo
    echo "Repository: $owner/$repo"
    echo "Destination : REPOS_DOWNLOAD/$folder"
    echo
    echo '1) Confirm download'
    echo
    echo '0) Cancel (or Enter)'
    echo
    while true; do
        read -r -p 'Choice: ' choice || return
        case "$choice" in
            1) break ;;
            0|"") return ;;
            *) echo 'Invalid choice.' ;;
        esac
    done
    work_new || { message 'Unable to prepare TEMP.'; pause; return; }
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
                message 'Download failed: repository missing, private or network unavailable.'
                work_clean; pause; return
            }
        else
            message 'Download failed: repository not found, private or network unavailable.'
            echo 'Saved GitHub configuration has not been changed.'
            work_clean; pause; return
        fi
    fi
    if [[ -e "$DOWNLOAD/$folder" ]]; then
        message 'Destination no longer available: no folder overwritten.'
        work_clean; pause; return
    fi
    # Android shared storage does not always support git metadata; keep the files.
    rm -rf -- "$WORK/download/.git"
    local staged="$DOWNLOAD/.download.$folder.$$"
    if cp -a "$WORK/download" "$staged" && mv -nT "$staged" "$DOWNLOAD/$folder" && [[ ! -e "$staged" ]]; then
        message "Downloaded: REPOS_DOWNLOAD/$folder"
    else
        rm -rf -- "$staged"
        message 'Download copy failed. No incomplete folder kept.'
    fi
    work_clean
    pause
}

manual_upload() {
    local owner repo folder
    need_tools git jq curl || { pause; return; }
    need_account || { pause; return; }
    choose_owner 'Upload Repository (manual)' || return
    owner="$PROMPT_VALUE"
    clear 2>/dev/null || true
    echo 'Upload Repository (manual)'
    echo '-------------------------'
    echo
    printf 'Authenticated account: %s\n' "$GIT_USER"
    printf 'Repository owner : %s\n' "$owner"
    echo
    prompt_required_name 'Repository Name' || return
    repo="$PROMPT_VALUE"
    clear 2>/dev/null || true
    echo 'Upload Repository - Local Folder'
    echo '---------------------------------'
    echo
    echo 'Folder in Android storage.'
    echo 'Enter its relative path (spaces allowed).'
    echo
    read -r -p 'Local Folder Name : ' folder || return
    [[ -n "$folder" && "$folder" != 0 && "$folder" != /* ]] || return
    local resolved shared_real
    shared_real=$(realpath "$SHARED") || return
    resolved=$(realpath -e "$SHARED/$folder") || { message 'Folder not found.'; pause; return; }
    [[ "$resolved" == "$shared_real/"* && "$resolved" != "$shared_real/push2git_data" && "$resolved" != "$shared_real/push2git_data/"* ]] || { message 'Folder not allowed.'; pause; return; }
    if [[ "$SHARED/$folder" == "$DATA" || "$folder" == push2git_data ]]; then
        message 'Uploading push2git_data is forbidden (personal token).'; pause; return
    fi
    if [[ ! -d "$SHARED/$folder" || -L "$SHARED/$folder" ]]; then
        message "Local folder not found: $SHARED/$folder"; pause; return
    fi
    confirm_batch MANUAL GLOBAL "$SHARED/$folder" "$owner/$repo" || return
    if run_upload "$SHARED/$folder" "$owner" "$repo" GLOBAL; then
        message 'Upload successful. Original folder kept.'
    else
        message 'Upload failed. Original folder kept.'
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
            echo 'Storage unavailable: use option 9 (Setup / Update).'
            echo
        fi
        echo
        echo '1) GitHub Account / Configuration'
        echo '2) Download Repository'
        echo '3) Upload / Replace Repo (manual)'
        echo '5) Upload REPOS'
        echo '6) Upload ZIPS'
        echo '7) Upload ALL'
        echo '9) Setup / Update'
        echo
        echo '0) Exit (or Enter)'
        echo
        read -r -p 'Choice: ' choice || break
        case "$choice" in
            1) config_menu ;;
            2) download_repo ;;
            3) manual_upload ;;
            5) upload_menu REPOS ;;
            6) upload_menu ZIPS ;;
            7) upload_everything ;;
            9) bash "$APP_DIR/push2git_setup.sh" ;;
            0|"") break ;;
            *) message 'Invalid choice.'; pause ;;
        esac
    done
}

main "$@"
