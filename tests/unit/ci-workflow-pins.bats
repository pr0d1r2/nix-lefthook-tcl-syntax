#!/usr/bin/env bats

# Guard for the standard's ci-lint-sha check (#86): every `uses:` reference
# in every GitHub Actions workflow must be pinned to a full 40-character
# commit SHA. Only the canonical leaf guardrails caller may follow `main`.
# The assertions below avoid ERE interval expressions, which differ across
# check environments (SPEC B8, issue #130).

setup() {
    load "${BATS_LIB_PATH}/bats-support/load.bash"
    load "${BATS_LIB_PATH}/bats-assert/load.bash"

    REPO_ROOT="$BATS_TEST_DIRNAME/../.."
    BAD="$BATS_TEST_TMPDIR/bad-refs.txt"
}

collect_bad_refs() {
    : > "$BAD"
    for workflow in "$REPO_ROOT"/.github/workflows/*.yml "$REPO_ROOT"/.github/workflows/*.yaml; do
        [ -f "$workflow" ] || continue
        while IFS= read -r entry; do
            line=${entry%%:*}
            rest=${entry#*:}
            rest=${rest#*uses:}
            rest=$(printf %s "$rest" | sed 's/[[:space:]]*#.*$//')
            rest=${rest#"${rest%%[![:space:]]*}"}
            rest=${rest%"${rest##*[![:space:]]}"}
            rest=${rest#\"}
            rest=${rest%\"}
            rest=${rest#\'}
            rest=${rest%\'}
            case $rest in
                ./* | "pr0d1r2/set-and-setting/.github/workflows/guardrails.yml@main")
                    continue
                    ;;
                *@*) ;;
                *)
                    printf '%s:%s: %s\n' "$workflow" "$line" "$rest" >> "$BAD"
                    continue
                    ;;
            esac
            ref=${rest##*@}
            if [ ${#ref} -ne 40 ] || [ -n "$(printf %s "$ref" | tr -d '0-9a-fA-F')" ]; then
                printf '%s:%s: %s\n' "$workflow" "$line" "$rest" >> "$BAD"
            fi
        done < <(grep -En '^[[:space:]]*(-[[:space:]]*)?uses:' "$workflow")
    done
}

@test "every workflow uses reference is a full 40-character commit SHA" {
    collect_bad_refs
    run cat "$BAD"
    assert_success
    assert_output ""
}

@test "a mutable tag pin in any workflow is collected" {
    mkdir -p "$BATS_TEST_TMPDIR/.github/workflows"
    printf 'jobs:\n  x:\n    steps:\n      - uses: actions/checkout@v4\n' \
        > "$BATS_TEST_TMPDIR/.github/workflows/bad.yml"
    REPO_ROOT="$BATS_TEST_TMPDIR"
    collect_bad_refs
    run cat "$BAD"
    assert_success
    assert_output --partial "actions/checkout@v4"
}

@test "standard ci-lint-sha checker accepts every workflow" {
    if ! command -v lefthook-ci-lint-sha > /dev/null 2>&1; then
        skip "lefthook-ci-lint-sha is not in PATH yet"
    fi
    run lefthook-ci-lint-sha "$REPO_ROOT"/.github/workflows/*.yml
    assert_success
    assert_output ""
}
