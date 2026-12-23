<div align="center">

# rules_ordeal

<sup>Bazel rules for ordeal certificate-checked SMT verification</sup>

&nbsp;

![Bazel](https://img.shields.io/badge/Bazel-43A047?style=flat-square&logo=bazel&logoColor=white&labelColor=1a1b27)
![Certificate Checked](https://img.shields.io/badge/Certificate_Checked-00C853?style=flat-square&logoColor=white&labelColor=1a1b27)
![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square&labelColor=1a1b27)

</div>

&nbsp;

Bazel rules for [ordeal](https://github.com/pulseengine/ordeal) — invoke the
certificate-checked QF_BV SMT solver as a hermetic build/CI verification gate.
Downloads a pinned ordeal release binary per platform (sha256-verified against
the release's `SHA256SUMS.txt`) and wires it up as a Bazel toolchain.

> [!NOTE]
> Part of the PulseEngine toolchain, paralleling `rules_verus`. ordeal only
> ever reports `unsat` after its LRAT certificate re-checked, so a green gate
> carries evidence, not just an exit code.

## Quick Start

### 1. Add to MODULE.bazel

```starlark
bazel_dep(name = "rules_ordeal", version = "0.1.0")

git_override(
    module_name = "rules_ordeal",
    remote = "https://github.com/pulseengine/rules_ordeal.git",
    commit = "<latest-commit>",
)

# Configure the ordeal toolchain — downloads the pinned, sha256-verified
# release binary for the host platform.
ordeal = use_extension("@rules_ordeal//ordeal:extensions.bzl", "ordeal")
ordeal.toolchain(version = "0.39.1")
use_repo(ordeal, "ordeal_toolchains")
register_toolchains("@ordeal_toolchains//:all")
```

### 2. Gate a QF_BV obligation

```starlark
load("@rules_ordeal//ordeal:defs.bzl", "ordeal_check")

# Each .smt2 file must decide `unsat` (the obligation holds, with a
# checker-validated LRAT certificate). A `sat`, `unknown`, or error verdict
# fails the test — the verdict TEXT is checked, because `ordeal check`
# exits 0 for cleanly decided `sat` too.
ordeal_check(
    name = "smoke",
    srcs = ["unsat.smt2"],
)
```

```
$ bazel test //:smoke
=== ordeal check gate (ordeal 0.39.1) ===
PASS  unsat.smt2: unsat (checker-validated LRAT certificate)
=== PASSED ===
```

### 3. Discharge Verus `by (bit_vector)` obligations (bonus)

```starlark
load("@rules_ordeal//ordeal:defs.bzl", "ordeal_verus_check")

# srcs are Verus --log-all query logs. Runs `ordeal verus` on each;
# passes iff every bitvector obligation discharges as checker-validated
# `unsat` (here the exit code IS authoritative). With cert_out = True the
# LRAT certificates land in the test's undeclared outputs (outputs.zip).
ordeal_verus_check(
    name = "verus_obligations",
    srcs = ["verus_bv_obligation.smt2"],
    cert_out = True,
)
```

Note: `--cert-out` belongs to `ordeal verus` only; `ordeal check` takes no
flags, so `ordeal_check` has no `cert_out` attribute.

## Rules

| Rule | Kind | Gate |
|------|------|------|
| `ordeal_check(name, srcs)` | test | every `.smt2` src must print the verdict `unsat` |
| `ordeal_verus_check(name, srcs, cert_out)` | test | every Verus bitvector obligation log must discharge (`ordeal verus` exit 0) |

Both are macros over `ordeal_check_test` / `ordeal_verus_check_test` (Bazel
requires test rule class names to end in `_test`); the `*_test` names are
exported from `defs.bzl` too.

## Pinned versions

`ordeal.toolchain(version = ...)` resolves against a built-in table of
sha256 hashes taken from each release's `SHA256SUMS.txt`. The table is
`_KNOWN_VERSIONS` in [`ordeal/extensions.bzl`](ordeal/extensions.bzl); without
a version you get `_DEFAULT_VERSION` from the same file.

**Do not pin a version below 0.22.1.** ordeal 0.2.0 up to, but not including,
0.22.1 can report a wrong `unsat` for shifts and rotations at widths that are
not a power of two
([GHSA-xfxf-qxr3-435x](https://github.com/pulseengine/ordeal/security/advisories/GHSA-xfxf-qxr3-435x)).
Up to 0.39.0, `ordeal verus` could also report success for a log that joins
several obligations although one of them was false. The older hashes stay in
the table so that existing pins still resolve.

For versions not in the table, pass per-platform hashes explicitly:
`ordeal.toolchain(version = "X.Y.Z", sha256 = {"aarch64-apple-darwin": "..."})`.

**No Intel macOS from ordeal v0.38.0 on.** ordeal no longer publishes
`x86_64-apple-darwin` (Intel macOS) archives from v0.38.0. On an Intel Mac,
a v0.38.0 or later pin, or naming no version, fails when the toolchain is
resolved, with a message saying so. Intel Mac users: build from source, or pin 0.37.0 or older.

## Examples

[`examples/`](examples/) is a self-contained consumer module (via
`local_path_override`) and the CI integration test bed:

```
cd examples && bazel test //...
```

It demonstrates the positive gate (`//:smoke`), the negative case
(`//:sat_must_fail` proves a satisfiable query FAILS `ordeal_check` with the
right message), and a real Verus obligation log (`//:verus_obligations`,
fixture from ordeal's own test suite).

## Architecture

- `ordeal/extensions.bzl` — bzlmod module extension; per-platform download
  repos plus a hub repo (`@ordeal_toolchains`) that declares one
  `toolchain()` per platform, so `register_toolchains("@ordeal_toolchains//:all")`
  registers all of them and native resolution picks the host's.
- `ordeal/private/repo.bzl` — repository rule: fetches
  `ordeal-v{version}-{triple}.tar.gz` from GitHub releases, sha256-verifies,
  strips macOS quarantine, exposes the `ordeal` binary.
- `ordeal/toolchain.bzl` — `OrdealToolchainInfo` provider + toolchain rule.
- `ordeal/defs.bzl` — public `ordeal_check` / `ordeal_verus_check`.

Status: v0.1.0 (issue pulseengine/ordeal#91, FEAT-011/TR-025).

## License

Apache-2.0
