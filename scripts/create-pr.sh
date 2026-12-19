#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
CONFIG_FILE="${PROJECT_ROOT}/config/gitops.yaml"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1" >&2; }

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

# Generate PR title from branch
generate_pr_title() {
    local branch_name="$1"

    # Remove prefix and convert to title case
    local title
    title=$(echo "$branch_name" | sed 's/^[^\/]*\///' | sed 's/-/ /g' | sed 's/\b\(.\)/\u\1/g')

    echo "$title"
}

# Generate PR body from template
generate_pr_body() {
    local template_type="$1"
    local branch_name="$2"

    case "$template_type" in
        minimal)
            echo "## Changes"
            echo ""
            echo "This PR implements changes from branch: $branch_name"
            ;;
        custom)
            if [[ -f "${PROJECT_ROOT}/.github/PULL_REQUEST_TEMPLATE.md" ]]; then
                cat "${PROJECT_ROOT}/.github/PULL_REQUEST_TEMPLATE.md"
            else
                echo "## Description"
                echo ""
                echo "Please include a summary of the changes."
                echo ""
                echo "## Type of Change"
                echo ""
                echo "- [ ] Bug fix"
                echo "- [ ] New feature"
                echo "- [ ] Breaking change"
                echo "- [ ] Documentation update"
            fi
            ;;
        *)
            echo "## Description"
            echo ""
            echo "This PR implements changes from branch: $branch_name"
            echo ""
            echo "## Type of Change"
            echo ""
            echo "- [ ] Bug fix (non-breaking change which fixes an issue)"
            echo "- [ ] New feature (non-breaking change which adds functionality)"
            echo "- [ ] Breaking change (fix or feature that would cause existing functionality to not work as expected)"
            echo "- [ ] Documentation update"
            echo "- [ ] Code refinement"
            echo "- [ ] Performance improvement"
            echo ""
            echo "## Checklist"
            echo ""
            echo "- [ ] My code follows the project's style guidelines"
            echo "- [ ] I have performed a self-review of my code"
            echo "- [ ] I have commented my code where appropriate"
            echo "- [ ] My changes generate no new warnings"
            echo "- [ ] I have added tests that prove my fix/feature works"
            echo "- [ ] New and existing tests pass locally with my changes"
            ;;
    esac
}

# Check if PR already exists
pr_exists() {
    local branch="$1"
    gh pr list --head "$branch" --json number,url -q ".[0].number" &>/dev/null
}

# Get existing PR URL
get_pr_url() {
    local branch="$1"
    gh pr list --head "$branch" --json url --jq '.[0].url' 2>/dev/null
}

# Create pull request
create_pr() {
    local title="$1"
    local body="$2"
    local base_branch="$3"
    local assignees="$4"
    local labels="$5"

    local current_branch
    current_branch=$(git branch --show-current)

    # Check if PR already exists
    if pr_exists "$current_branch"; then
        local existing_url
        existing_url=$(get_pr_url "$current_branch")
        if [[ -n "$existing_url" ]]; then
            echo "$existing_url"
            return
        fi
    fi

    # Check if there are commits to push
    if ! git rev-parse --verify "origin/$current_branch" &>/dev/null; then
        echo "ERROR: Branch '$current_branch' has not been pushed to remote" >&2
        exit 1
    fi

    # Check if there are new commits between base and current branch
    # Use --no-merges and handle case where branches have no common base
    local commits_behind
    if commits_behind=$(git log --oneline --no-merges "${base_branch}..${current_branch}" 2>/dev/null | wc -l | tr -d ' '); then
        if [[ "$commits_behind" -eq 0 ]]; then
            # Check if base branch exists remotely
            if git rev-parse --verify "origin/$base_branch" &>/dev/null; then
                echo "ERROR: No new commits between '$base_branch' and '$current_branch'" >&2
                echo "ERROR: Branch may already be merged" >&2
                exit 1
            fi
            # Base branch doesn't exist remotely, allow PR creation
        fi
    else
        # git log failed, likely no common base - this is ok for new repos
        echo "WARN: No common base between branches, proceeding with PR creation" >&2
    fi

    # Create PR - gh pr create outputs URL to stdout
    local pr_url
    pr_url=$(gh pr create \
        --base "$base_branch" \
        --head "$current_branch" \
        --title "$title" \
        --body "$body" 2>&1)
    local create_exit=$?

    if [[ $create_exit -ne 0 ]]; then
        # Check if error is about no commits
        if echo "$pr_url" | grep -qi "no commits between"; then
            echo "ERROR: No new commits between '$base_branch' and '$current_branch'" >&2
            echo "ERROR: Branch may already be merged" >&2
            exit 1
        fi
        echo "ERROR: Failed to create pull request: $pr_url" >&2
        exit 1
    fi

    # Extract URL from output
    pr_url=$(echo "$pr_url" | grep -E "^https://github.com/" | head -1)
    if [[ -z "$pr_url" ]]; then
        echo "ERROR: Failed to parse PR URL from output" >&2
        exit 1
    fi

    # Add assignees if provided
    if [[ -n "$assignees" ]]; then
        IFS=',' read -ra ASSIGNEE_ARRAY <<< "$assignees"
        for assignee in "${ASSIGNEE_ARRAY[@]}"; do
            gh pr edit "$current_branch" --add-assignee "$assignee" 2>/dev/null || true
        done
    fi

    # Add labels if provided
    if [[ -n "$labels" ]]; then
        IFS=',' read -ra LABEL_ARRAY <<< "$labels"
        for label in "${LABEL_ARRAY[@]}"; do
            gh pr edit "$current_branch" --add-label "$label" 2>/dev/null || true
        done
    fi

    echo "$pr_url"
}

