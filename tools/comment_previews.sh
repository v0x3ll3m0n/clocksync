#!/usr/bin/env bash
# Post the installer link on each published pull request, or update the comment
# that is already there.
#
# Usage: tools/comment_previews.sh <previews_file> <site_url>
# Needs gh, with GH_TOKEN and GITHUB_REPOSITORY set.
set -euo pipefail

PREVIEWS=$1
SITE=${2%/}
REPO=$GITHUB_REPOSITORY
MARKER="<!-- installer-preview -->"

while read -r number sha; do
  body="$MARKER
Install this pull request from the browser: $SITE/pr-$number/

Built from $sha. Untested firmware; the page is public and goes away when the pull request closes."
  id=$(gh api -X GET "repos/$REPO/issues/$number/comments" -F per_page=100 \
    --jq "[.[] | select(.user.login == \"github-actions[bot]\" and (.body | startswith(\"$MARKER\")))][0].id // empty")
  if [ -n "$id" ]; then
    gh api -X PATCH "repos/$REPO/issues/comments/$id" -f body="$body" --silent
  else
    gh api "repos/$REPO/issues/$number/comments" -f body="$body" --silent
  fi
done <"$PREVIEWS"
