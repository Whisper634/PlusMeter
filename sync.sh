#!/bin/sh
# Push the same local main and annotated release tags to both remotes.
set -eu
cd "$(dirname "$0")"
for remote in origin gitee; do
  git remote get-url "$remote" >/dev/null
done
for remote in origin gitee; do
  git push --follow-tags "$remote" refs/heads/main:refs/heads/main
  test "$(git ls-remote "$remote" refs/heads/main | cut -f1)" = "$(git rev-parse main)"
done
