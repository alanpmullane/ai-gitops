# GitOps Pipeline

Automated feature branch creation, commits, pull requests, and releases for local git projects.

## Prerequisites

- Git installed and configured
- GitHub CLI (`gh`) installed: `brew install gh`
- SSH key configured for GitHub authentication

## Installation

```bash
# Clone or copy the gitops directory to your machine
cp -r /path/to/ai-gitops ~/projects/ai-work/ai-gitops

# Initialize in your project directory
cd ~/projects/ai-work/ai-gitops
./gitops init
```

## Global Setup (zsh)

Add the gitops command to your global path by adding this to `~/.zshrc`:

```bash
export GITOPS_HOME="$HOME/projects/ai-work/ai-gitops"
export PATH="$GITOPS_HOME:$PATH"
```

Then reload your shell:

```bash
source ~/.zshrc
```

## Configuration

Edit `config/gitops.yaml` to customize your repository and pipeline settings:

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

## Commands

### Initialize

```bash
gitops init
```

Creates directory structure and default configuration.

### Create New Repository

```bash
gitops repo <name> [public|private] [target-dir]
```

Creates a new GitHub repository with README.md and CHANGELOG.md, then clones it locally.

```bash
gitops repo my-project
gitops repo my-project private
gitops repo my-project public ~/projects/my-project
```

### Create Feature Branch

```bash
gitops branch <description>
```

Creates a feature branch from the base branch.

```bash
gitops branch add-user-auth
# Creates: feature/add-user-auth
```

### Commit Changes

```bash
gitops commit
gitops commit "Add user authentication"
```

### Create Pull Request

```bash
gitops pr
gitops pr --title "Add user authentication"
gitops pr --title "Fix login bug" --label bug,urgent
```

### Merge Pull Request

```bash
gitops merge <PR-number> [increment-type] [merge-method]
```

Merges a pull request, updates CHANGELOG with version bump, and cleans up the feature branch.

- `increment-type`: `major`, `minor`, or `patch` (default: patch)
- `merge-method`: `merge`, `squash`, or `rebase` (default: squash)

```bash
gitops merge 42
gitops merge 42 minor
gitops merge 42 patch squash
```

**What happens:**
1. Merges PR #42 using squash merge
2. Updates CHANGELOG.md with PR title and link
3. Auto-increments version (e.g., 0.1.0 → 0.1.1)
4. Deletes local and remote feature branch
5. Commits and pushes updated CHANGELOG to main

### Run Full Pipeline

```bash
gitops pipeline <description>
```

Creates branch, commits changes, pushes to remote, and **automatically creates a pull request**.

**Prerequisite:** Remote repository must exist with a `main` branch pushed.

```bash
# Create repo first
gitops repo my-project

# Then run pipeline (automatically creates PR)
gitops pipeline add-user-auth
```

**Or for existing repo:**
```bash
# Ensure main branch is pushed
git push -u origin main

# Then run pipeline (automatically creates PR)
gitops pipeline add-user-auth
```

**Idempotent:** The pipeline can be re-run if it fails. It will:
- Use existing branch if already created
- Re-commit changes if not yet committed
- Retry push if previous push failed
- Skip PR creation if PR already exists

### GitHub Actions: Auto-Release on Merge

When a PR is merged, the `release.yml` workflow automatically:
1. Bumps version (x.y.z patch increment)
2. Adds entry to CHANGELOG.md with PR title and link
3. Commits and pushes CHANGELOG update to main
4. Deletes the feature branch

**Example:**
- PR #42 "Add user authentication" merged
- CHANGELOG updated: `## [0.1.1] - 2026-12-19` with `- Add user authentication ([#42](...))`
- Feature branch deleted
- Version bumped from 0.1.0 → 0.1.1

### Status

```bash
gitops status
```

Shows current branch, git status, and pipeline state.

## Troubleshooting

### SSH Authentication Failed

**Symptom:** `Permission denied (publickey)` when pushing or cloning

**Fix:**
```bash
# Verify SSH key is loaded
ssh-add -l

# Add SSH key if not loaded
ssh-add ~/.ssh/id_ed25519

# Test GitHub connection
ssh -T git@github.com
```

### GitHub CLI Not Found

**Symptom:** `command not found: gh`

**Fix:**
```bash
brew install gh
gh auth login
```

