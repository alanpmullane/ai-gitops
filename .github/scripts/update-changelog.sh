#!/bin/bash
set -e

# Get PR details from environment
PR_TITLE="${{ github.event.pull_request.title }}"
PR_NUMBER="${{ github.event.pull_request.number }}"
REPO="${{ github.repository }}"
NEW_VERSION="${{ steps.bump.outputs.new }}"

PR_LINK="[#${PR_NUMBER}](https://github.com/${REPO}/pull/${PR_NUMBER})"

# Create CHANGELOG if it doesn't exist
if [[ ! -f CHANGELOG.md ]]; then
    cat > CHANGELOG.md << 'EOFCHLOG'
# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

### Changed

### Fixed

### Removed
EOFCHLOG
fi

# Update CHANGELOG - add entry under Unreleased and bump version
temp_file=$(mktemp)
in_unreleased=false
version_added=false

while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^##\ \[Unreleased\] ]]; then
        in_unreleased=true
        echo "$line" >> "$temp_file"
    elif [[ "$in_unreleased" == true && "$line" =~ ^##\ \[ && "$version_added" == false ]]; then
        # Add version entry before the next version section
        echo "" >> "$temp_file"
        echo "## [${NEW_VERSION}] - $(date +%Y-%m-%d)" >> "$temp_file"
        echo "" >> "$temp_file"
        echo "- ${PR_TITLE} (${PR_LINK})" >> "$temp_file"
        echo "$line" >> "$temp_file"
        in_unreleased=false
        version_added=true
    else
        echo "$line" >> "$temp_file"
    fi
done < CHANGELOG.md

# If Unreleased section was found but no other version section, add at end
if [[ "$in_unreleased" == true && "$version_added" == false ]]; then
    echo "" >> "$temp_file"
    echo "## [${NEW_VERSION}] - $(date +%Y-%m-%d)" >> "$temp_file"
    echo "" >> "$temp_file"
    echo "- ${PR_TITLE} (${PR_LINK})" >> "$temp_file"
fi

mv "$temp_file" CHANGELOG.md

echo "CHANGELOG updated successfully"
cat CHANGELOG.md
