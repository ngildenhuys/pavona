/**
Verilate and compile a source set into a simulation executable.

The whole design is verilated in one go. Verilator inlines across module
boundaries and resolves parameters at elaboration, so there is no useful
unit smaller than the design to verilate on its own: a module instantiated
at two parameterisations is two different pieces of generated code.

Caching happens a level down instead, at the C++ translation units
Verilator emits. Those are stable: a change confined to one part of the
design leaves the units generated for the rest byte-identical, so a build
with `ccache` recompiles only what actually changed. Measured on a small
design, a behavioural change to the top module recompiled 2 of 25 units.

For that to be worth anything the design has to be split into more than one
unit. Verilator splits on `--output-split` (20000 statements by default),
which a chip-sized design crosses comfortably; pass a smaller value in
`options` for finer granularity on something smaller.

# What ccache actually saves

Measured on a small design split into 21 units, 25 compile jobs:

| change | ccache hits |
| --- | --- |
| rebuild, nothing changed | 25/25 (100%) |
| comment added to a module | 25/25 (100%) |
| parameter default edited, overridden at every instantiation | 25/25 (100%) |
| behavioural change in the top module | 23/25 (92%) |
| behavioural change inside a module used throughout | 2/24 (8%) |

The last row is the honest limit: because Verilator inlines, editing a
module changes every unit that module was inlined into. A change local to
one block recompiles that block; a change to a primitive used everywhere
recompiles most of the design. What this does remove is the cost of Nix
rebuilding a derivation for reasons unrelated to the RTL — a flag change,
another file in the source tree, a rebuild on a different checkout.

Note what a ccache is not: it is machine-local. It speeds up rebuilds on a
machine that has built something similar before. A fresh machine, or CI
without a shared cache, gets nothing from it — that is what the Nix binary
cache is for.

# Enabling ccache

The cache lives outside the store and outside the build sandbox, so it needs
one-time machine setup. On NixOS:

```nix
programs.ccache.enable = true;                               # creates /var/cache/ccache
nix.settings.extra-sandbox-paths = [ "/var/cache/ccache" ];  # makes it visible to builds
```

`programs.ccache.enable` alone is not enough — it creates the directory with
the right ownership but does not add it to the sandbox.

Then pass `ccache = true`, or set the `ccache` argument of
`nix/hw/library.nix`. It is off by default because a build fails outright
when the directory is not there; the failure says exactly this, so an
unconfigured machine gets told what to do rather than a bare permission
error.
*/
{
  root,
  pkgs,
  lib,
}: let
  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw maker;

  argsType = (types.struct "hw.model.verilator.args" {
    name = types.string;
    src = hw.types.sources;
    top = types.optionalAttr types.string;

    defines = types.optionalAttr (types.attrsOf hw.types.paramValue);
    params = types.optionalAttr (types.attrsOf hw.types.paramValue);

    # Compile through ccache, so that a rebuild only pays for the
    # translation units whose content changed.
    #
    # The cache lives outside the store and outside the build sandbox, so
    # it needs one-time configuration on the machine, described above. Off
    # by default, because a build fails outright if the directory has not
    # been set up.
    ccache = types.optionalAttr types.bool;
    ccacheDir = types.optionalAttr types.string;

    # Let Verilator generate the `main`, for a design that carries no C++
    # harness of its own. The result links and runs, but drives no stimulus
    # and nothing calls `$finish`, so it does not terminate on its own: it
    # checks that a design builds, it does not simulate it. A real
    # testbench supplies its own main through the `c` and `cpp` roles.
    generateMain = types.optionalAttr types.bool;

    options = types.optionalAttr (types.listOf types.string);
  }).override {unknown = false;};
in
  maker {
    name = "hw.model.verilator";
    args = argsType;
    result = types.derivation;
    impl = args: let
      inherit (args) name src;
      generateMain = args.generateMain or false;
      ccacheDir = args.ccacheDir or "/var/cache/ccache";

      vc = hw.args.verilator {
        inherit name src;
        top = hw.sources.topOf "hw.model.verilator" name (args.top or null) src;
        defines = args.defines or {};
        params = args.params or {};
        withCSources = !generateMain;
      };

      tree = hw.sources.tree (
        src.sv
        ++ src.headers
        ++ src.verilatorConfig
        ++ src.c
        ++ src.cpp
      );

      # Verilator's generated makefile compiles through `$CXX`, which the
      # stdenv points at its own wrapped compiler; the ccache variant wraps
      # that again.
      stdenv =
        if args.ccache or false
        then
          pkgs.ccacheStdenv.override {
            # Mirrors what the NixOS `programs.ccache` module configures,
            # including its diagnostics: without them a machine that has not
            # been set up fails with a bare "ccache: error: Permission
            # denied", which says nothing about what to do.
            extraConfig = ''
              export CCACHE_COMPRESS=1
              export CCACHE_SLOPPINESS=random_seed
              export CCACHE_DIR="${ccacheDir}"
              export CCACHE_UMASK=007
              if [ ! -d "$CCACHE_DIR" ]; then
                echo "====="
                echo "ccache directory '$CCACHE_DIR' is not visible in the build sandbox."
                echo "On NixOS, add to your configuration:"
                echo "  programs.ccache.enable = true;"
                echo "  nix.settings.extra-sandbox-paths = [ \"$CCACHE_DIR\" ];"
                echo "Otherwise build with ccache = false."
                echo "====="
                exit 1
              fi
              if [ ! -w "$CCACHE_DIR" ]; then
                echo "====="
                echo "ccache directory '$CCACHE_DIR' is not writable by $(whoami)."
                echo "It should be owned root:nixbld with mode 0770."
                echo "====="
                exit 1
              fi
            '';
          }
        else pkgs.stdenv;
    in
      pkgs.runCommandWith {
        inherit stdenv;
        name = "verilator-model-${name}";
        derivationArgs = {
          # Verilator's generated makefile shells out to python3 while
          # compiling, so a build needs more than the tool itself.
          nativeBuildInputs = [hw.tools.verilator pkgs.python3];
          passthru = {inherit src vc tree;};
          meta = {
            description = "Verilator simulation model of ${name}";
            mainProgram = name;
          };
        };
      } ''
        mkdir -p "$out/bin"
        cd ${tree}

        verilator --cc --exe --build -j "$NIX_BUILD_CORES" \
          ${lib.optionalString generateMain "--main"} \
          -f ${vc} \
          -o "$out/bin/${name}" \
          --Mdir "$TMPDIR/obj" \
          ${lib.escapeShellArgs (args.options or [])}
      '';
  }
