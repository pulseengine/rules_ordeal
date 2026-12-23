#!/usr/bin/env bash
# Which ordeal does a project get? The answer is read from the gate line of a
# real ordeal_check run, so it covers the whole path: module extension,
# toolchain registration and resolution.
#  1. a project that only adds rules_ordeal gets _DEFAULT_VERSION. Until
#     0.39.1 it got 0.16.1, because this module's own MODULE.bazel named that
#     version (affected by GHSA-xfxf-qxr3-435x);
#  2. ordeal.toolchain() without a version gets _DEFAULT_VERSION too;
#  3. a version named by the project itself wins (control: a check that always
#     finds the default would fail here).
# The version in the README's example must be the default as well.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/default-version.XXXXXX")"
trap 'rm -rf "$work"' EXIT
fails=0

default="$(sed -n 's/^_DEFAULT_VERSION = "\(.*\)"$/\1/p' "$root/ordeal/extensions.bzl")"
[ -n "$default" ] || { echo "FAIL no _DEFAULT_VERSION in ordeal/extensions.bzl"; exit 1; }
own="0.38.1"
[ "$own" != "$default" ] || { echo "FAIL the control version must differ from the default"; exit 1; }

check() { # name, expected version, extra MODULE.bazel lines
  local dir="$work/$1" out st got
  mkdir -p "$dir"
  cat > "$dir/MODULE.bazel" <<MOD
module(name = "default_version", version = "0.0.0")
bazel_dep(name = "rules_ordeal", version = "0.1.0")
local_path_override(module_name = "rules_ordeal", path = "$root")
$3
MOD
  cat > "$dir/BUILD.bazel" <<'BUILD'
load("@rules_ordeal//ordeal:defs.bzl", "ordeal_check")

ordeal_check(
    name = "gate",
    srcs = ["unsat.smt2"],
)
BUILD
  cp "$root/examples/unsat.smt2" "$root/.bazelversion" "$dir/"
  out="$(cd "$dir" && bazel test //:gate --test_output=all 2>&1)"; st=$?
  (cd "$dir" && bazel shutdown >/dev/null 2>&1)
  got="$(printf '%s\n' "$out" | sed -n 's/.*ordeal check gate (ordeal \([^)]*\)).*/\1/p' | head -1)"
  if [ $st -eq 0 ] && [ "$got" = "$2" ]; then
    echo "PASS $1: ordeal $got"
  else
    echo "FAIL $1: got '$got', want '$2' (bazel exit $st)"; fails=1
    [ $st -eq 0 ] || printf '%s\n' "$out" | tail -15
  fi
}

use='ordeal = use_extension("@rules_ordeal//ordeal:extensions.bzl", "ordeal")'
check only-bazel-dep "$default" ""
check empty-toolchain-call "$default" "$use
ordeal.toolchain()"
check own-version "$own" "$use
ordeal.toolchain(version = \"$own\")"

readme="$(sed -n 's/^ordeal\.toolchain(version = "\(.*\)")$/\1/p' "$root/README.md")"
if [ "$readme" = "$default" ]; then
  echo "PASS README example: $readme"
else
  echo "FAIL README example names '$readme', the default is '$default'"; fails=1
fi
exit $fails
