#!/bin/bash
# Verify the transferred packages in transfer/ (or the directory given as $1) against
# checksums.txt, checksums_update.txt and github_release.txt. Read-only; exits 1 on any mismatch.
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

TRANSFER_DIR=${1:-transfer}
[[ $TRANSFER_DIR == /* ]] || TRANSFER_DIR="$WORK_DIR/$TRANSFER_DIR"
[[ -d $TRANSFER_DIR ]] || die "$TRANSFER_DIR does not exist"
cd "$TRANSFER_DIR"
PACKAGES_DIR="packages"
[[ -d $PACKAGES_DIR ]] || die "$PWD/$PACKAGES_DIR does not exist"

failures=0
checked=0

ok() {
    echo "  OK    $*"
    checked=$((checked + 1))
}

fail() {
    echo "  FAIL  $*"
    failures=$((failures + 1))
}

# check_hash <algo> <file> <expected>
check_hash() {
    local algo=$1 file=$2 expected=$3 actual
    if [[ ! -f $PACKAGES_DIR/$file ]]; then
        fail "$file: missing in $PACKAGES_DIR/"
        return
    fi
    actual=$("${algo}sum" -- "$PACKAGES_DIR/$file" | cut -d' ' -f1)
    if [[ $actual == "${expected,,}" ]]; then
        ok "$file $algo"
    else
        fail "$file $algo: expected $expected, got $actual"
    fi
}

echo
echo "Checking $PWD/$PACKAGES_DIR"

echo
echo "Packages:"
declare -A listed=()
shopt -s nullglob
packages=("$PACKAGES_DIR"/*)
((${#packages[@]})) || fail "no packages in $PACKAGES_DIR/"
for path in "${packages[@]}"; do
    name=$(basename "$path")
    if [[ $name == Joomla_"$version"-* ]]; then
        ok "$name (version $version)"
    else
        fail "$name: name does not contain version $version"
    fi
done

echo
echo "checksums.txt:"
if [[ -f checksums.txt ]]; then
    file=""
    while IFS= read -r line; do
        line=${line%$'\r'}
        if [[ $line =~ ^Filename:[[:space:]]*(.+)$ ]]; then
            file=${BASH_REMATCH[1]}
            listed[$file]=1
        elif [[ $line =~ ^(sha256|sha384|sha512):[[:space:]]*([0-9a-fA-F]+)$ ]]; then
            [[ -n $file ]] || { fail "checksums.txt: ${BASH_REMATCH[1]} line before any Filename"; continue; }
            check_hash "${BASH_REMATCH[1]}" "$file" "${BASH_REMATCH[2]}"
        fi
    done < checksums.txt
    for path in "${packages[@]}"; do
        name=$(basename "$path")
        [[ -n ${listed[$name]:-} ]] || fail "$name: not listed in checksums.txt"
    done
else
    fail "checksums.txt does not exist"
fi

echo
echo "checksums_update.txt (update server, Update_Package.zip):"
candidates=("$PACKAGES_DIR"/*-Update_Package.zip)
if ((${#candidates[@]} != 1)); then
    fail "expected exactly one *-Update_Package.zip, found ${#candidates[@]}"
elif [[ -f checksums_update.txt ]]; then
    update_zip=$(basename "${candidates[0]}")
    found=0
    while IFS= read -r line; do
        if [[ $line =~ \<(sha256|sha384|sha512)\>([0-9a-fA-F]+)\</ ]]; then
            check_hash "${BASH_REMATCH[1]}" "$update_zip" "${BASH_REMATCH[2]}"
            found=$((found + 1))
        fi
    done < checksums_update.txt
    ((found == 3)) || fail "checksums_update.txt: expected 3 hashes, found $found"
else
    fail "checksums_update.txt does not exist"
fi

echo
echo "github_release.txt (download links and SHA-256):"
if [[ -f github_release.txt ]]; then
    found=0
    while IFS= read -r line; do
        if [[ $line =~ /releases/download/([^/]+)/([^\)]+)\).*\`([0-9a-fA-F]{64})\` ]]; then
            linktag=${BASH_REMATCH[1]} file=${BASH_REMATCH[2]} hash=${BASH_REMATCH[3]}
            found=$((found + 1))
            if [[ $linktag == "$tag" ]]; then
                ok "$file link tag $linktag"
            else
                fail "$file: link points to tag $linktag, expected $tag"
            fi
            check_hash sha256 "$file" "$hash"
        fi
    done < github_release.txt
    ((found == ${#packages[@]})) || fail "github_release.txt: $found download links, but ${#packages[@]} packages"
else
    fail "github_release.txt does not exist"
fi

echo
if ((failures)); then
    echo "FAILED: $failures problem(s), $checked check(s) passed."
    exit 1
fi
echo "All $checked checks passed."
