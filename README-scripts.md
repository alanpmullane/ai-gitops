# Scripts Reference

Individual scripts for GitOps pipeline operations.

## Directory Structure

```
scripts/
├── gitops-pipeline.sh   # Main pipeline orchestration
├── create-branch.sh     # Feature branch creation
├── commit-changes.sh    # Commit automation
├── create-pr.sh         # Pull request creation
├── create-repo.sh       # New repository creation
└── merge-pr.sh          # PR merge with CHANGELOG update
```

## scripts/gitops-pipeline.sh

Main orchestration script that creates a feature branch, commits changes, and pushes to remote.

### Usage

```bash
./scripts/gitops-pipeline.sh <description>
```

### Examples

```bash
# Basic usage
./scripts/gitops-pipeline.sh add-user-auth

# With custom description
./scripts/gitops-pipeline.sh "fix-login-bug"
```

### Output

```
[STEP] Creating feature branch: feature/add-user-auth
[INFO] Created branch: feature/add-user-auth
[INFO] Committed changes: feat: add user auth
[INFO] Pushed: origin/feature/add-user-auth
```

## scripts/create-branch.sh

Creates a new feature branch from the configured base branch.

### Usage

```bash
./scripts/create-branch.sh <description> [OPTIONS]
```

### Options

| Option | Description |
|--------|-------------|
| `--base BRANCH` | Base branch to create from (default: main) |
| `--name-only` | Only output the branch name |
| `-h, --help` | Show help message |

### Examples

```bash
# Create feature branch
./scripts/create-branch.sh add-user-auth

# Specify base branch
./scripts/create-branch.sh fix-bug --base develop

# Get branch name only
./scripts/create-branch.sh feature --name-only
```

### Output

```
[INFO] Fetching main from remote...
[INFO] Creating branch from main...
[INFO] Created branch: feature/add-user-auth
```

## scripts/commit-changes.sh

Commits staged changes with conventional commit format.

### Usage

```bash
./scripts/commit-changes.sh [OPTIONS] [MESSAGE]
```

### Options

| Option | Description |
|--------|-------------|
| `--type TYPE` | Commit type: feat, fix, docs, style, refactor, test, chore |
| `--scope SCOPE` | Commit scope (e.g., src, config, api) |
| `-h, --help` | Show help message |

### Examples

```bash
# Auto-generate message from branch
./scripts/commit-changes.sh

# Custom message
./scripts/commit-changes.sh "Add user authentication"

# With type and scope
./scripts/commit-changes.sh --type feat --scope api "Add endpoint"
```

### Output

```
[INFO] Committed: feat: add user auth (src)
Added: 2, Modified: 3, Deleted: 0
```

## scripts/create-pr.sh

Creates a pull request from current branch to base branch.

### Usage

```bash
./scripts/create-pr.sh [OPTIONS]
```

### Options

| Option | Description |
|--------|-------------|
| `--title TITLE` | PR title (auto-generated from branch) |
| `--body BODY` | PR description/body |
| `--base BRANCH` | Base branch (default: main) |
| `--assignee USER` | Assign user(s) (comma-separated) |
| `--label LABEL` | Add label(s) (comma-separated) |
| `--template TYPE` | PR template: default, minimal, custom |
| `--draft` | Create as draft PR |
| `-h, --help` | Show help message |

### Examples

```bash
# Basic usage (auto-generates title)
./scripts/create-pr.sh

# Custom title and body
./scripts/create-pr.sh --title "Add user authentication" --body "Implements OAuth2"

# With assignees and labels
./scripts/create-pr.sh --assignee alice,bob --label feature,urgent

# As draft
./scripts/create-pr.sh --draft
```

### Output

```
[INFO] Creating pull request...
[INFO] Branch: feature/add-user-auth -> main
[INFO] Pull request created: https://github.com/username/repo/pull/42
```

## scripts/create-repo.sh

Creates a new GitHub repository with README.md and CHANGELOG.md, then clones it locally.

### Usage

```bash
./scripts/create-repo.sh <repo-name> [public|private] [target-directory]
```

### Arguments

| Argument | Description |
|----------|-------------|
| `repo-name` | Repository name (required) |
| `public|private` | Repository visibility (default: public) |
| `target-directory` | Local directory to clone into (default: repo-name) |

### Examples

```bash
# Create public repo and clone
./scripts/create-repo.sh my-project

# Create private repo
./scripts/create-repo.sh my-project private

# Specify target directory
./scripts/create-repo.sh my-project public ~/projects/my-project
```

### Output

```
[STEP] Creating GitHub repository: my-project
[INFO] Created repository: https://github.com/my-project
[STEP] Cloning repository to my-project
[STEP] Creating README.md
[STEP] Creating CHANGELOG.md
[INFO] Repository setup complete: my-project
```

## scripts/merge-pr.sh

Merges a pull request, updates CHANGELOG with version bump, and cleans up the feature branch.

### Usage

```bash
./scripts/merge-pr.sh <PR-number> [increment-type] [merge-method] [changelog-path]
```

### Arguments

| Argument | Description |
|----------|-------------|
| `PR-number` | Pull request number (required) |
| `increment-type` | Version bump: major, minor, patch (default: patch) |
| `merge-method` | Merge method: merge, squash, rebase (default: squash) |
| `changelog-path` | Path to CHANGELOG file (default: CHANGELOG.md) |

### Examples

```bash
# Basic merge with patch bump
./scripts/merge-pr.sh 42

# Minor version bump
./scripts/merge-pr.sh 42 minor

# Custom merge method
./scripts/merge-pr.sh 42 patch squash

# Custom CHANGELOG path
./scripts/merge-pr.sh 42 patch squash docs/CHANGELOG.md
```

### Output

```
[STEP] Merging pull request #42
[INFO] Merged PR #42
[INFO] Updated CHANGELOG: 0.1.0 -> 0.1.1
[STEP] Cleaning up feature branch: feature/add-user-auth
[INFO] Deleted branch: feature/add-user-auth
[INFO] Release 0.1.1 deployed to main
```

### CHANGELOG Update Format

The script automatically updates CHANGELOG.md:

```markdown
## [Unreleased]

### Added

## [0.1.1] - 2026-12-19

- Add user authentication ([#42](https://github.com/username/repo/pull/42))
```

## Configuration

All scripts read configuration from `config/gitops.yaml`:

```yaml
repository:
  remote: "git@github.com:username/repo.git"
  base_branch: "main"
  default_pr_base: "main"

authentication:
  type: "ssh"
  ssh_key_path: "~/.ssh/id_ed25519"

pipeline:
  auto_commit: true
  commit_message_prefix: "feat"
  auto_push: true
  auto_create_pr: false
  pr_template: "default"

branch:
  prefix: "feature"
  name_format: "{prefix}/{description}"
  max_length: 50
  sanitize_special_chars: true

changelog:
  path: "CHANGELOG.md"
  default_increment: "patch"
```

## Dependencies

- **bash**: Shell scripting
- **git**: Version control
- **gh**: GitHub CLI (for PR and repo operations)

Install:

```bash
brew install gh
```
