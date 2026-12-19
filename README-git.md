# Git Commands Reference

Git operations for the GitOps pipeline.

## Authentication

### SSH Key Setup

```bash
# Generate SSH key
ssh-keygen -t ed25519 -C "your-email@example.com"

# Add to ssh-agent
ssh-add ~/.ssh/id_ed25519

# Add public key to GitHub
cat ~/.ssh/id_ed25519.pub

# Verify connection
ssh -T git@github.com
```

## Repository Setup

### Create New Repository

```bash
# Using gitops CLI (recommended)
gitops repo <name> [public|private]

# Manual creation
gh repo create <name> --<public|private> --description "Description" --init
```

### Clone Repository

```bash
# Clone from GitHub
git clone git@github.com:username/repo.git

# Clone to specific directory
git clone git@github.com:username/repo.git my-project
```

### Initialize Existing Directory

```bash
# Initialize git repository
git init

# Add remote
git remote add origin git@github.com:username/repo.git

# View remotes
git remote -v
```

## Branch Operations

```bash
# Create and checkout new branch
git checkout -b feature/branch-name

# Checkout existing branch
git checkout feature/branch-name

# Fetch remote branches
git fetch origin

# Checkout remote branch
git checkout -b feature/name origin/feature/name

# List branches
git branch
git branch -r
```

## Commit Operations

```bash
# Stage all changes
git add -A

# Stage specific file
git add path/to/file

# Check status
git status

# Commit with message
git commit -m "feat: add new feature"

# View commit history
git log --oneline -10
```

## Push Operations

```bash
# Push current branch
git push -u origin branch-name

# Push to existing branch
git push origin branch-name

# Force push (use carefully)
git push --force-with-lease origin branch-name
```

## Pull Request Operations (gh CLI)

```bash
# Create PR
gh pr create --base main --head feature/branch --title "Title" --body "Description"

# List PRs
gh pr list

# View PR
gh pr view

# View specific PR
gh pr view --head feature/branch

# Merge PR
gh pr merge --squash <PR-number>

# Delete branch after merge
gh pr merge --squash --delete-branch <PR-number>
```

## Merge and Release

### Merge PR with CHANGELOG Update

```bash
# Using gitops CLI (recommended)
gitops merge <PR-number> [increment-type] [merge-method]

# Examples
gitops merge 42
gitops merge 42 minor
gitops merge 42 patch squash
```

### Manual Merge Process

```bash
# Checkout main
git checkout main

# Pull latest
git pull origin main

# Merge feature branch
git merge feature/branch-name

# Update CHANGELOG manually
# Commit and push
git add CHANGELOG.md
git commit -m "chore: bump version to x.y.z"
git push
```

### Cleanup Feature Branch

```bash
# Delete local branch
git branch -d feature/branch-name

# Delete remote branch
git push origin --delete feature/branch-name
```

## Sync Operations

```bash
# Fetch latest changes
git fetch origin

# Pull latest from base branch
git pull origin main

# Rebase on base branch
git checkout feature/branch
git rebase main

# Resolve conflicts
git add .
git rebase --continue
```

## Conflict Resolution

```bash
# Merge base branch into feature branch
git checkout feature/branch
git merge main

# After resolving conflicts
git add .
git commit -m "resolve merge conflicts"
```

## State Management

```bash
# View pipeline state
cat .gitops/state.json

# Reset state
rm .gitops/state.json
```

## Troubleshooting

### SSH Authentication Failed

```bash
ssh-add -l
ssh-add ~/.ssh/id_ed25519
ssh -T git@github.com
```

### Branch Already Exists Locally

```bash
git checkout feature/branch-name
```

### Branch Already Exists Remotely

```bash
git fetch origin
git checkout -b feature/name origin/feature/name
```

### PR Already Exists

```bash
gh pr list --head feature/branch
gh pr view --head feature/branch
```

### Feature Branch Cleanup After Merge

After merging a PR, clean up branches:

```bash
# Delete local branch
git branch -d feature/branch-name

# Delete remote branch (gh does this automatically with --delete-branch)
git push origin --delete feature/branch-name

# Prune deleted remote branches
git fetch origin --prune
```
