#!/usr/bin/env bash
# git-auth.sh - shared auth helpers for git-backup-control scripts.
# Source this file, do not execute it.
#
# Provides:
#   gssh_init WORKDIR     set up Codeup SSH key + pinned known_hosts and
#                         export GIT_SSH_COMMAND (no-op for file:// sources)
#   ghttp_init WORKDIR    write a 0600 credential-store file for the GitHub
#                         installation token and define ggit() which applies
#                         it (no-op for non-https targets)
#   ghttp_cleanup         remove the credential file
#
# Environment used:
#   CODEUP_SSH_PRIVATE_KEY  Codeup read-only SSH private key (PEM, ed25519)
#   GH_TOKEN                GitHub App installation token (short-lived)
#
# Security rules honoured here:
#   - secrets are never echoed, logged, or embedded in URLs
#   - credential store file lives in a 0700 workdir, removed on exit
#   - SSH uses StrictHostKeyChecking=yes with the pinned known_hosts file

# apply GIT_BACKUP_SSH_COMMAND when set (advanced multi-host override:
# caller supplies a COMPLETE ssh command with its own pinned
# UserKnownHostsFile(s); StrictHostKeyChecking must be `yes`)
gssh_apply_override() {
    if [ -n "${GIT_BACKUP_SSH_COMMAND:-}" ]; then
        export GIT_SSH_COMMAND="$GIT_BACKUP_SSH_COMMAND"
        export GIT_TERMINAL_PROMPT=0
        return 0
    fi
    return 1
}

gssh_init() {
    local workdir="$1" src="$2"
    gssh_apply_override && return 0
    case "$src" in
        file://*|/*)
            unset GIT_SSH_COMMAND
            return 0
            ;;
    esac
    if [ -z "${CODEUP_SSH_PRIVATE_KEY:-}" ]; then
        echo "FATAL: CODEUP_SSH_PRIVATE_KEY is not set" >&2
        return 1
    fi
    local kh="${GIT_BACKUP_KNOWN_HOSTS:-${CONFIG_DIR}/known_hosts.codeup}"
    if [ ! -s "$kh" ]; then
        echo "FATAL: pinned known_hosts file missing or empty: $kh" >&2
        return 1
    fi
    local keyfile="$workdir/.id_codeup"
    printf '%s\n' "$CODEUP_SSH_PRIVATE_KEY" > "$keyfile"
    chmod 600 "$keyfile"
    local known="$workdir/.known_hosts"
    cp "$kh" "$known"
    chmod 600 "$known"
    export GIT_SSH_COMMAND="ssh -i $keyfile -o IdentitiesOnly=yes \
-o UserKnownHostsFile=$known -o StrictHostKeyChecking=yes \
-o BatchMode=yes -o ConnectTimeout=30"
    export GIT_TERMINAL_PROMPT=0
    return 0
}

CRED_FILE=""

ghttp_init() {
    local workdir="$1" tgt="$2"
    case "$tgt" in
        https://*|http://*)
            ;;
        *)
            return 0
            ;;
    esac
    if [ -z "${GH_TOKEN:-}" ]; then
        echo "FATAL: GH_TOKEN is not set for https target" >&2
        return 1
    fi
    CRED_FILE="$workdir/.git-credentials"
    umask 077
    printf 'https://x-access-token:%s@github.com\n' "$GH_TOKEN" \
        > "$CRED_FILE"
    chmod 600 "$CRED_FILE"
}

# git with github token credential helper applied.
# ORDER MATTERS: the empty-value entry resets any inherited helper list
# FIRST, then our store helper is appended. (The reverse order wipes our
# own helper -- a bug that only manifests on the real https+token path,
# caught on the first Actions run 2026-12-20.)
ggit() {
    if [ -n "$CRED_FILE" ]; then
        git -c "credential.helper=" \
            -c "credential.helper=store --file=$CRED_FILE" "$@"
    else
        git "$@"
    fi
}

ghttp_cleanup() {
    if [ -n "$CRED_FILE" ] && [ -f "$CRED_FILE" ]; then
        rm -f "$CRED_FILE"
    fi
}
