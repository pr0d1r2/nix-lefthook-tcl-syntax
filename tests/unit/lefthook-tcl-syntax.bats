#!/usr/bin/env bats

setup_file() {
    TCL_SYNTAX_OUT="$(nix build "$BATS_TEST_DIRNAME/../..#default" --no-link --print-out-paths)"
    export TCL_SYNTAX_OUT
}
setup() {
    load "${BATS_LIB_PATH}/bats-support/load.bash"
    load "${BATS_LIB_PATH}/bats-assert/load.bash"

    REPO_ROOT="$BATS_TEST_DIRNAME/../.."
    TMP="$BATS_TEST_TMPDIR"
    PATH="$TCL_SYNTAX_OUT/bin:$PATH"
}
@test "hook" {
    run grep -cF 'glob: "*.{tcl,exp}"' "$REPO_ROOT/lefthook-remote.yml"
    assert_success
    assert_output 2
}
@test "sha" {
    run sh -c '
        awk '\''
            $1 == "uses:" {
                quoted = $2 ~ /^".*"$/
                value = $2
                sub(/^"/, "", value)
                sub(/"$/, "", value)
                fields = split(value, target, "@")
                if (target[1] == "pr0d1r2/set-and-setting/.github/workflows/guardrails.yml") {
                    references++
                    if (!quoted && fields == 2 && length(target[2]) == 40 && target[2] !~ /[^0-9a-f]/) {
                        pinned++
                    }
                }
            }
            END { exit !(references == 1 && pinned == 1) }
        '\'' "$1"
    ' sh "$REPO_ROOT/.github/workflows/ci.yml"
    assert_success
    assert_output ""
}
@test "extra quote" {
    run sh -c '
        { cat "$1"; sed "s/^\([[:space:]]*uses:[[:space:]]*\)\(.*\)$/\1\"\2\"/" "$1"; } > "$BATS_TEST_TMPDIR/ci.yml" &&
        test "$(grep -Ec "^[[:space:]]*uses:[[:space:]]*\\\"?pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@" "$BATS_TEST_TMPDIR/ci.yml")" -ne 1
    ' sh "$REPO_ROOT/.github/workflows/ci.yml"
    assert_success
}
@test "quote commit" {
    run sh -c '
        sed "s/^\\([[:space:]]*uses:[[:space:]]*\\)\\(.*\\)$/\\1\"\\2\"/" "$1" > "$BATS_TEST_TMPDIR/ci.yml" &&
        test "$(grep -Ec "^[[:space:]]*uses:[[:space:]]*pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@[0-9a-f]{40}([[:space:]]+(#.*)?)?$" "$BATS_TEST_TMPDIR/ci.yml")" -eq 0
    ' sh "$REPO_ROOT/.github/workflows/ci.yml"
    assert_success
}
@test "mismatch" {
    run sh -c '
        sed "s/^[[:space:]]*uses: /&\"/; s/\$/x/" "$1" > "$BATS_TEST_TMPDIR/ci.yml" &&
        test "$(grep -Ec "^[[:space:]]*uses:[[:space:]]*(pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@[^[:space:]\"#]+|\"pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@[^\"]+\")[[:space:]]*(#.*)?$" "$BATS_TEST_TMPDIR/ci.yml")" -eq 0
    ' sh "$REPO_ROOT/.github/workflows/ci.yml"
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
    echo 'hello' > "$TMP/readme.md"
    run lefthook-tcl-syntax "$TMP/readme.md"
    assert_success
}
@test "valid" {
    cat > "$TMP/good.tcl" <<'TCL'
proc hello {} {
    puts "hello"
}
TCL
    run lefthook-tcl-syntax "$TMP/good.tcl"
    assert_success
}
@test "brace" {
    cat > "$TMP/bad.tcl" <<'TCL'
proc hello {} {
    puts "hello"
TCL
    run lefthook-tcl-syntax "$TMP/bad.tcl"
    assert_failure
}
@test "bracket" {
    cat > "$TMP/bad.tcl" <<'TCL'
set x [expr 1 + 2
TCL
    run lefthook-tcl-syntax "$TMP/bad.tcl"
    assert_failure
}
@test "quote" {
    cat > "$TMP/bad.tcl" <<'TCL'
set x "hello
TCL
    run lefthook-tcl-syntax "$TMP/bad.tcl"
    assert_failure
}
@test "exp" {
    cat > "$TMP/good.exp" <<'TCL'
expect "hello"
TCL
    run lefthook-tcl-syntax "$TMP/good.exp"
    assert_success
}
@test "hash" {
    cat > "$TMP/bad.tcl" <<'TCL'
set mylist {
    item1
    # this is not a comment
    item2
}
TCL
    run lefthook-tcl-syntax "$TMP/bad.tcl"
    assert_failure
}
@test "comment" {
    cat > "$TMP/good.tcl" <<'TCL'
proc hello {} {
    # this is a real comment
    puts "hello"
}
TCL
    run lefthook-tcl-syntax "$TMP/good.tcl"
    assert_success
}
@test "nested" {
    cat > "$TMP/bad.tcl" <<'TCL'
set config {key {val}
    # literal not a comment
    key2 val2
}
TCL
    run lefthook-tcl-syntax "$TMP/bad.tcl"
    assert_failure
}
@test "multi" {
    cat > "$TMP/good.tcl" <<'TCL'
puts "ok"
TCL
    cat > "$TMP/bad.tcl" <<'TCL'
proc hello {} {
TCL
    run lefthook-tcl-syntax "$TMP/good.tcl" "$TMP/bad.tcl"
    assert_failure
}
