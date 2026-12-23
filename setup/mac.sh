#!/bin/bash
# Fuse website: one-step setup for a Mac.
#   bash -c "$(curl -fsSL https://raw.githubusercontent.com/fuse-consulting/website/main/setup/mac.sh)"
# Installs Apple's developer tools (for Git) and GitHub's official "gh" tool in the
# person's own account, signs in to GitHub, downloads the website folder and opens it
# in the Claude app. No administrator password. Safe to run again: it only does what is missing.
# FUSE_FROM_CLAUDE=1: run by Claude, without a Terminal window.

REPO="fuse-consulting/website"
DIR="${FUSE_DIR:-$HOME/fuse-website}"
BIN="$HOME/.local/bin"
PROMPT="Check that my setup works: follow .claude/skills/check-setup/SKILL.md, then tell me how to write my first request."

step() { printf '\n\033[1m[%s/6] %s\033[0m\n' "$1" "$2"; }
ok()   { printf '   \033[32mOK\033[0m  %s\n' "$1"; }
say()  { printf '   %s\n' "$1"; }
stop() {
    printf '\n\033[31mStopped: %s\033[0m\n' "$1"
    printf 'Nothing is broken. Run the same line again, or send this text to Marc-Antoine:\n'
    printf '   Mac setup, step %s: %s (macOS %s, %s)\n\n' "${STEP:-?}" "$1" "$(sw_vers -productVersion)" "$(uname -m)"
    exit 1
}
urlencode() {
    local LC_ALL=C s="$1" i c
    for (( i = 0; i < ${#s}; i++ )); do
        c="${s:i:1}"
        case "$c" in [a-zA-Z0-9.~_-]) printf '%s' "$c" ;; *) printf '%%%02X' "'$c" ;; esac
    done
}
# GitHub's answer, or nothing: "gh api" also prints its error messages as an answer
api() { local r; r=$(gh api "$@" 2>/dev/null) && printf '%s' "$r"; }
app_path() {
    local a
    for a in "/Applications/Claude.app" "$HOME/Applications/Claude.app"; do [ -d "$a" ] && { echo "$a"; return 0; }; done
    return 1
}

main() {
    [ "$(uname -s)" = "Darwin" ] || stop "this line is for a Mac. Use the Windows one"
    printf '\nFuse website setup. It takes a few minutes; the live website does not change.\n'

    # 1. Git
    STEP=1; step 1 "Git"
    if ! xcode-select -p >/dev/null 2>&1; then
        say "Apple opens a small window: click Install, then Agree."
        say "This is the longest step (often 5 to 15 minutes). Leave this window open."
        xcode-select --install >/dev/null 2>&1
        local n=0
        until xcode-select -p >/dev/null 2>&1; do
            sleep 5; n=$((n + 1)); [ $n -gt 720 ] && stop "Apple's tools are not installed after one hour"
        done
    fi
    git --version >/dev/null 2>&1 || stop "Git does not start"
    ok "$(git --version)"

    # 2. gh, GitHub's official tool
    STEP=2; step 2 "GitHub tool"
    export PATH="$BIN:$PATH"
    if [ -n "${FUSE_FORCE_GH:-}" ] || ! command -v gh >/dev/null 2>&1; then
        local tag v arch zip tmp want got
        tag=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/cli/cli/releases/latest) || stop "GitHub cannot be reached"
        tag="${tag##*/}"; v="${tag#v}"
        [ "$(uname -m)" = "arm64" ] && arch=arm64 || arch=amd64
        zip="gh_${v}_macOS_${arch}.zip"
        tmp=$(mktemp -d) || stop "no temporary folder"
        curl -fsSL -o "$tmp/$zip" "https://github.com/cli/cli/releases/download/$tag/$zip" || stop "the GitHub tool could not be downloaded"
        want=$(curl -fsSL "https://github.com/cli/cli/releases/download/$tag/gh_${v}_checksums.txt" | awk -v f="$zip" '$2 == f { print $1 }')
        got=$(shasum -a 256 "$tmp/$zip" | awk '{ print $1 }')
        [ -n "$want" ] && [ "$want" = "$got" ] || stop "the downloaded file is not the one GitHub published"
        unzip -q "$tmp/$zip" -d "$tmp" || stop "the GitHub tool could not be unpacked"
        mkdir -p "$BIN" && cp "$tmp/gh_${v}_macOS_${arch}/bin/gh" "$BIN/gh" && chmod 755 "$BIN/gh" || stop "cannot write in $BIN"
        rm -rf "$tmp"
        # So that Claude finds it too
        local rc="$HOME/.zshrc"; case "${SHELL:-}" in */bash) rc="$HOME/.bash_profile" ;; esac
        grep -qs '\.local/bin' "$rc" || printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc"
    fi
    gh --version >/dev/null 2>&1 || stop "the GitHub tool does not start"
    ok "$(gh --version | head -1)"

    # 3. The person's GitHub account
    STEP=3; step 3 "Your GitHub account"
    if ! gh auth status --hostname github.com >/dev/null 2>&1; then
        if [ -n "${FUSE_FROM_CLAUDE:-}" ]; then
            say "Open the address below, sign in to GitHub, type the code, click Authorize."
            open "https://github.com/login/device"
        else
            say "A code is copied for you. Press Enter, sign in to GitHub in the browser, paste the code, click Authorize."
        fi
        say "No GitHub account yet? Create one on that same page, it is free."
        if [ -n "${FUSE_FROM_CLAUDE:-}" ]; then
            gh auth login --hostname github.com --git-protocol https --web </dev/null 2>&1 || stop "the GitHub sign-in did not finish"
        else
            gh auth login --hostname github.com --git-protocol https --web --clipboard </dev/tty || stop "the GitHub sign-in did not finish"
        fi
    fi
    gh auth setup-git --hostname github.com || stop "Git could not be connected to GitHub"
    local login id
    login="${FUSE_LOGIN:-$(api user --jq .login)}"; [ -n "$login" ] || stop "GitHub does not say which account is signed in"
    id="${FUSE_ID:-$(api user --jq .id)}"
    ok "Signed in as $login"

    # 4. The right to edit the website
    STEP=4; step 4 "Your access to the website"
    local n=0 inv
    # FUSE_SKIP_ACCESS: automatic tests only, their account cannot be invited
    until [ -n "${FUSE_SKIP_ACCESS:-}" ] || [ "$(api "repos/$REPO" --jq '.permissions.push')" = "true" ]; do
        inv=$(api user/repository_invitations --jq ".[] | select(.repository.full_name == \"$REPO\") | .id" | head -1)
        if [ -n "$inv" ]; then
            say "Marc-Antoine's invitation is here, accepting it."
            gh api -X PATCH "user/repository_invitations/$inv" >/dev/null 2>&1
        elif [ $n -eq 0 ]; then
            say "Tell Marc-Antoine your GitHub name:  $login"
            say "He invites you, and this window continues by itself."
        fi
        sleep 6; n=$((n + 1)); [ $n -gt 600 ] && stop "account $login is not invited to $REPO yet"
    done
    ok "$login can edit the website"

    # 5. The website folder
    STEP=5; step 5 "The website folder"
    if [ -d "$DIR/.git" ]; then
        git -C "$DIR" remote get-url origin 2>/dev/null | grep -q "$REPO" || stop "$DIR already exists and is another project"
        git -C "$DIR" fetch --quiet origin || stop "the latest version could not be downloaded"
        if [ -z "$(git -C "$DIR" status --porcelain)" ] && [ "$(git -C "$DIR" branch --show-current)" = "main" ]; then
            git -C "$DIR" merge --quiet --ff-only origin/main || stop "the folder could not be updated"
        fi
    else
        [ -e "$DIR" ] && stop "$DIR already exists and is not the website"
        git clone --quiet "https://github.com/$REPO.git" "$DIR" || stop "the website could not be downloaded"
    fi
    git -C "$DIR" config user.name "$login"
    git -C "$DIR" config user.email "${id:+$id+}$login@users.noreply.github.com"
    git -C "$DIR" push --quiet --dry-run origin HEAD:refs/heads/request/setup-dry-run || stop "GitHub refuses changes from this computer"
    ok "$DIR"

    # 6. Claude
    STEP=6; step 6 "Claude"
    local link; link="claude://code/new?folder=$(urlencode "$DIR")&q=$(urlencode "$PROMPT")"
    if [ -n "${FUSE_NO_APP:-}" ]; then printf '%s\n' "$link"; ok "Ready"; return 0; fi
    if ! app_path >/dev/null; then
        say "The download page opens: install Claude in Applications, open it and sign in with your Fuse account."
        open "https://claude.com/download"
        n=0; until app_path >/dev/null; do sleep 5; n=$((n + 1)); [ $n -gt 360 ] && stop "the Claude app is not installed"; done
        open -a "$(app_path)"
        printf '   When you are signed in to Claude, press Enter here. '; read -r _ </dev/tty
    fi
    open "$link" || stop "the Claude app did not open"
    ok "Claude is open on the website folder"
    printf '\n\033[1mLast step: in Claude, press Enter to send the message already written.\033[0m\n'
    printf 'If Claude asks whether you trust the folder, say yes. You can close this window.\n\n'
}
main "$@"
