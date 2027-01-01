#!/usr/bin/env bash

just_sync_dirty_changes() {
    git status --porcelain=v1 --untracked-files=all |
        awk '
            {
                status = substr($0, 1, 2)
                path = substr($0, 4)

                if (path == ".gitignore" && status ~ /M/) {
                    next
                }

                if (status == "??" &&
                    (path == "justfile" || path == "mise.toml" || path == "skills-lock.json")) {
                    next
                }

                print
            }
        '
}

just_sync_check_ignored_collisions() {
    local target="$1"
    local ignored_path incoming_path
    local -a ignored_paths=()
    local -a incoming_paths=()

    while IFS= read -r -d '' ignored_path; do
        ignored_paths+=("$ignored_path")
    done < <(git ls-files --others --ignored --exclude-standard -z)

    while IFS= read -r -d '' incoming_path; do
        incoming_paths+=("$incoming_path")
    done < <(git ls-tree -r --name-only -z "$target")

    if (( ${#ignored_paths[@]} == 0 )); then
        return 0
    fi

    for ignored_path in "${ignored_paths[@]}"; do
        for incoming_path in "${incoming_paths[@]}"; do
            case "$incoming_path" in
                "$ignored_path"|"$ignored_path"/*)
                    printf 'Error: %s would replace ignored local path %s\n' \
                        "$target" "$ignored_path" >&2
                    return 1
                    ;;
            esac
            case "$ignored_path" in
                "$incoming_path"/*)
                    printf 'Error: %s would replace ignored local path %s\n' \
                        "$target" "$ignored_path" >&2
                    return 1
                    ;;
            esac
        done
    done
}

just_sync_checkout() {
    local target="$1"
    just_sync_check_ignored_collisions "$target" || return
    git checkout --no-overwrite-ignore "$@"
}

just_sync_merge() {
    local target="$1"
    shift
    just_sync_check_ignored_collisions "$target" || return
    git merge --no-overwrite-ignore "$@" "$target"
}

just_sync_merge_in_progress() {
    git rev-parse -q --verify MERGE_HEAD >/dev/null
}