### Not a Git Repository

**Symptom:** `Not a git repository. Initialize with 'git init'`

**Fix:**
```bash
git init
git remote add origin git@github.com:username/repo.git
```

### Branch Already Exists

**Symptom:** `fatal: A branch named 'feature/name' already exists`

**Fix:**
```bash
# Checkout existing branch
git checkout feature/name

# Or delete and recreate
git branch -D feature/name
git checkout -b feature/name
```

### Remote Branch Already Exists

**Symptom:** `fatal: A branch named 'feature/name' already exists on remote`

**Fix:**
```bash
# Checkout remote branch
git fetch origin
git checkout -b feature/name origin/feature/name
```

### Pipeline: 'origin/main is not a commit' Error

**Symptom:** `fatal: 'origin/main' is not a commit and a branch 'feature/name' cannot be created from it`

**Cause:** Remote repository exists but `main` branch hasn't been pushed yet. The pipeline tries to create feature branches from `origin/main`, but if the remote has no commits, there's no base to branch from.

**Fix:**
```bash
# Push main branch first
git push -u origin main

# Then run pipeline
gitops pipeline <description>
```

### Pipeline: 'Repository not found' Error

**Symptom:** `ERROR: Repository not found. fatal: Could not read from remote repository`

**Cause:** GitHub repository doesn't exist or SSH authentication failed

**Fix:**
```bash
# Create repository first
gitops repo <name>

# Or verify SSH authentication
ssh -T git@github.com
```

### Pipeline: 'No such file or directory: .gitops/state.json' Error

**Symptom:** `/path/to/gitops: line 47: /path/to/ai-gitops/.gitops/state.json: No such file or directory`

**Cause:** The `gitops init` command was looking for the state file in the script's directory (`~/projects/ai-work/ai-gitops/.gitops`) instead of the project directory where the command is run. This caused the state file to be created in the wrong location.

**Fix:** This has been fixed. The state file is now created in the current working directory (`.gitops/state.json`). If you see this error, update to the latest version of the `gitops` script.

### Pipeline: 'protocol 'git@github.com:...'' is not supported Error

**Symptom:** `fatal: protocol 'git@github.com:...' is not supported`

**Cause:** ANSI color codes from log messages were being captured along with script output and injected into git commands, corrupting the protocol URL. For example, colored output like `[STEP] Creating GitHub repository` with escape codes was mixed into the remote URL.

**Fix:** This has been fixed by:
1. Ensuring scripts output only the required data to stdout (URLs, branch names)
2. Redirecting log messages to stderr instead of stdout
3. Using `--name-only` flag when only the branch name is needed

### Pipeline: 'No new commits between main and feature/name' Error

**Symptom:** `ERROR: No new commits between 'main' and 'feature/name'`

**Cause:** When a repository has no initial commit on `main`, feature branches created as orphan branches have no common base with `main`. The PR creation logic checks for commits between branches and fails when there's no common ancestor.

**Fix:** This has been fixed by:
1. Detecting when branches have no common base (new repo scenario)
2. Allowing PR creation when base branch doesn't exist remotely
3. Recommending users push an initial commit to `main` first

### Pipeline: Re-running After Failure

The pipeline is idempotent and can be re-run after failures:

```bash
# If push failed, fix remote/SSH issue then re-run
gitops pipeline <description>

# Branch will be checked out if it already exists
# Changes will be re-committed if not yet pushed
```

### Pull Request Already Exists

**Symptom:** `A pull request for this branch already exists`

**Fix:**
```bash
# Find existing PR
gh pr list --head feature/name

# View or merge existing PR
gh pr view --head feature/name
gh pr merge --squash --head feature/name
```

### Directory Already Exists

**Symptom:** `Directory my-project already exists`

**Fix:**
```bash
# Remove existing directory and retry
rm -rf my-project
gitops repo my-project

# Or clone into different directory
gitops repo my-project public ~/projects/new-name
```

### Git Repository Not Initialized When Using `gitops repo`

**Symptom:** After running `gitops repo <name>`, the remote repository is created on GitHub but local directory is not a git repository:
```
[STEP] Creating GitHub repository: username/repo-name
✓ Created repository username/repo-name on github.com
  https://github.com/username/repo-name
[INFO] Created repository: https://github.com/username/repo-name
# But local directory is NOT a git repo
git status
fatal: not a git repository
```