# Show help
show_help() {
    echo "Usage: $0 [OPTIONS]"
    echo
    echo "Create a pull request from current branch to base branch"
    echo
    echo "Options:"
    echo "  --title TITLE        PR title (auto-generated from branch if not provided)"
    echo "  --body BODY          PR description/body"
    echo "  --base BRANCH        Base branch (default: main)"
    echo "  --assignee USER      Assign user(s) (comma-separated)"
    echo "  --label LABEL        Add label(s) (comma-separated)"
    echo "  --template TYPE      PR template: default, minimal, custom"
    echo "  --draft              Create as draft PR"
    echo "  -h, --help           Show this help message"
    echo
    echo "Examples:"
    echo "  $0                                    # Auto-generate title and body"
    echo "  $0 --title \"Add new feature\"          # Custom title"
    echo "  $0 --title \"Fix bug\" --label bug      # With labels"
    echo "  $0 --assignee alice,bob --label feature"
}

# Main
main() {
    local title=""
    local body=""
    local base_branch=""
    local assignees=""
    local labels=""
    local template_type="default"
    local is_draft=false

    while [[ $# -gt 0 ]]; do
        case $1 in
            --title)
                title="$2"
                shift 2
                ;;
            --body)
                body="$2"
                shift 2
                ;;
            --base)
                base_branch="$2"
                shift 2
                ;;
            --assignee)
                assignees="$2"
                shift 2
                ;;
            --label)
                labels="$2"
                shift 2
                ;;
            --template)
                template_type="$2"
                shift 2
                ;;
            --draft)
                is_draft=true
                shift
                ;;
            -h|--help)
                show_help
                exit 0
                ;;
            *)
                shift
                ;;
        esac
    done

    # Check if in git repo
    if ! git rev-parse --git-dir &>/dev/null; then
        log_error "Not a git repository"
        exit 1
    fi

    # Check if gh is available
    if ! command -v gh &>/dev/null; then
        log_error "GitHub CLI (gh) is not installed"
        log_error "Install with: brew install gh"
        exit 1
    fi

    # Get base branch from config if not provided
    if [[ -z "$base_branch" ]]; then
        base_branch=$(get_config "repository.default_pr_base" "main")
    fi

    local current_branch
    current_branch=$(git branch --show-current)

    # Generate title if not provided
    if [[ -z "$title" ]]; then
        title=$(generate_pr_title "$current_branch")
    fi

    # Generate body if not provided
    if [[ -z "$body" ]]; then
        body=$(generate_pr_body "$template_type" "$current_branch")
    fi

    local pr_url
    if [[ "$is_draft" == true ]]; then
        pr_url=$(gh pr create \
            --base "$base_branch" \
            --head "$current_branch" \
            --title "$title" \
            --body "$body" \
            --draft 2>&1) || {
            log_error "Failed to create draft pull request"
            exit 1
        }

        # Extract URL from output
        pr_url=$(echo "$pr_url" | grep -E "^https://github.com/" | head -1) || {
            log_error "Failed to create draft pull request"
            exit 1
        }
    else
        pr_url=$(create_pr "$title" "$body" "$base_branch" "$assignees" "$labels")
    fi

    echo "$pr_url"
}

main "$@"
