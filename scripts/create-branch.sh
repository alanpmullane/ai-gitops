#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
CONFIG_FILE="${PROJECT_ROOT}/config/gitops.yaml"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }

get_config() {
    local key="$1"
    local default="${2:-}"
    if [[ -f "$CONFIG_FILE" ]]; then
        grep -E "^\s*${key}:" "$CONFIG_FILE" 2>/dev/null | head -1 | sed 's/.*:\s*//' | tr -d '"' | tr -d "'" || echo "$default"
    else
        echo "$default"
    fi
}

sanitize_branch_name() {
    local name="$1"
    echo "$name" | tr '[:upper:]' '[:lower:]' | tr ' ' '-' | tr -cd 'a-z0-9-/' | tr -s '-'
}

generate_branch_name() {
    local description="$1"

    local branch_prefix
    branch_prefix=$(get_config "branch.prefix" "feature")

    local name_format
    name_format=$(get_config "branch.name_format" "{prefix}/{description}")

    local sanitized_desc
    sanitized_desc=$(sanitize_branch_name "$description")

    local branch_name="$name_format"
    branch_name="${branch_name//\{prefix\}/$branch_prefix}"
    branch_name="${branch_name//\{description\}/$sanitized_desc}"

    local max_length
    max_length=$(get_config "branch.max_length" "50")

    if [[ ${#branch_name} -gt $max_length ]]; then
        branch_name="${branch_name:0:$max_length}"
    fi

    echo "$branch_name"
}

branch_exists() {
    local branch="$1"
    git rev-parse --verify "$branch" &>/dev/null
}

create_branch() {
    local description="$1"
    local base_branch="${2:-}"
    local output_only="${3:-false}"

    if [[ -z "$base_branch" ]]; then
        base_branch=$(get_config "repository.base_branch" "main")
    fi

    local branch_name
    branch_name=$(generate_branch_name "$description")

    if branch_exists "$branch_name"; then
        if [[ "$output_only" != "true" ]]; then
            log_warn "Branch '$branch_name' already exists locally"
        fi
        echo "$branch_name"
        return 0
    fi

    if git remote get-url origin &>/dev/null; then
        if git ls-remote --heads origin "$branch_name" 2>/dev/null | grep -q "$branch_name"; then
            if [[ "$output_only" != "true" ]]; then
                log_warn "Branch '$branch_name' already exists on remote"
            fi
            return 1
        fi

        if [[ "$output_only" != "true" ]]; then
            log_info "Fetching $base_branch from remote..."
        fi
        if git fetch origin "$base_branch" 2>/dev/null; then
            if [[ "$output_only" != "true" ]]; then
                log_info "Creating branch from origin/$base_branch..."
            fi
            git checkout -b "$branch_name" "origin/$base_branch"
        else
            if [[ "$output_only" != "true" ]]; then
                log_warn "Could not fetch from remote, creating from local $base_branch"
            fi
            if git rev-parse --verify "$base_branch" &>/dev/null; then
                git checkout -b "$branch_name" "$base_branch"
            else
                if [[ "$output_only" != "true" ]]; then
                    log_warn "Local $base_branch not found, creating orphan branch"
                fi
                git checkout --orphan "$branch_name"
            fi
        fi
    else
        if [[ "$output_only" != "true" ]]; then
            log_warn "No remote configured, creating branch from local $base_branch"
        fi
        if git rev-parse --verify "$base_branch" &>/dev/null; then
            git checkout -b "$branch_name" "$base_branch"
        else
            if [[ "$output_only" != "true" ]]; then
                log_warn "Local $base_branch not found, creating orphan branch"
            fi
            git checkout --orphan "$branch_name"
        fi
    fi

    if [[ "$output_only" != "true" ]]; then
        log_info "Created branch: $branch_name"
    fi
    echo "$branch_name"
}

main() {
    local description=""
    local base_branch=""
    local name_only=false

    while [[ $# -gt 0 ]]; do
        case $1 in
            --base)
                base_branch="$2"
                shift 2
                ;;
            --name-only)
                name_only=true
                shift
                ;;
            -h|--help)
                echo "Usage: $0 [DESCRIPTION] [OPTIONS]"
                echo
                echo "Create a new feature branch for GitOps workflow"
                echo
                echo "Arguments:"
                echo "  DESCRIPTION    Branch description (e.g., 'add-new-feature')"
                echo
                echo "Options:"
                echo "  --base BRANCH  Base branch to create from (default: main)"
                echo "  --name-only    Only output the branch name"
                echo "  -h, --help     Show this help message"
                exit 0
                ;;
            *)
                description="$1"
                shift
                ;;
        esac
    done

    if [[ -z "$description" ]]; then
        description="new-feature"
        log_warn "No description provided, using: $description"
    fi

    local branch_name
    branch_name=$(create_branch "$description" "$base_branch")

    if [[ "$name_only" == true ]]; then
        create_branch "$description" "$base_branch" "true"
    else
        create_branch "$description" "$base_branch"
        log_info "Branch ready: $branch_name"
    fi
}

main "$@"
