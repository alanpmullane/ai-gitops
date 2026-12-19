#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
CONFIG_FILE="${PROJECT_ROOT}/config/gitops.yaml"
STATE_DIR="$(pwd)/.gitops"
STATE_FILE="${STATE_DIR}/state.json"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_step() { echo -e "${BLUE}[STEP]${NC} $1"; }

get_config() {
    local key="$1"
    local default="${2:-}"
    if [[ -f "$CONFIG_FILE" ]]; then
        grep -E "^\s*${key}:" "$CONFIG_FILE" 2>/dev/null | head -1 | sed 's/.*:\s*//' | tr -d '"' | tr -d "'" || echo "$default"
    else
        echo "$default"
    fi
}

get_remote_url() {
    if git remote get-url origin &>/dev/null; then
        git remote get-url origin
    else
        echo ""
    fi
}

get_base_branch() {
    local config_branch
    config_branch=$(get_config "repository.base_branch" "")
    
    if [[ -n "$config_branch" ]]; then
        echo "$config_branch"
    elif git rev-parse --verify main &>/dev/null; then
        echo "main"
    elif git rev-parse --verify master &>/dev/null; then
        echo "master"
    else
        echo "main"
    fi
}

init_state() {
    mkdir -p "$STATE_DIR"
    if [[ ! -f "$STATE_FILE" ]]; then
        echo '{"last_run":"","current_branch":"","last_commit":"","pr_number":null,"pending_changes":false}' > "$STATE_FILE"
    fi
}

update_state() {
    local key="$1"
    local value="$2"
    if command -v jq &>/dev/null; then
        jq ".${key} = ${value}" "$STATE_FILE" > "${STATE_FILE}.tmp" && mv "${STATE_FILE}.tmp" "$STATE_FILE"
    fi
}

check_git_repo() {
    if git rev-parse --git-dir &>/dev/null; then
        return 0
    fi

    log_warn "Not a git repository"
    log_step "Initializing git repository"
    git init

    if ! git remote get-url origin &>/dev/null; then
        log_warn "No remote configured"
        log_warn "Run 'git remote add origin git@github.com:username/repo.git' to add remote"
    fi

    return 0
}

check_auth() {
    local ssh_key_path
    ssh_key_path=$(get_config "authentication.ssh_key_path" "~/.ssh/id_ed25519")
    ssh_key_path="${ssh_key_path/#\~/$HOME}"

    if [[ ! -f "$ssh_key_path" ]]; then
        log_warn "SSH key not found at $ssh_key_path"
        log_warn "Ensure SSH key is configured: ssh-add ~/.ssh/id_ed25519"
    fi
}

get_current_branch() {
    git branch --show-current
}

create_feature_branch() {
    local description="$1"
    local base_branch
    base_branch=$(get_base_branch)

    local branch_prefix
    branch_prefix=$(get_config "branch.prefix" "feature")
    local sanitized_desc
    sanitized_desc=$(echo "$description" | tr '[:upper:]' '[:lower:]' | tr ' ' '-' | tr -cd 'a-z0-9-/' | tr -s '-')
    local branch_name="${branch_prefix}/${sanitized_desc}"

    if git rev-parse --verify "$branch_name" &>/dev/null; then
        log_warn "Branch '$branch_name' already exists locally, checking it out"
        git checkout "$branch_name" || {
            log_error "Failed to checkout branch $branch_name"
            exit 1
        }
    else
        bash "${SCRIPT_DIR}/create-branch.sh" "$description" --base "$base_branch" > /dev/null 2>&1
        local exit_code=$?

        if [[ $exit_code -ne 0 ]]; then
            log_error "Failed to create branch: $branch_name"
            exit 1
        fi
    fi

    update_state "current_branch" "\"$branch_name\""
}

generate_branch_name_from_description() {
    local description="$1"
    local branch_prefix
    branch_prefix=$(get_config "branch.prefix" "feature")
    local sanitized_desc
    sanitized_desc=$(echo "$description" | tr '[:upper:]' '[:lower:]' | tr ' ' '-' | tr -cd 'a-z0-9-/' | tr -s '-')
    echo "${branch_prefix}/${sanitized_desc}"
}

commit_changes() {
    local message="${1:-}"

    bash "${SCRIPT_DIR}/commit-changes.sh" "$message"
}

push_changes() {
    local current_branch
    current_branch=$(get_current_branch)

    if ! git remote get-url origin &>/dev/null; then
        log_warn "No remote 'origin' configured"
        log_warn "Pipeline cannot push without a remote repository"
        log_warn "Add remote with: git remote add origin git@github.com:username/repo.git"
        return 0
    fi

    log_step "Pushing branch to remote"
    
    if git push -u origin "$current_branch" 2>&1; then
        log_info "Pushed: origin/$current_branch"
    else
        log_warn "Failed to push to remote"
        log_warn "Ensure remote repository exists and SSH is configured"
        log_warn "Run: ssh -T git@github.com"
    fi
}

create_pull_request() {
    local current_branch
    current_branch=$(get_current_branch)

    local base_branch
    base_branch=$(get_base_branch)

    if ! git remote get-url origin &>/dev/null; then
        log_warn "No remote configured - cannot create pull request"
        log_warn "Add remote with: git remote add origin git@github.com:username/repo.git"
        log_warn "Push branch first: git push -u origin $current_branch"
        return 0
    fi

    log_step "Creating pull request"

    local pr_url
    local tmpfile
    local exit_code
    tmpfile=$(mktemp)
    
    bash "${SCRIPT_DIR}/create-pr.sh" --base "$base_branch" >"$tmpfile" 2>&1 || exit_code=$?
    pr_output=$(cat "$tmpfile")
    rm -f "$tmpfile"
    
    if [[ $exit_code -ne 0 ]]; then
        log_warn "Failed to create pull request"
        echo "$pr_output" >&2
        return 0
    fi

    pr_url=$(echo "$pr_output" | grep -E "^https://github.com/" | head -1)
    log_info "Created PR: $pr_url"
}

cleanup_after_pipeline() {
    local base_branch
    base_branch=$(get_base_branch)

    log_info "Discarding uncommitted state file changes"
    git restore --staged .gitops/state.json 2>/dev/null || true
    git restore .gitops/state.json 2>/dev/null || true

    log_step "Returning to $base_branch branch"
    if git checkout "$base_branch" 2>/dev/null; then
        log_info "Returned to $base_branch"
    else
        log_warn "Could not checkout $base_branch due to uncommitted changes"
        log_warn "Discarding all local changes and retrying"
        git checkout --force "$base_branch" 2>/dev/null || {
            log_warn "Could not checkout $base_branch, staying on current branch"
            log_warn "Reason: branch does not exist or other error"
        }
    fi
}

main() {
    log_info "Starting GitOps Pipeline"

    init_state
    check_git_repo
    check_auth

    local description="${1:-new-feature}"

    create_feature_branch "$description"
    commit_changes
    push_changes
    create_pull_request

    update_state "last_run" "\"$(date -Iseconds)\""
    update_state "pending_changes" "false"

    log_info "GitOps pipeline completed successfully"

    cleanup_after_pipeline
}

main "$@"
