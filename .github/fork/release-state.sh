#!/usr/bin/env bash
# Print "published" or "pending" for a fork tag, or fail. Run it again in the job
# with the publishing token, which can also see unpublished drafts.
# Usage: release-state.sh <fork-tag> <upstream-commit>
set -euo pipefail

tag=${1:?expected fork tag}
sha=${2:?expected upstream commit}
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+-stickler\.[1-9][0-9]*$ ]]

# A successful empty listing means no release. Transport and API errors must fail.
draft=$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" \
  --jq ".[] | select(.tag_name == \"$tag\") | .draft")
ref="refs/tags/$tag"
case "$draft" in
  false)
    if [[ $(git rev-parse "$ref^" 2> /dev/null) != "$sha" ]]; then
      echo "Published $tag is missing its tag or is not based on upstream commit $sha." >&2
      exit 1
    fi
    echo published
    ;;
  '')
    # A previous push can have succeeded before release creation failed. Only retry
    # that exact upstream commit. Never move a tag already used by an installer.
    if git show-ref --verify --quiet "$ref" && [[ $(git rev-parse "$ref^") != "$sha" ]]; then
      echo "Unpublished $tag conflicts with this build. Check the tag and .github/fork/revision." >&2
      exit 1
    fi
    echo pending
    ;;
  *)
    echo "An unfinished or ambiguous release exists for $tag. Review its draft before retrying." >&2
    exit 1
    ;;
esac
