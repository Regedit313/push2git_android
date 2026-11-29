# push2git_android

Termux application for downloading GitHub repositories and uploading folders or ZIP archives.

## Installation

The ZIP contains `push2git_android/` with:
- `push2git.sh`: main menu
- `push2git_setup.sh`: dependency installation and storage initialization
- `push2git_termuxshortcut.sh`: Termux:Widget shortcut

Install using zip2app. Data folders are automatically (re)created at startup and whenever you return to the menu. Run option 9 for dependencies and storage permissions, then configure your account in option 1.

## Persistent data

`~/storage/shared/push2git_data/` contains:
- `push2git.json`: `github_username`, `github_email`, `github_token` (plain text)
- `REPOS_UPLOAD/GLOBAL/`: repository folders to replace in full
- `REPOS_UPLOAD/APPS/`: application folders intended for their matching subfolder
- `ZIPS_UPLOAD/GLOBAL/`: generic repository ZIPs; ZIP name without `.zip` = repository name
- `ZIPS_UPLOAD/APPS/`: application ZIPs; unique shallowest main `*_android` folder = repository name
- `REPOS_DOWNLOAD/`: downloaded repositories
- `TEMP/`: temporary extraction; Git uses `~/.push2git-work/`

ZIPs are uploaded with their full repository structure (including README). In ZIP GLOBAL mode, the entire directory structure is preserved, including folders named after the ZIP or with `-main` and `-master` suffixes. In ZIP APPS mode, successive wrappers containing only the next folder are removed regardless of their names. The parent of the main application folder becomes the published root (including README). A wrapper containing other items is rejected and the ZIP is kept. REPOS APPS also detects the main application folder but retains its behavior of replacing only the remote application subfolder.

## Commands

1. Configure your GitHub username, commit email and token independently, with help and direct GitHub links. Each field can be changed without re-entering the others. Option 5 in this configuration menu displays: https://github.com , https://github.com/settings/emails , https://github.com/settings/tokens .
2. Download a public repository from any owner into `REPOS_DOWNLOAD`, without changing the JSON. Explicitly choose `1) Use my GitHub username` or `2) Other GitHub owner`, then the repository name and destination. The download is prepared in private Termux storage and the copy saved in `REPOS_DOWNLOAD` contains no `.git` folder. Private repositories accessible with the configured token can also be downloaded.
3. Manually upload the contents of an Android storage folder, replacing the entire GitHub repository root. The repository owner can be your account (`1`) or another account (`2`) if your token has permission to upload there. The JSON is unchanged. The local folder is never deleted.
5. Batch upload folders from `REPOS_UPLOAD`: GLOBAL, APPS, ALL.
6. Batch upload archives from `ZIPS_UPLOAD`: GLOBAL, APPS, ALL.
7. Upload all pending folders and ZIPs.
9. Setup / Update.

Missing repositories can be created as public or private after confirmation. Upload folders and ZIPs are deleted only after a successful upload. If an upload fails, the item remains available.

**Warning:** GLOBAL and ZIP modes replace the remote repository contents with the source contents, on the default branch (or `main` for an empty repository), without force pushing. Old files absent from the source are deleted, but history is preserved. REPOS APPS preserves root files (including README) and replaces only the application subfolder, on the existing repository's default branch (or `main` if empty).

GitHub configuration requires a token with repository access and the appropriate permissions to create repositories. Do not share `push2git.json`: it contains the token in plain text.

## Navigation

In every menu, `0` or Enter returns to the previous menu (and exits from the main menu). In required fields, `0` or Enter cancels. Repository owner selection is explicit and never changes the JSON. Every upload or download requires explicit confirmation (`1`), and Enter starts no operation. An unreadable or invalid JSON file is not automatically overwritten.

## Reminders

Missing GitHub repositories can be created automatically only under **your own account**, after confirming public or private visibility. A missing or inaccessible third-party repository is not created. GLOBAL and ZIP uploads replace files but preserve history. Always test on a test repository first.

Setup and every Git operation ensure `safe.directory=*` is present in the global configuration, consistent with the original behavior. This option disables Git's ownership check.
