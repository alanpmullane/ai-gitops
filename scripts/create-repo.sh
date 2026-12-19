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

get_github_username() {
    gh api user --jq '.login' 2>/dev/null || echo "unknown"
}

get_config() {
    local key="$1"
    local default="${2:-}"
    if [[ -f "$CONFIG_FILE" ]]; then
        grep -E "^\s*${key}:" "$CONFIG_FILE" 2>/dev/null | head -1 | sed 's/.*:\s*//' | tr -d '"' | tr -d "'" || echo "$default"
    else
        echo "$default"
    fi
}

create_readme() {
    local repo_name="$1"
    local readme_path="$2"

    cat > "$readme_path" << EOF
# $repo_name

## Description

Add a description of your project.

## Installation

\`\`\`bash
# Install dependencies
npm install
\`\`\`

## Usage

\`\`\`bash
# Run the project
npm start
\`\`\`

## Development

\`\`\`bash
# Run in development mode
npm run dev
\`\`\`

## Testing

\`\`\`bash
# Run tests
npm test
\`\`\`

## License

MIT
EOF
}

create_changelog() {
    local changelog_path="$1"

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

## [0.1.0] - YYYY-MM-DD

### Added

- Initial release
EOF
}

get_current_version() {
    local changelog_path="$1"

    if [[ -f "$changelog_path" ]]; then
        grep -E "^## \[[0-9]+\.[0-9]+\.[0-9]+\]" "$changelog_path" | head -1 | sed 's/## \[\(.*\)\]/\1/'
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

update_changelog_entry() {
    local changelog_path="$1"
    local title="$2"
    local entry_type="${3:-Added}"
    local version="${4:-}"

    if [[ ! -f "$changelog_path" ]]; then
        log_warn "Changelog not found at $changelog_path"
        return 1
    fi

    local current_version
    current_version=$(get_current_version "$changelog_path")

    local new_version
    new_version=$(increment_version "$current_version" "patch")

    local temp_file
    temp_file=$(mktemp)

    local in_unreleased=false
    local unreleased_content=""
    local new_entry="### ${entry_type}\n- ${title}"

    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^##\ \[Unreleased\] ]]; then
            in_unreleased=true
            echo "$line" >> "$temp_file"
        elif [[ "$in_unreleased" == true && "$line" =~ ^##\ \[ ]]; then
            echo "" >> "$temp_file"
            echo "## [${new_version}] - $(date +%Y-%m-%d)" >> "$temp_file"
            echo "" >> "$temp_file"
            echo "### ${entry_type}" >> "$temp_file"
            echo "- ${title}" >> "$temp_file"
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
        echo "### ${entry_type}" >> "$temp_file"
        echo "- ${title}" >> "$temp_file"
        echo "$unreleased_content" >> "$temp_file"
    fi

    mv "$temp_file" "$changelog_path"
    echo "$new_version"
}

create_readme() {
    local repo_name="$1"
    local target_dir="${2:-$repo_name}"
    local full_repo_name="$3"

    if [[ -d "$target_dir" ]]; then
        if git -C "$target_dir" rev-parse --git-dir &>/dev/null; then
            log_warn "Directory $target_dir is already a git repository"
            if git -C "$target_dir" remote get-url origin &>/dev/null; then
                local existing_remote
                existing_remote=$(git -C "$target_dir" remote get-url origin)
                if [[ "$existing_remote" == *"github.com"* ]]; then
                    log_info "Using existing remote: $existing_remote"
                    cd "$target_dir"
                else
                    log_warn "Existing remote is not GitHub: $existing_remote"
                    read -p "Replace remote with $full_repo_name? (y/n) " -n 1 -r
                    echo
                    if [[ $REPLY =~ ^[Yy]$ ]]; then
                        git -C "$target_dir" remote set-url origin "git@github.com:$full_repo_name.git"
                        cd "$target_dir"
                    else
                        exit 1
                    fi
                fi
            else
                log_warn "Local repo exists but no remote configured"
                git -C "$target_dir" remote add origin "git@github.com:$full_repo_name.git"
                cd "$target_dir"
            fi
        else
            log_warn "Directory $target_dir exists but is not a git repo"
            read -p "Initialize as git repo? (y/n) " -n 1 -r
            echo
            if [[ $REPLY =~ ^[Yy]$ ]]; then
                cd "$target_dir"
                git init
            else
                exit 1
            fi
        fi
    else
        mkdir -p "$target_dir"
        cd "$target_dir"

        log_step "Initializing git repository"
        git init
    fi

    if ! git rev-parse --verify main &>/dev/null && ! git rev-parse --verify master &>/dev/null; then
        log_step "Creating README.md"
        create_readme "$repo_name" "README.md"

        log_step "Creating CHANGELOG.md"
        create_changelog "CHANGELOG.md"

        git add .
        git commit -m "chore: initial commit with README and CHANGELOG"
    else
        log_info "Existing commits found, skipping initial commit"
    fi

    if [[ -z "$(git remote -v)" ]]; then
        git remote add origin "git@github.com:$full_repo_name.git"
    fi

    local current_branch
    current_branch=$(git branch --show-current)
    if [[ -n "$current_branch" ]]; then
        git push -u origin "$current_branch"
    else
        git push -u origin main
    fi

    log_info "Repository setup complete: $target_dir"
}

main() {
    local repo_name="${1:-}"
    local repo_type="${2:-public}"
    local target_dir="${3:-}"

    if [[ -z "$repo_name" || "$repo_name" == "-h" || "$repo_name" == "--help" ]]; then
        echo "Usage: $0 <repo-name> [public|private] [target-directory]"
        echo
        echo "Create a new GitHub repository with README and CHANGELOG"
        echo
        echo "Arguments:"
        echo "  repo-name      Repository name (required)"
        echo "  public|private Repository visibility (default: public)"
        echo "  target-dir     Local directory to use (default: repo-name)"
        echo
        echo "Edge cases handled:"
        echo "  - No target-dir: initializes current directory as git repo"
        echo "  - Local folder exists but not a git repo: initializes git"
        echo "  - Local folder has git but no remote: adds remote"
        echo "  - Local folder has git and remote: uses existing"
        echo
        echo "Examples:"
        echo "  $0 my-project                    # Use current directory"
        echo "  $0 my-project private            # Create private repo"
        echo "  $0 my-project public ~/projects  # Specify target directory"
        exit 0
    fi

    if ! command -v gh &>/dev/null; then
        log_warn "GitHub CLI (gh) is not installed"
        log_warn "Install with: brew install gh"
        exit 1
    fi

    local github_username
    github_username=$(get_github_username)

    local full_repo_name="${github_username}/${repo_name}"

    if ! gh repo view "$full_repo_name" &>/dev/null; then
        log_step "Creating GitHub repository: $full_repo_name"
        gh repo create "$full_repo_name" --"$repo_type" --description "Auto-generated repository"
        log_info "Created repository: https://github.com/$full_repo_name"
    else
        log_info "Repository already exists: https://github.com/$full_repo_name"
    fi

    if [[ -z "$target_dir" ]]; then
        log_step "Initializing current directory as git repository"
        if git rev-parse --git-dir &>/dev/null; then
            log_info "Current directory is already a git repository"
        else
            git init
            log_info "Initialized git repository"
        fi

        # Add remote if not configured
        if ! git remote get-url origin &>/dev/null; then
            git remote add origin "git@github.com:$full_repo_name.git"
            log_info "Added remote: $full_repo_name"
        fi

        # Create initial commit if no commits exist
        if ! git rev-parse --verify main &>/dev/null && ! git rev-parse --verify master &>/dev/null; then
            log_step "Creating README.md"
            cat > "README.md" << EOF
# $repo_name

## Description

Add a description of your project.

## Installation

\`\`\`bash
# Install dependencies
npm install
\`\`\`

## Usage

\`\`\`bash
# Run the project
npm start
\`\`\`

## Development

\`\`\`bash
# Run in development mode
npm run dev
\`\`\`

## Testing

\`\`\`bash
# Run tests
npm test
\`\`\`

## License

MIT
EOF

            log_step "Creating CHANGELOG.md"
            cat > "CHANGELOG.md" << 'EOF'
# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

### Changed

### Fixed

### Removed

## [0.1.0] - YYYY-MM-DD

### Added

- Initial release
EOF

            git add .
            git commit -m "chore: initial commit with README and CHANGELOG"
        else
            log_info "Existing commits found, skipping initial commit"
        fi

        # Push to remote
        local current_branch
        current_branch=$(git branch --show-current)
        if [[ -n "$current_branch" ]]; then
            git push -u origin "$current_branch"
        else
            git push -u origin main
        fi

        log_info "Repository setup complete: $(pwd)"
    else
        clone_and_setup "$repo_name" "$target_dir" "$full_repo_name"
    fi
}

main "$@"
