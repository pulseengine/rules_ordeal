#!/usr/bin/env bash
# From ordeal v0.38.0 there is no x86_64-apple-darwin archive. The Intel Mac
# toolchain repo must then fail with a message saying so (and "build from
# source"), instead of a 404 or "no matching toolchain". Control: at 0.37.0
# the same repo still downloads its pinned, sha256-verified archive, so the
# refusal is gated on the version and not on the platform alone.
# Fetching the repo directly works on any host: only Intel Macs select it
# through toolchain resolution.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/intel-mac-refusal.XXXXXX")"
trap 'rm -rf "$work"' EXIT
fails=0

fetch() { # version -> output; exit status of bazel
  local dir="$work/v$1"
  mkdir -p "$dir"
  cat > "$dir/MODULE.bazel" <<MOD
module(name = "intel_mac_refusal", version = "0.0.0")
bazel_dep(name = "rules_ordeal", version = "0.1.0")
local_path_override(module_name = "rules_ordeal", path = "$root")
ordeal = use_extension("@rules_ordeal//ordeal:extensions.bzl", "ordeal")
ordeal.toolchain(version = "$1")
use_repo(ordeal, "ordeal_toolchains_x86_64_apple_darwin")
MOD
  : > "$dir/BUILD.bazel"
  (cd "$dir" && bazel query @ordeal_toolchains_x86_64_apple_darwin//:all 2>&1)
}

out="$(fetch 0.38.0)"; st=$?
if [ $st -ne 0 ] && printf '%s' "$out" | grep -q "ships no x86_64-apple-darwin (Intel macOS) binary" \
   && printf '%s' "$out" | grep -q "build from source"; then
  echo "PASS 0.38.0: Intel Mac repo refused with the message"
else
  echo "FAIL 0.38.0: expected the Intel macOS refusal (exit $st):"; printf '%s\n' "$out" | tail -15; fails=1
fi

out="$(fetch 0.37.0)"; st=$?
if [ $st -eq 0 ] && printf '%s' "$out" | grep -q "ordeal_toolchain_info"; then
  echo "PASS 0.37.0: Intel Mac archive still downloads (control)"
else
  echo "FAIL 0.37.0: control did not fetch (exit $st):"; printf '%s\n' "$out" | tail -15; fails=1
fi

# A project that names no version gets the default, which has no Intel macOS
# archive either. Resolve the toolchain for an Intel Mac host, as Bazel does
# there: the same message must come out. The same build for the real host is the
# control: the module still names the Intel Mac repo in use_repo, and that must
# not disturb other hosts.
dir="$work/no-version"
mkdir -p "$dir"
cat > "$dir/MODULE.bazel" <<MOD
module(name = "intel_mac_refusal", version = "0.0.0")
bazel_dep(name = "platforms", version = "0.0.10")
bazel_dep(name = "rules_ordeal", version = "0.1.0")
local_path_override(module_name = "rules_ordeal", path = "$root")
MOD
cat > "$dir/BUILD.bazel" <<'BUILD'
load("@rules_ordeal//ordeal:defs.bzl", "ordeal_check")

platform(
    name = "intel_mac",
    constraint_values = ["@platforms//os:macos", "@platforms//cpu:x86_64"],
)

ordeal_check(
    name = "gate",
    srcs = ["unsat.smt2"],
)
BUILD
cp "$root/examples/unsat.smt2" "$dir/"

out="$(cd "$dir" && bazel build --nobuild --host_platform=//:intel_mac --platforms=//:intel_mac //:gate 2>&1)"; st=$?
if [ $st -ne 0 ] && printf '%s' "$out" | grep -q "ships no x86_64-apple-darwin (Intel macOS) binary"; then
  echo "PASS no version, Intel Mac host: refused with the message"
else
  echo "FAIL no version, Intel Mac host: expected the refusal (exit $st):"; printf '%s\n' "$out" | tail -15; fails=1
fi

out="$(cd "$dir" && bazel build --nobuild //:gate 2>&1)"; st=$?
if [ $st -eq 0 ]; then
  echo "PASS no version, this host: resolves (control)"
else
  echo "FAIL no version, this host: did not resolve (exit $st):"; printf '%s\n' "$out" | tail -15; fails=1
fi
exit $fails
