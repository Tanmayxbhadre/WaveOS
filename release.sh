#!/bin/sh
set -eu
cd "$(dirname "$0")"
case "${1:-}" in core|companion) ;; *) echo "Usage: ./release.sh core|companion VERSION"; exit 2;; esac
printf '%s\n' "${2:-}" | grep -Eq '^[0-9]+\.[0-9]+(\.[0-9]+)?$' || exit 2
tag="$1-v$2"
test "$(git branch --show-current)" = main
test -z "$(git status --porcelain)" || { echo "Commit reviewed changes first"; exit 1; }
test "$(git remote get-url --push origin)" = 'https://github.com/Tanmayxbhadre/WaveOS.git' || exit 1
head=$(git rev-parse HEAD)
if git show-ref --verify --quiet "refs/tags/$tag"; then
  test "$(git rev-parse "$tag^{}")" = "$head" || exit 1
else
  git tag "$tag" "$head"
fi
git push --atomic origin "HEAD:refs/heads/main" "refs/tags/$tag"
refs=$(git ls-remote origin refs/heads/main "refs/tags/$tag")
for ref in refs/heads/main "refs/tags/$tag"; do
  test "$(printf '%s\n' "$refs" | awk -v ref="$ref" '$2==ref{print $1}')" = "$head"
done
echo "Verified $tag at $head"
