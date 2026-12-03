/**
Hardware build functions — what FuseSoC and dvsim used to do: resolving a
design's files, and running tools over them.

This module adds nothing of its own; it is where the library as a whole is
described. Everything under `hw.` comes from a sibling file.

# The model

There is **one node type and one composition operator**.

A *source set* is files, grouped by the role each file plays:

| role | what it is |
| --- | --- |
| `sv` | SystemVerilog that gets compiled, in order |
| `headers` | reached through `` `include ``; contributes an include path, never compiled |
| `c`, `cpp` | DPI and testbench sources |
| `verilatorConfig` | `.vlt` files |
| `veribleWaivers`, `veribleRules` | Verible `.vbl` and rules files |
| `ascentWaivers` | Ascent Lint `.waiver` files |

Plus one label, `top`: the module a tool should elaborate from.

A set that builds on another **merges it in**. There is no dependency list
and no name resolution — the graph is the shape of the Nix expressions.
Merging concatenates and drops duplicates, so a file ends up ahead of
everything that merged it in, which is the order SystemVerilog needs.

Everything else is a function taking a source set and returning a
derivation, laid out as `hw.<artefact>.<tool>`:

```nix
hw.lint.verilator  hw.lint.verible  hw.lint.slang
hw.model.verilator
hw.check.deps
hw.args.verilator                    # shared by the two Verilator makers
hw.filelist                          # tool-neutral, so no tool level
```

An artefact gets a directory once more than one tool can produce it. Every
file opens the same way — `types` for the type system, `hw` for this
library — and refers to its neighbours through `hw.`, so nothing shadows
anything. Every maker takes `name` and `src`, and every `options` argument
**appends to** the tool's defaults rather than replacing them, so passing
an extra flag never silently drops `-Wall`.

`hw.package` wraps all of it: see its own page.

# The tree

There is one haumea tree, rooted at the repository, so the build system and
the hardware it builds are the same tree:

| path | what |
| --- | --- |
| `root.nix.lib.hw` | this library |
| `root.nix.hw` | the project's policy — `library`, `flows` |
| `root.hw` | the hardware itself |

A node refers to another by writing where it lives — `root.hw.ip.prim.prim_lfsr`
across directories, or `self.prim_lfsr` within one — and gets the library the
same way:

```nix
{root, self, ...}: let
  inherit (root.nix.hw.library) package;
in {
  prim_lfsr = package {
    name = "prim_lfsr";
    deps = [self.prim_assert self.prim_cipher_pkg];
    src = {
      sv = [./rtl/prim_lfsr.sv];
      top = "prim_lfsr";
    };
  };
}
```

A file may define its packages either way:

- `prim_lfsr.nix` evaluates to one package, reached at `…prim.prim_lfsr`.
- `default.nix` evaluates to an attribute set of them, which haumea lifts
  into its directory, so `hw/ip/prim/default.nix` also gives
  `…prim.prim_lfsr`. Worth doing where a directory holds a set of small
  packages over shared `rtl/` and `lint/` directories.

Beware the underscore: haumea strips a leading `_` from a filename to get
the attribute name and treats it as a visibility marker, so `_default.nix`
becomes `default` but only in the `root` view. Its packages would resolve
for sibling nodes and be missing from `hw.lint` and `hw.ci.lint`.

`nix/hw/library.nix` hands nodes an `hw` with this project's defaults
already folded into `hw.package`, `nix/hw/packages.nix` loads the tree with
it, and `nix/hw/flows.nix` projects the finished tree into what gets built.
They are separate files because each needs the previous one's output.

```
nix build .#legacyPackages.x86_64-linux.hw.lint.ip.prim.prim_lfsr.verilator
nix build .#legacyPackages.x86_64-linux.hw.models.ip.prim.prim_clock_timeout
nix build .#legacyPackages.x86_64-linux.hw.ci.lint
```

# Converting a `.core` file

| CAPI2 | here |
| --- | --- |
| `filesets.*.depend` | merge the depended-on package |
| `files:` with `file_type: systemVerilogSource` | `sv` |
| `files:` with `is_include_file: true` | `headers` |
| `file_type: vlt` | `verilatorConfig` |
| `file_type: veribleLintWaiver` / `veribleLintRules` | `veribleWaivers` / `veribleRules` |
| `file_type: waiver` | `ascentWaivers` |
| `targets.*.toplevel` | `top` |
| `targets.lint.parameters: [SYNTHESIS=true]` | a default in `nix/hw/library.nix` |
| a target existing at all | a `lint` / `model` / `filelist` toggle on the package |
| `tool_verilator ? (files_verilator_waiver)` | nothing — a tool takes the roles it reads |
| `virtual:` / `--mapping=` | pick the variant you want and merge it |
| `lowrisc:tool:check_tool_requirements` | nothing — Nix pins the tools |

The conditional-fileset and virtual-core machinery has no equivalent
because it is not needed: a tool reads the roles it cares about and ignores
the rest, and a design that wants a particular primitive implementation
merges that one.

# Private dependencies

SystemVerilog has one flat module namespace, so a design elaborates against
anything that happens to be in the file list — including a module it never
declared, which some dependency pulled in privately. It keeps working until
that dependency drops it, and then an unrelated package stops elaborating.

Withholding files cannot fix this: elaboration needs the whole closure,
because a dependency's internals have to be present for the dependency to
elaborate at all. So the rule is on *names* instead, and the declaration
says which is which:

```nix
hw.package {
  src  = {sv = [./rtl/thing.sv];};   # this package's own files — its exports
  deps = [other];                    # what it is built on — private
}
```

A package may name its own files and the own files of each direct
dependency. Nothing deeper: what a dependency is itself built on stays
private to it.

There is no way to re-export, because the rule needs no exception — you
declare what you name. A package whose ports are typed from `tlul_pkg`
writes `tlul_pkg::…` in its own files, so it names it and declares it; and
so does anything else that does. `hw.check.deps` enforces this by resolving
every symbol reference in a package's own files back to the file defining
it.

# Why it caches well

A tool derivation is given a source tree containing only the files that
tool reads, built with `lib.fileset`. So a Verible waiver changing does not
invalidate a Verilator run, and editing one IP does not invalidate another.

Argument files (`.vc`, `.f`) carry repository-relative paths, so they
depend on no source derivation and are cached separately from the sources
they name.

The two harder questions — not linting a submodule once per design that
contains it, and not recompiling a whole model for a one-line change — are
answered on the `hw.lint.verible` and `hw.model.verilator` pages.
*/
_: {}