**Cause:** When running `gitops repo <name>` without specifying a target directory, the script creates the remote GitHub repository but does not automatically initialize the local directory as a git repository. The script expects either:
1. A new directory name to clone into, OR
2. An existing git repository with remote configured

**Fix:** Initialize the current directory as a git repository and add the remote:
```bash
# Initialize git repository
git init

# Add remote (replace with your repo URL)
git remote add origin git@github.com:username/repo.git

# Create initial commit
git add .
git commit -m "chore: initial commit"

# Push to remote
git push -u origin main
```

**Alternative:** Use the updated script which now handles this case automatically:
```bash
# After creating repo, run these commands in your project directory
git init
git remote add origin git@github.com:alanpmullane/ai-gitops.git
git add .
git commit -m "chore: initial commit"
git push -u origin main
```

**Prevention:** When setting up a new project with `gitops repo`, remember to:
1. Run `git init` if the directory is not already a git repo
2. Add the remote with `git remote add origin git@github.com:username/repo.git`
3. Create an initial commit and push it

### CHANGELOG Version Not Updating

**Symptom:** CHANGELOG.md not updated after merge

**Check:**
```bash
# Verify CHANGELOG exists
ls -la CHANGELOG.md

# Check version format in CHANGELOG
grep "^## \[" CHANGELOG.md
```

**Fix:** Ensure CHANGELOG follows Keep a Changelog format with `## [X.Y.Z]` version tags

### Git Push Rejected

**Symptom:** `remote: Repository not found` or `push rejected`

**Fix:**
```bash
# Verify remote URL
git remote -v

# Update remote if needed
git remote set-url origin git@github.com:username/repo.git

# Verify SSH key
ssh -T git@github.com
```

### Feature Branch Checkout Fails

**Symptom:** `error: The following untracked working tree files would be overwritten by checkout`

**Cause:** Uncommitted files in the working directory conflict with the branch being checked out. This happens when the pipeline creates a branch but files weren't committed before switching.

**Fix:**
```bash
# Option 1: Commit or stash changes before running pipeline
git add . && git commit -m "WIP"
gitops pipeline <description>

# Option 2: Stash changes
git stash
gitops pipeline <description>
git stash pop
```

## Verification Steps

To verify the GitOps pipeline is working correctly, run these checks:

### 1. Verify Script Paths

```bash
# Check scripts are executable
ls -la /Users/alanmullane/projects/ai-work/ai-gitops/scripts/

# Verify no hardcoded paths in scripts
grep -n "PROJECT_ROOT" /Users/alanmullane/projects/ai-work/ai-gitops/scripts/gitops-pipeline.sh
```

### 2. Verify State File Location

```bash
# State file should be in project directory, not script directory
ls -la /Users/alanmullane/projects/my-demos/ai-screen-text-reader/.gitops/state.json

# Should NOT be here:
ls /Users/alanmullane/projects/ai-work/ai-gitops/.gitops/state.json  # Should not exist
```

### 3. Test Full Pipeline

```bash
# In your project directory
cd /Users/alanmullane/projects/my-demos/ai-screen-text-reader

# Ensure main branch exists and is pushed
git push -u origin main  # If first time

# Run pipeline
gitops pipeline test-feature

# Verify results
git branch -v                    # Should show feature/test-feature
git remote -v                    # Should show origin pointing to GitHub
gh pr list --head feature/test-feature  # Should show open PR
```

### 4. Verify No Color Code Corruption

```bash
# Branch creation should output only the branch name
bash /Users/alanmullane/projects/ai-work/ai-gitops/scripts/create-branch.sh test --name-only

# Should output: feature/test
# Should NOT contain: [0;32m, [0;34m, or other escape sequences
```

### 5. Verify PR Creation Works

```bash
# PR creation should output only the URL
bash /Users/alanmullane/projects/ai-work/ai-gitops/scripts/create-pr.sh --title "Test" --body "Test body"

# Should output: https://github.com/...
# Should NOT contain: [0;31m, [0;32m, or other escape sequences
```

## Help

```bash
gitops help
```

## Documentation

- [Git Commands](README-git.md) - Git-specific operations
- [Scripts Reference](README-scripts.md) - Individual script documentation
