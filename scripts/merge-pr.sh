#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
CONFIG_FILE="${PROJECT_ROOT}/config/gitops.yaml"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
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

get_current_version() {
    local changelog_path="$1"

    if [[ -f "$changelog_path" ]]; then
        local version
        version=$(grep -E "^## \[[0-9]+\.[0-9]+\.[0-9]+\]" "$changelog_path" | head -1 | sed 's/## \[\([0-9]*\.[0-9]*\.[0-9]*\)\].*/\1/')
        if [[ -n "$version" ]]; then
            echo "$version"
        else
            echo "0.1.0"
        fi
    else
        echo "0.1.0"
    fi
}

increment_version() {
    local version="$1"
    local increment_type="${2:-patch}"

    local major minor patch
    IFS='.' read -r major minor patch <<< "$version"

    case "$increment_type" in
        major)
            major=$((major + 1))
            minor=0
            patch=0
            ;;
        minor)
            minor=$((minor + 1))
            patch=0
            ;;
        patch|*)
            patch=$((patch + 1))
            ;;
    esac

    echo "${major}.${minor}.${patch}"
}

update_changelog() {
    local pr_title="$1"
    local pr_number="$2"
    local increment_type="${3:-patch}"
    local changelog_path="${4:-CHANGELOG.md}"

    if [[ ! -f "$changelog_path" ]]; then
        echo "[WARN] Changelog not found at $changelog_path" >&2
        echo "[WARN] Creating new CHANGELOG.md" >&2
        cat > "$changelog_path" << 'EOF'
# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

### Changed

### Fixed

### Removed
EOF
    fi

    local current_version
    current_version=$(get_current_version "$changelog_path")

    local new_version
    new_version=$(increment_version "$current_version" "$increment_type")

    local temp_file
    temp_file=$(mktemp)

    local in_unreleased=false
    local unreleased_content=""
    local repo_remote
    repo_remote=$(git remote get-url origin)
    local repo_owner_name
    if [[ "$repo_remote" =~ github\.com[:/]([^/]+)/([^.]+) ]]; then
        repo_owner_name="${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"
    else
        repo_owner_name=$(echo "$repo_remote" | sed 's/.*github\.com\///' | sed 's/\.git$//')
    fi
    local pr_link="[#${pr_number}](https://github.com/${repo_owner_name}/pull/${pr_number})"

    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^##\ \[Unreleased\] ]]; then
            in_unreleased=true
            echo "$line" >> "$temp_file"
        elif [[ "$in_unreleased" == true && "$line" =~ ^##\ \[ ]]; then
            echo "" >> "$temp_file"
            echo "## [${new_version}] - $(date +%Y-%m-%d)" >> "$temp_file"
            echo "" >> "$temp_file"
            echo "- ${pr_title} (${pr_link})" >> "$temp_file"
            echo "$line" >> "$temp_file"
            in_unreleased=false
        elif [[ "$in_unreleased" == true ]]; then
            unreleased_content+="$line"$'\n'
        else
            echo "$line" >> "$temp_file"
        fi
    done < "$changelog_path"

    if [[ "$in_unreleased" == true ]]; then
        echo "" >> "$temp_file"
        echo "## [${new_version}] - $(date +%Y-%m-%d)" >> "$temp_file"
        echo "" >> "$temp_file"
        echo "- ${pr_title} (${pr_link})" >> "$temp_file"
        echo "$unreleased_content" >> "$temp_file"
    fi

    mv "$temp_file" "$changelog_path"

    echo "[INFO] Updated CHANGELOG: ${current_version} -> ${new_version}" >&2
    echo "$new_version"
}

merge_pr() {
    local pr_number="$1"
    local merge_method="${2:-squash}"

    echo "[STEP] Merging pull request #${pr_number}" >&2

    gh pr merge "$pr_number" --"$merge_method" --delete-branch

    echo "[INFO] Merged PR #${pr_number}" >&2
}

delete_branch() {
    local branch_name="$1"

    echo "[STEP] Cleaning up feature branch: $branch_name" >&2

    git branch -D "$branch_name" 2>/dev/null || true

    git push origin --delete "$branch_name" 2>/dev/null || true

    echo "[INFO] Deleted branch: $branch_name" >&2
}

main() {
    local pr_number="${1:-}"
    local increment_type="${2:-patch}"
    local merge_method="${3:-squash}"
    local changelog_path="${4:-CHANGELOG.md}"

    if [[ -z "$pr_number" || "$pr_number" == "-h" || "$pr_number" == "--help" ]]; then
        echo "Usage: $0 <PR-number> [increment-type] [merge-method] [changelog-path]"
        echo
        echo "Merge PR, update CHANGELOG, and cleanup branch"
        echo
        echo "Arguments:"
        echo "  PR-number          Pull request number (required)"
        echo "  increment-type     Version bump: major, minor, patch (default: patch)"
        echo "  merge-method       merge method: merge, squash, rebase (default: squash)"
        echo "  changelog-path     Path to CHANGELOG file (default: CHANGELOG.md)"
        echo
        echo "Examples:"
        echo "  $0 42"
        echo "  $0 42 minor"
        echo "  $0 42 patch squash CHANGELOG.md"
        exit 0
    fi

    if ! command -v gh &>/dev/null; then
        echo "[ERROR] GitHub CLI (gh) is not installed" >&2
        echo "[ERROR] Install with: brew install gh" >&2
        exit 1
    fi

    local pr_title
    pr_title=$(gh pr view "$pr_number" --json title --jq '.title')

    local pr_head
    pr_head=$(gh pr view "$pr_number" --json headRefName --jq '.headRefName')

    merge_pr "$pr_number" "$merge_method"

    git checkout main
    git fetch origin main
    git pull origin main

    local new_version
    new_version=$(update_changelog "$pr_title" "$pr_number" "$increment_type" "$changelog_path" 2>/dev/null | tail -1)

    delete_branch "$pr_head"

    git add "$changelog_path"
    git commit -m "chore: bump version to ${new_version} and update CHANGELOG"
    git push

    echo "[INFO] Release ${new_version} deployed to main" >&2
}

main "$@"
