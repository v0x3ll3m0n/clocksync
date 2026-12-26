#!/usr/bin/env bash
# Put the GitHub Pages site together from the "installer" artifacts of the
# Release workflow: master at the root, each open pull request at pr-<number>/.
#
# Usage: tools/assemble_pages.sh <output_dir> <previews_file>
# Writes one "<number> <commit>" line per published pull request to
# previews_file. Needs gh, with GH_TOKEN and GITHUB_REPOSITORY set.
set -euo pipefail

OUT=$1
PREVIEWS=$2
REPO=$GITHUB_REPOSITORY
RUNS="repos/$REPO/actions/workflows/release.yml/runs"

has_installer() {
  local count
  count=$(gh api "repos/$REPO/actions/runs/$1/artifacts" \
    --jq '[.artifacts[] | select(.name == "installer" and (.expired | not))] | length')
  [ "$count" -gt 0 ]
}

rm -rf "$OUT"
mkdir -p "$OUT"
: >"$PREVIEWS"

# A pull request branch in a fork can also be called master, so check the event.
main_run=$(gh api -X GET "$RUNS" -f branch=master -f status=success -F per_page=50 \
  --jq '[.workflow_runs[] | select(.event == "push" or .event == "workflow_dispatch")][0].id // empty')
if [ -z "$main_run" ] || ! has_installer "$main_run"; then
  # Stop here: deploying without it would take the main page offline.
  echo "::error::No installer from master (artifacts expire after 90 days). Run the Release workflow on master."
  exit 1
fi
gh run download "$main_run" -R "$REPO" -n installer -D "$OUT"

prs=$(gh api -X GET "repos/$REPO/pulls" -f state=open -f base=master -F per_page=100 \
  --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | [.number, .created_at, .head.ref] | @tsv')
while IFS=$'\t' read -r number created branch; do
  [ -n "$number" ] || continue
  # The newest build that passed. Older than the pull request means it belongs
  # to an earlier one from the same branch.
  run=$(gh api -X GET "$RUNS" -f branch="$branch" -f event=pull_request -f status=success -F per_page=50 \
    --jq ".workflow_runs[] | select(.head_repository.full_name == \"$REPO\" and .created_at >= \"$created\") | [.id, .head_sha] | @tsv" |
    sed -n 1p)
  IFS=$'\t' read -r run_id sha <<<"$run"
  if [ -z "$run_id" ] || ! has_installer "$run_id"; then
    echo "::notice::No installer for pull request $number yet"
    continue
  fi
  dir="$OUT/pr-$number"
  gh run download "$run_id" -R "$REPO" -n installer -D "$dir"
  banner="<p style=\"margin:0;padding:12px;background:#b45309;color:#fff;text-align:center\">Untested preview of pull request $number (${sha:0:7}). <a href=\"../\" style=\"color:#fff\">Main version</a></p>"
  sed -i "s|<body[^>]*>|&$banner|" "$dir/index.html"
  echo "$number $sha" >>"$PREVIEWS"
done <<<"$prs"

echo "Published pull requests:"
cat "$PREVIEWS"
