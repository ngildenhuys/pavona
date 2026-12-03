/**
Lint a source set with Verilator.

# Why this cannot be shared between designs

Verilator elaborates, so unlike Verible it cannot reuse work between runs:
there is no separate or incremental compilation for lint in either Verilator
or slang. A design containing `prim_lfsr` compiles it as part of elaborating
itself, and nothing can be reused from having compiled it elsewhere.

Worth separating two things that sound alike: instantiating a module many
times costs nothing extra, because a run parses each *file* once however
many instances it creates. The repetition is across designs you ask for a
report on.

So the lever is choosing which designs get elaborated, and each package
chooses for itself with `lint.verilator = false`. The default is every
package naming a `top`, which is broader than
the dvsim lint configs gives today — deliberately, because
linting a module standalone is a different check from linting it inside a
design. `prim_lfsr` is the example: it reports unused upper bits at its
default parameters, and does not when `prim_double_lfsr` instantiates it.
*/
{
  root,
  lib,
}: let
  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw maker;

  # Appended to, not replaced by, the caller's `options`: dropping these is
  # almost never what someone passing an extra flag meant.
  defaultOptions = ["-Wall"];

  argsType = (types.struct "hw.lint.verilator.args" {
    name = types.string;
    src = hw.types.sources;

    # Defaults to the top the source set carries.
    top = types.optionalAttr types.string;

    defines = types.optionalAttr (types.attrsOf hw.types.paramValue);
    params = types.optionalAttr (types.attrsOf hw.types.paramValue);
    options = types.optionalAttr (types.listOf types.string);
  }).override {unknown = false;};
in
  maker {
    name = "hw.lint.verilator";
    args = argsType;
    result = types.derivation;
    impl = args: let
      inherit (args) name src;

      vc = hw.args.verilator {
        inherit name src;
        top = hw.sources.topOf "hw.lint.verilator" name (args.top or null) src;
        defines = args.defines or {};
        params = args.params or {};
      };
    in
      hw.report {
        name = "lint-verilator-${name}";
        tool = "verilator";
        description = "Verilator lint of ${name}";
        inputs = [hw.tools.verilator];
        tree = hw.sources.tree (src.sv ++ src.headers ++ src.verilatorConfig);
        passthru = {inherit src vc;};

        # Verilator needs somewhere writable for the model it is not going
        # to emit; the sources stay where they are.
        command = lib.concatStringsSep " " [
          "verilator --lint-only"
          "-f ${vc}"
          ''--Mdir "$TMPDIR/obj"''
          (lib.escapeShellArgs (defaultOptions ++ (args.options or [])))
        ];
      };
  }
