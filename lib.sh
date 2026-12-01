# Shared helpers for the release scripts. Sourced, never run directly.
#
# Sourcing this file:
#   - enables strict mode (abort on the first failing command)
#   - changes into the work directory (parent of this repo, or $RELEASE_WORKDIR)
#   - loads the release config ($GLOBALS, default globals.sh) and derives tag, commit, next, ...
#   - prints the derived values so they can be checked

set -euo pipefail

TOOLS_DIR=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
WORK_DIR=${RELEASE_WORKDIR:-$(dirname "$TOOLS_DIR")}
GLOBALS=${GLOBALS:-globals.sh}

CMS_DIR="joomla-cms"
SECURITY_REMOTE_URL="git@github.com:joomla/cms-security.git"
UPSTREAM_URL="https://github.com/joomla/joomla-cms.git"

die() {
    echo "Error: $*" >&2
    exit 1
}

# Wait for Enter; Ctrl-C (or Ctrl-D) aborts the script.
pause() {
    read -r -p "$* [Enter = continue, Ctrl-C = abort] " _
}

# Print a command, then run it.
run() {
    echo "+ $*"
    "$@"
}

load_globals() {
    local file="$TOOLS_DIR/$GLOBALS"
    [[ -f $file ]] || die "$file does not exist"

    # Everything a globals file may set, so older snapshots that lack a value still work under set -u
    repoowner="" forkowner="" repository="" checkout=""
    majversion="" minversion="" patchversion=""
    oldmajversion="" oldminversion="" oldpatchversion=""
    extra="" extranum="" oldextra="" oldextranum="" extranext="" extranumnext=""
    codename="" reldate="" revdate="" previoustag="" infourl="" upmergeBranch=""

    # shellcheck source=globals.sh
    . "$file"

    [[ $majversion =~ ^[0-9]+$ && $minversion =~ ^[0-9]+$ && $patchversion =~ ^[0-9]+$ ]] \
        || die "majversion/minversion/patchversion in $GLOBALS must be numbers"

    repoowner=${repoowner:-joomla}
    forkowner=${forkowner:-MacJoom}
    repository=${repository:-https://github.com/$repoowner/joomla-cms.git}
    checkout=${checkout:-$majversion.$minversion-dev}
    # Older globals files escaped the slashes for sed; scripts escape where needed now
    infourl=${infourl//\\\//\/}

    version="$majversion.$minversion.$patchversion"
    nextpatchversion=$((patchversion + 1))
    if [[ -z $extra ]]; then
        branch="$version-stable"
        tag="$version"
        commit="Joomla! $version Stable"
        next="$majversion.$minversion.$nextpatchversion"
    else
        branch="$version-$extra"
        tag="$version-$extra$extranum"
        commit="Joomla! $version ${extra^} $extranum"
        next="$version-$extranext$extranumnext"
    fi

    # Default: the previous minor (X.0 takes the previous major's .4); globals.sh may override
    if [[ -z $upmergeBranch ]]; then
        if ((minversion > 0)); then
            upmergeBranch="$majversion.$((minversion - 1))-dev"
        else
            upmergeBranch="$((majversion - 1)).4-dev"
        fi
    fi
}

print_config() {
    echo "Config:         $GLOBALS"
    echo "Work dir:       $WORK_DIR"
    echo "Repository:     $repository"
    echo "Checkout:       $checkout"
    echo "Branch:         $branch"
    echo "Tag:            $tag"
    echo "Commit:         $commit"
    echo "Next:           $next"
    echo "Release date:   $reldate"
    echo "Reset-dev date: $revdate"
    echo "Codename:       $codename"
    echo "Infourl:        $infourl"
    echo "Previous tag:   $previoustag (GitHub text)"
    echo "Upmerge branch: $upmergeBranch"
}

# GPG pinentry needs the terminal for signing tags
export_gpg_tty() {
    GPG_TTY=$(tty) || GPG_TTY=""
    export GPG_TTY
}

# clone_fresh <dir> [<branch>]: delete <dir>, clone $repository into it, optionally check out <branch>.
# Leaves the caller inside <dir>.
clone_fresh() {
    local dir=$1 ref=${2:-}
    pause "This DELETES $WORK_DIR/$dir and clones $repository."
    rm -rf -- "$dir"
    run git clone "$repository" "$dir"
    cd "$dir"
    if [[ -n $ref ]]; then
        run git checkout "$ref"
    fi
}

# Install ../config.git.<owner> as .git/config (signing key and push token). Run inside a clone.
install_git_config() {
    local config="$WORK_DIR/config.git.$1"
    [[ -f $config ]] || die "$config does not exist"
    cp -f "$config" .git/config
}

# Fail before deleting anything if the git config template is missing
require_git_config() {
    [[ -f $WORK_DIR/config.git.$1 ]] || die "$WORK_DIR/config.git.$1 does not exist"
}

enter_dir() {
    [[ -d $WORK_DIR/$1 ]] || die "$WORK_DIR/$1 does not exist"
    cd "$WORK_DIR/$1"
}

bump_release() {
    pause "Next: build/bump.php to $tag."
    run php build/bump.php -v "$tag" -c "$codename" -d "$reldate"
}

commit_and_tag() {
    run git commit -am "$commit"
    run git tag -s -m "$commit" "$tag"
}

build_packages() {
    pause "Next: build/build.php."
    run php build/build.php
    echo "Packages: $PWD/build/tmp/packages"
}

cd "$WORK_DIR"
load_globals
print_config
export_gpg_tty
