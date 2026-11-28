#!/usr/bin/env bash
# Rebuild local commits as code-only commits for the public GitHub remote.
# Each new commit's tree = the allowlisted paths from the local commit, with
# everything else frozen at the previous filtered commit (data/, art/,
# assets/models stay local). BBC Sound Effects clips (RemArc licence, no
# redistribution) are always removed. Messages, authors and dates are kept.
# Usage: tools/push-filtered.sh <last-local-already-pushed> <remote-tip> [--push]
# Prints the new tip; with --push, pushes it to origin by SHA.
set -euo pipefail
base_local=$1; remote_tip=$2; push=${3:-}
branch=codex/port-indian-rail-assets
ALLOW=(.gitattributes .github .gitignore .mcp.json AGENTS.md CLAUDE.md addons docs export_presets.cfg game persistence project.godot sim tests tools assets/sounds assets/ui assets/polyhaven)
EXCLUDE_RE='^assets/sounds/stopping/clank-[^/]*$'
export GIT_INDEX_FILE=$(mktemp -u "${TMPDIR:-/tmp}/filtered-index.XXXXXX")
trap 'rm -f "$GIT_INDEX_FILE"' EXIT
parent=$remote_tip
for commit in $(git rev-list --reverse "$base_local..HEAD"); do
	git read-tree "$parent^{tree}"
	for path in "${ALLOW[@]}"; do
		git rm -r -f --cached -q --ignore-unmatch -- "$path" >/dev/null
		entry=$(git ls-tree "$commit" -- "$path" || true)
		[ -z "$entry" ] && continue
		mode=$(echo "$entry" | awk '{print $1}'); type=$(echo "$entry" | awk '{print $2}'); sha=$(echo "$entry" | awk '{print $3}')
		if [ "$type" = tree ]; then git read-tree --prefix="$path/" "$sha"
		else git update-index --add --cacheinfo "$mode,$sha,$path"; fi
	done
	{ git ls-files | grep -E "$EXCLUDE_RE" || true; } | while read -r f; do git rm -f --cached -q -- "$f"; done
	tree=$(git write-tree)
	export GIT_AUTHOR_NAME=$(git log -1 --format=%an "$commit") GIT_AUTHOR_EMAIL=$(git log -1 --format=%ae "$commit") GIT_AUTHOR_DATE=$(git log -1 --format=%aD "$commit")
	export GIT_COMMITTER_NAME=$(git log -1 --format=%cn "$commit") GIT_COMMITTER_EMAIL=$(git log -1 --format=%ce "$commit") GIT_COMMITTER_DATE=$(git log -1 --format=%cD "$commit")
	parent=$(git log -1 --format=%B "$commit" | git commit-tree "$tree" -p "$parent")
done
echo "$parent"
if [ "$push" = --push ]; then
	git -c credential.helper= -c "credential.helper=!'/c/Program Files/GitHub CLI/gh' auth git-credential" push origin "$parent:refs/heads/$branch"
fi
