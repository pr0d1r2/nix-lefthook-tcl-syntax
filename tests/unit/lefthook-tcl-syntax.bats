#!/bin/bash

setup_file() {
    OUT="$(nix build "$BATS_TEST_DIRNAME/../..#default" --no-link --print-out-paths)"
    export OUT
}
setup() {
    load "${BATS_LIB_PATH}/bats-support/load.bash"
    load "${BATS_LIB_PATH}/bats-assert/load.bash"

    REPO_ROOT="$BATS_TEST_DIRNAME/../.."
    T="$BATS_TEST_TMPDIR"
    PATH="$OUT/bin:$PATH"
}
@test "hook" {
    run grep -cF 'glob: "*.{tcl,exp}"' "$REPO_ROOT/lefthook-remote.yml"
    assert_success
    assert_output 2
}
@test "sha" {
    run grep -Ec '^[[:space:]]*uses:[[:space:]]*"?pr0d1r2/set-and-setting/\.github/workflows/guardrails\.yml@' "$REPO_ROOT/.github/workflows/ci.yml"
    assert_success
    assert_output "1"
    # Avoid shell-specific substring/character-class expansion here; the check
    # must behave the same under every /bin/sh used by the CI matrix.
    run awk '
        /^[[:space:]]*uses:[[:space:]]*pr0d1r2\/set-and-setting\/\.github\/workflows\/guardrails\.yml@/ {
            sub(/^[[:space:]]*uses:[[:space:]]*pr0d1r2\/set-and-setting\/\.github\/workflows\/guardrails\.yml@/, "")
            sub(/[[:space:]]+#.*/, "")
            gsub(/[[:space:]]+$/, "")
            if (length($0) != 40 || $0 !~ /^[0-9a-f]+$/) exit 1
            matches++
        }
        END { exit matches == 1 ? 0 : 1 }
    ' "$REPO_ROOT/.github/workflows/ci.yml"
    assert_success
}
@test "extra" {
    run sh -c '
{ cat "$1"; sed "s/^\([[:space:]]*uses:[[:space:]]*\)\(.*\)$/\1\"\2\"/" "$1"; } > "$2/ci.yml" &&
        test "$(grep -Ec "^[[:space:]]*uses:[[:space:]]*\\\"?pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@" "$2/ci.yml")" -ne 1
    ' sh "$REPO_ROOT/.github/workflows/ci.yml" "$T"
    assert_success
}
@test "quoted" {
    run sh -c '
sed "s/^\\([[:space:]]*uses:[[:space:]]*\\)\\(.*\\)$/\\1\"\\2\"/" "$1" > "$2/ci.yml" &&
        test "$(grep -Ec "^[[:space:]]*uses:[[:space:]]*pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@[0-9a-f]{40}([[:space:]]+(#.*)?)?$" "$2/ci.yml")" -eq 0
    ' sh "$REPO_ROOT/.github/workflows/ci.yml" "$T"
    assert_success
}
@test "bad" {
    run sh -c '
sed "s/^[[:space:]]*uses: /&\"/; s/\$/x/" "$1" > "$2/ci.yml" &&
        test "$(grep -Ec "^[[:space:]]*uses:[[:space:]]*(pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@[^[:space:]\"#]+|\"pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@[^\"]+\")[[:space:]]*(#.*)?$" "$2/ci.yml")" -eq 0
    ' sh "$REPO_ROOT/.github/workflows/ci.yml" "$T"
    assert_success
}
@test "none" {
    run lefthook-tcl-syntax
    assert_success
}
@test "missing" {
    run lefthook-tcl-syntax /nonexistent/file.tcl
    assert_success
}
@test "skip" {
    echo 'hello' > "$T/readme.md"
    run lefthook-tcl-syntax "$T/readme.md"
    assert_success
}
@test "valid" {
    cat > "$T/good.tcl" <<'TCL'
proc hello {} { puts "hello" }
TCL
    run lefthook-tcl-syntax "$T/good.tcl"
    assert_success
}
@test "brace" {
    cat > "$T/bad.tcl" <<'TCL'
proc hello {} {
puts "hello"
TCL
    run lefthook-tcl-syntax "$T/bad.tcl"
    assert_failure
}
@test "bracket" {
    cat > "$T/bad.tcl" <<'TCL'
set x [expr 1 + 2
TCL
    run lefthook-tcl-syntax "$T/bad.tcl"
    assert_failure
}
@test "quote" {
    cat > "$T/bad.tcl" <<'TCL'
set x "hello
TCL
    run lefthook-tcl-syntax "$T/bad.tcl"
    assert_failure
}
@test "exp" {
    cat > "$T/good.exp" <<'TCL'
expect "hello"
TCL
    run lefthook-tcl-syntax "$T/good.exp"
    assert_success
}
@test "hash literal is rejected" {
    cat > "$T/good.tcl" <<'TCL'
set mylist {
item1
# this is not a comment
item2
}
TCL
    run lefthook-tcl-syntax "$T/good.tcl"
    assert_failure
}
@test "comment" {
    cat > "$T/good.tcl" <<'TCL'
proc hello {} {
# this is a real comment
puts "hello"
}
TCL
    run lefthook-tcl-syntax "$T/good.tcl"
    assert_success
}
@test "hash literal in nested set block is rejected" {
    cat > "$T/good.tcl" <<'TCL'
set config {key {val}
# literal not a comment
key2 val2
}
TCL
    run lefthook-tcl-syntax "$T/good.tcl"
    assert_failure
}
@test "multi" {
    cat > "$T/good.tcl" <<'TCL'
puts "ok"
TCL
    cat > "$T/bad.tcl" <<'TCL'
proc hello {} {
TCL
    run lefthook-tcl-syntax "$T/good.tcl" "$T/bad.tcl"
    assert_failure
}
