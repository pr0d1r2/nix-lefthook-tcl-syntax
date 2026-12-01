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
@test "remote hook includes both Tcl and Expect files" {
    run grep -cF 'glob: "*.{tcl,exp}"' "$REPO_ROOT/lefthook-remote.yml"
    assert_success
    assert_output 2
}
@test "guardrails workflow uses a full commit SHA" {
    run sh -c '
        reference=$(sed -n "s/^[[:space:]]*uses:[[:space:]]*//p" "$1") || exit 1
        test "$(printf "%s\\n" "$reference" | wc -l)" -eq 1 || exit 1
        reference=${reference%%[[:space:]]#*}
        case "$reference" in
            pr0d1r2/set-and-setting/.github/workflows/guardrails.yml@*) ;;
            *) exit 1 ;;
        esac
        sha=${reference#pr0d1r2/set-and-setting/.github/workflows/guardrails.yml@}
        test "${#sha}" -eq 40 || exit 1
        case "$sha" in
            *[!0-9a-f]*|"") exit 1 ;;
        esac
    ' sh "$REPO_ROOT/.github/workflows/ci.yml"
    assert_success
}
@test "guardrails workflow rejects quoted commit references" {
    run sh -c '
        sed "s/^\\([[:space:]]*uses:[[:space:]]*\\)\\(.*\\)$/\\1\"\\2\"/" "$1" > "$BATS_TEST_TMPDIR/ci.yml" &&
        test "$(grep -Ec "^[[:space:]]*uses:[[:space:]]*pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@[0-9a-f]{40}([[:space:]]+(#.*)?)?$" "$BATS_TEST_TMPDIR/ci.yml")" -eq 0
    ' sh "$REPO_ROOT/.github/workflows/ci.yml"
    assert_success
}
@test "guardrails workflow rejects mismatched quotes" {
    run sh -c '
        sed "s/^[[:space:]]*uses: /&\"/; s/\$/x/" "$1" > "$BATS_TEST_TMPDIR/ci.yml" &&
        test "$(grep -Ec "^[[:space:]]*uses:[[:space:]]*(pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@[^[:space:]\"#]+|\"pr0d1r2/set-and-setting/\\.github/workflows/guardrails\\.yml@[^\"]+\")[[:space:]]*(#.*)?$" "$BATS_TEST_TMPDIR/ci.yml")" -eq 0
    ' sh "$REPO_ROOT/.github/workflows/ci.yml"
    assert_success
}
@test "no args pass" {
    run lefthook-tcl-syntax
    assert_success
}
@test "missing file is skipped" {
    run lefthook-tcl-syntax /nonexistent/file.tcl
    assert_success
}
@test "non-tcl files are skipped" {
    echo 'hello' > "$TMP/readme.md"
    run lefthook-tcl-syntax "$TMP/readme.md"
    assert_success
}
@test "valid tcl passes" {
    cat > "$TMP/good.tcl" <<'TCL'
proc hello {} {
    puts "hello"
}
TCL
    run lefthook-tcl-syntax "$TMP/good.tcl"
    assert_success
}
@test "unclosed brace fails" {
    cat > "$TMP/bad.tcl" <<'TCL'
proc hello {} {
    puts "hello"
TCL
    run lefthook-tcl-syntax "$TMP/bad.tcl"
    assert_failure
}
@test "unclosed bracket fails" {
    cat > "$TMP/bad.tcl" <<'TCL'
set x [expr 1 + 2
TCL
    run lefthook-tcl-syntax "$TMP/bad.tcl"
    assert_failure
}
@test "unclosed quote fails" {
    cat > "$TMP/bad.tcl" <<'TCL'
set x "hello
TCL
    run lefthook-tcl-syntax "$TMP/bad.tcl"
    assert_failure
}
@test ".exp files are accepted" {
    cat > "$TMP/good.exp" <<'TCL'
expect "hello"
TCL
    run lefthook-tcl-syntax "$TMP/good.exp"
    assert_success
}
@test "hash inside set brace block fails" {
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
@test "hash inside proc body is fine" {
    cat > "$TMP/good.tcl" <<'TCL'
proc hello {} {
    # this is a real comment
    puts "hello"
}
TCL
    run lefthook-tcl-syntax "$TMP/good.tcl"
    assert_success
}
@test "hash in set block with nested braces on opening line fails" {
    cat > "$TMP/bad.tcl" <<'TCL'
set config {key {val}
    # literal not a comment
    key2 val2
}
TCL
    run lefthook-tcl-syntax "$TMP/bad.tcl"
    assert_failure
}
@test "multiple files: only bad one fails" {
    cat > "$TMP/good.tcl" <<'TCL'
puts "ok"
TCL
    cat > "$TMP/bad.tcl" <<'TCL'
proc hello {} {
TCL
    run lefthook-tcl-syntax "$TMP/good.tcl" "$TMP/bad.tcl"
    assert_failure
}
