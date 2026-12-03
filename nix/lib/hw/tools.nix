/**
The EDA toolchain the hardware flows run against.

One place to pin a tool version, so that changing it rebuilds every flow
that uses it and nothing else.

| tool | source |
| --- | --- |
| `verilator` | nixpkgs |
| `verible` | `root.nix.packages.versioned-verible` |
| `slang` | `root.nix.packages.versioned-sv-lang` |

Verible and slang are pinned rather than taken from nixpkgs: lint results
depend on the exact tool version, and the dev shell uses these same builds.
*/
{
  pkgs,
  root,
}: {
  inherit (pkgs) verilator;

  verible = root.nix.packages.versioned-verible;

  slang = root.nix.packages.versioned-sv-lang;
}
