#!/bin/bash
# Squash-merge security PRs from joomla/cms-security into the existing clone, one commit per PR.
# Usage: secmerge.sh <pr-number>...      then continue with buildfrombump.sh
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

(($# > 0)) || die "usage: $0 <pr-number>..."
for pr in "$@"; do
    [[ $pr =~ ^[0-9]+$ ]] || die "not a PR number: $pr"
done

enter_dir "$CMS_DIR"
if ! git remote get-url security >/dev/null 2>&1; then
    run git remote add security "$SECURITY_REMOTE_URL"
    run git remote set-url --push security no-push
fi
pause "Next: squash-merge security PRs $*."
for pr in "$@"; do
    run git fetch security "pull/$pr/head:security-$pr"
    run git merge --squash "security-$pr"
    run git commit -am "Prepare Joomla! $version"
done
git log --oneline -n $(($# + 1))
echo "Next: buildfrombump.sh"
