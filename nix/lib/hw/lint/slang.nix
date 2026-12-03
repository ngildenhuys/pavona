/**
Lint a source set with slang.
*/
{
  root,
  pkgs,
  lib,
}: let
  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw maker;

  # The option set every lint in this repository shares. These used to sit in
  # the `lowrisc:lint:common` core's `tools.slang` block, which made them
  # look like a property of some sources rather than of the flow.
  #
  # Appended to, not replaced by, the caller's `options`.
  defaultOptions = [
    "-Wpedantic"
    "-Wextra"
    "-Wno-case-redundant-default"
    "-Wno-useless-cast"
    "-Wconditional-precedence"
    "-Wport-width-expand"
    "-Werror"
    "--allow-use-before-declare"
    "--error-limit"
    "0"
    "--lint-only"
  ];

  argsType = (types.struct "hw.lint.slang.args" {
    name = types.string;
    src = hw.types.sources;
    top = types.optionalAttr types.string;

    defines = types.optionalAttr (types.attrsOf hw.types.paramValue);
    params = types.optionalAttr (types.attrsOf hw.types.paramValue);

    # Compile each file as its own compilation unit. The default matches
    # the tools the design is otherwise built with, where everything
    # shares one unit.
    separateUnits = types.optionalAttr types.bool;

    options = types.optionalAttr (types.listOf types.string);
  }).override {unknown = false;};
in
  maker {
    name = "hw.lint.slang";
    args = argsType;
    result = types.derivation;
    impl = args: let
      inherit (args) name src;

      top = hw.sources.topOf "hw.lint.slang" name (args.top or null) src;

      # slang takes `-f` command files, so the file list stays off the
      # command line and out of the derivation's environment. Written with
      # repository-relative paths, so it is identical whatever the source
      # tree hashes to and is cached on its own.
      f = pkgs.writeText "${name}.slang.f" (
        lib.concatStringsSep "\n" (
          map (d: "-I ${d}") (hw.sources.relative (hw.sources.incdirs src))
          ++ hw.sources.relative src.sv
          ++ ["--top ${top}"]
          ++ lib.mapAttrsToList (k: v: "-G ${k}=${hw.render.param v}") (args.params or {})
          ++ lib.mapAttrsToList (k: v: "-D ${k}=${hw.render.define v}") (args.defines or {})
          ++ [""]
        )
      );
    in
      hw.report {
        name = "lint-slang-${name}";
        tool = "slang";
        description = "slang lint of ${name}";
        inputs = [hw.tools.slang];
        tree = hw.sources.tree (src.sv ++ src.headers);
        passthru = {inherit src f;};

        command = lib.concatStringsSep " " [
          "slang -f ${f}"
          (lib.escapeShellArgs (
            defaultOptions
            ++ lib.optional (!(args.separateUnits or false)) "--single-unit"
            ++ (args.options or [])
          ))
        ];
      };
  }
