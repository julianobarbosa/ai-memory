#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/ai-memory-just-sync.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

source "$ROOT/scripts/just-sync-helpers.sh"

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

init_repo() {
    local path="$1"
    mkdir -p "$path"
    git -C "$path" init -q -b main
    git -C "$path" config user.name "ai-memory test"
    git -C "$path" config user.email "ai-memory-test@example.invalid"
    git -C "$path" config core.hooksPath /dev/null
    printf 'base\n' >"$path/base.txt"
    printf '# local ignore rules\n' >"$path/.gitignore"
    git -C "$path" add base.txt
    git -C "$path" add .gitignore
    git -C "$path" -c commit.gpgsign=false commit -qm "base"
}

# Allowed local edits include staged and partially staged .gitignore changes.
init_repo "$TMP_ROOT/filter"
(
    cd "$TMP_ROOT/filter"
    printf 'skills-lock.json\n' >.gitignore
    git add .gitignore
    [ -z "$(just_sync_dirty_changes)" ] \
        || fail "a staged .gitignore edit was reported dirty: $(just_sync_dirty_changes)"
    printf 'skills-lock.json\npersonal/\n' >.gitignore
    touch justfile mise.toml skills-lock.json
    [ -z "$(just_sync_dirty_changes)" ] \
        || fail "the allowed local files were reported dirty: $(just_sync_dirty_changes)"
    printf 'local tracked edit\n' >base.txt
    touch unrelated.txt
    grep -Fq 'unrelated.txt' <(just_sync_dirty_changes) \
        || fail "an unrelated untracked file was allowed"
    grep -Fq 'base.txt' <(just_sync_dirty_changes) \
        || fail "an unrelated tracked edit was allowed"
)

# Noncolliding checkout and merge operations continue to work.
for operation in checkout merge; do
    init_repo "$TMP_ROOT/control-$operation"
    (
        cd "$TMP_ROOT/control-$operation"
        git checkout -qb incoming
        printf 'incoming\n' >incoming.txt
        git add incoming.txt
        git -c commit.gpgsign=false commit -qm "incoming file"
        git checkout -q main
        printf 'private.txt\n' >.gitignore
        printf 'local-only contents\n' >private.txt
        if [ "$operation" = checkout ]; then
            just_sync_checkout incoming >/dev/null
        else
            just_sync_merge incoming --ff-only >/dev/null
        fi
        grep -Fq "local-only contents" private.txt \
            || fail "$operation changed an unrelated ignored file"
        [ -f incoming.txt ] || fail "$operation did not apply the incoming change"
    )
done

# A checkout must refuse to replace a colliding ignored file.
init_repo "$TMP_ROOT/checkout"
(
    cd "$TMP_ROOT/checkout"
    git checkout -qb incoming
    printf 'tracked incoming file\n' >collision.txt
    git add collision.txt
    git -c commit.gpgsign=false commit -qm "incoming file"
    git checkout -q main
        printf 'collision.txt\n' >.gitignore
        printf 'local-only contents\n' >collision.txt
        if just_sync_checkout incoming >"$TMP_ROOT/checkout.out" 2>&1; then
            fail "checkout accepted an ignored-file collision"
        fi
        grep -Fq "local-only contents" collision.txt || fail "checkout overwrote the local file"
)

# Both fast-forward and regular merges must preserve ignored local files.
for mode in ff regular; do
    init_repo "$TMP_ROOT/merge-$mode"
    (
        cd "$TMP_ROOT/merge-$mode"
        git checkout -qb incoming
        printf 'tracked incoming file\n' >collision.txt
        git add collision.txt
        git -c commit.gpgsign=false commit -qm "incoming file"
        git checkout -q main
        if [ "$mode" = regular ]; then
            printf 'local commit\n' >local.txt
            git add local.txt
            git -c commit.gpgsign=false commit -qm "local commit"
        fi
        printf 'collision.txt\n' >.gitignore
        printf 'local-only contents\n' >collision.txt
        if [ "$mode" = ff ]; then
            if just_sync_merge incoming --ff-only >"$TMP_ROOT/merge-$mode.out" 2>&1; then
                fail "fast-forward accepted an ignored-file collision"
            fi
        else
            if just_sync_merge incoming >"$TMP_ROOT/merge-$mode.out" 2>&1; then
                fail "merge accepted an ignored-file collision"
            fi
        fi
        grep -Fq "local-only contents" collision.txt || fail "$mode merge overwrote the local file"
        ! git rev-parse -q --verify MERGE_HEAD >/dev/null \
            || fail "$mode merge left an in-progress merge after refusing the collision"
    )
done

# Merge-state detection distinguishes an active conflict from an early refusal.
init_repo "$TMP_ROOT/conflict"
(
    cd "$TMP_ROOT/conflict"
    git checkout -qb incoming
    printf 'incoming\n' >base.txt
    git add base.txt
    git -c commit.gpgsign=false commit -qm "incoming edit"
    git checkout -q main
    printf 'local\n' >base.txt
    git add base.txt
    git -c commit.gpgsign=false commit -qm "local edit"
    git worktree add --detach "$TMP_ROOT/conflict-worktree" HEAD >/dev/null
)
(
    cd "$TMP_ROOT/conflict-worktree"
    ! just_sync_merge_in_progress || fail "merge state was reported before a merge"
    if just_sync_merge incoming >"$TMP_ROOT/conflict.out" 2>&1; then
        fail "conflicting merge unexpectedly succeeded"
    fi
    just_sync_merge_in_progress || fail "conflict merge state was not detected"
    just --working-directory "$TMP_ROOT/conflict-worktree" --justfile "$ROOT/justfile" abort \
        >"$TMP_ROOT/abort.out" 2>&1 \
        || fail "just abort failed: $(cat "$TMP_ROOT/abort.out")"
    ! just_sync_merge_in_progress || fail "just abort left the merge in progress"
)

printf 'just sync checks passed\n'
