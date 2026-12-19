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

# Get config value
get_config() {
    local key="$1"
    local default="${2:-}"
    if [[ -f "$CONFIG_FILE" ]]; then
        grep -E "^\s*${key}:" "$CONFIG_FILE" 2>/dev/null | head -1 | sed 's/.*:\s*//' | tr -d '"' | tr -d "'" || echo "$default"
    else
        echo "$default"
    fi
}

# Generate commit message from changes
generate_commit_message() {
    local commit_type="$1"
    local scope="$2"
    local description="$3"

    local message_template
    message_template=$(get_config "pipeline.message_template" "{prefix}: {description}")

    local message="$message_template"
    message="${message//\{prefix\}/$commit_type}"
    message="${message//\{description\}/$description}"

    if [[ -n "$scope" ]]; then
        message="$message ($scope)"
    fi

    echo "$message"
}

# Detect scope from changed files
detect_scope() {
    local changes="$1"

    # Extract directory from first changed file
    local first_file
    first_file=$(echo "$changes" | head -1 | awk '{print $NF}')

    # Get first directory component
    echo "$first_file" | cut -d'/' -f1
}

# Get changed files summary
get_changes_summary() {
    local status_output
    status_output=$(git status --short)

    local added=0 modified=0 deleted=0

    while IFS= read -r line; do
        case "$line" in
            A\ *|??\ *) ((added++)) || true ;;
            M\ *| M\ *) ((modified++)) || true ;;
            D\ *| D\ *) ((deleted++)) || true ;;
        esac
    done <<< "$status_output"

    echo "Added: $added, Modified: $modified, Deleted: $deleted"
}

# Commit changes
commit_changes() {
    local custom_message="$1"
    local commit_type="${2:-}"
    local scope="${3:-}"

    # Stage all changes
    git add -A

    # Check if there are changes
    if ! git diff --cached --quiet; then
        # Auto-detect commit type if not specified
        if [[ -z "$commit_type" ]]; then
            commit_type=$(get_config "pipeline.commit_message_prefix" "feat")
        fi

        # Generate description from branch name if not provided
        local description="$custom_message"
        if [[ -z "$description" ]]; then
            local branch_name
            branch_name=$(git branch --show-current)
            description=$(echo "$branch_name" | sed 's/^[^\/]*\///' | sed 's/-/ /g' | sed 's/\b\(.\)/\u\1/g')
        fi

        # Auto-detect scope if not specified
        if [[ -z "$scope" ]]; then
            local changes
            changes=$(git diff --cached --name-only)
            scope=$(detect_scope "$changes")
        fi

        # Generate commit message
        local message
        message=$(generate_commit_message "$commit_type" "$scope" "$description")

        # Create commit
        git commit -m "$message"

        log_info "Committed: $message"
        get_changes_summary
    else
        log_warn "No changes to commit"
    fi
}

# Show help
show_help() {
    echo "Usage: $0 [OPTIONS] [MESSAGE]"
    echo
    echo "Commit staged changes with GitOps conventions"
    echo
    echo "Arguments:"
    echo "  MESSAGE      Custom commit message (optional)"
    echo
    echo "Options:"
    echo "  --type TYPE  Commit type: feat, fix, docs, style, refactor, test, chore"
    echo "  --scope SCOPE Commit scope (e.g., src, config, api)"
    echo "  -h, --help   Show this help message"
    echo
    echo "Examples:"
    echo "  $0                           # Auto-generate message from branch"
    echo "  $0 --type feat               # Use feat prefix"
    echo "  $0 \"Add new feature\"         # Custom message"
    echo "  $0 --type feat --scope api   # With type and scope"
}

# Main
main() {
    local custom_message=""
    local commit_type=""
    local scope=""

    while [[ $# -gt 0 ]]; do
        case $1 in
            --type)
                commit_type="$2"
                shift 2
                ;;
            --scope)
                scope="$2"
                shift 2
                ;;
            -h|--help)
                show_help
                exit 0
                ;;
            *)
                custom_message="$1"
                shift
                ;;
        esac
    done

    # Check if in git repo
    if ! git rev-parse --git-dir &>/dev/null; then
        log_warn "Not a git repository"
        exit 1
    fi

    commit_changes "$custom_message" "$commit_type" "$scope"
}

main "$@"
