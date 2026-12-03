/**
Check that a package names every symbol it uses.

SystemVerilog has one flat module namespace, so a design elaborates happily
against any module that happens to be in the file list — including one it
never declared, pulled in as some dependency's private detail. That works
until the dependency drops it, at which point an unrelated package stops
elaborating for no visible reason.

Nothing can be fixed by withholding files: elaboration genuinely needs the
whole closure, since a dependency's internals have to be there for the
dependency itself to elaborate. So the rule is enforced on *names* instead.
A package may name:

- its own files, and
- the own files of each direct dependency.

Nothing deeper: what a dependency is itself built on stays private to it.

`verible-verilog-project file-deps` resolves symbol references to the files
that define them, syntactically and without elaborating, so this is a parse
of the closure rather than a build of it.

# Limits

Only symbol references are checked — module, interface and package names.
A file reached through `` `include `` is found on the include path, which
carries no package identity, so a header dependency is not covered.
*/
{
  root,
  pkgs,
  lib,
}: let
  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw maker;

  argsType = (types.struct "hw.check.deps.args" {
    name = types.string;

    # The package to check. Its `own` and `deps` are what the rule is
    # stated in terms of; its `sources` are what gets parsed.
    package = hw.types.package;
  }).override {unknown = false;};
in
  maker {
    name = "hw.check.deps";
    args = argsType;
    result = types.derivation;
    impl = args: let
      inherit (args) name package;
      inherit (package) own sources;

      # What this package is allowed to name: its own files, and the files
      # of each direct dependency. Nothing deeper — that is the point.
      allowed = hw.sources.merge ([own] ++ map (d: d.own) package.deps);

      # Verible wants the list in definition order, which is the order a
      # merge already produces.
      fileList = pkgs.writeText "${name}.deps.f" (
        lib.concatStringsSep "\n" (hw.sources.relative sources.sv ++ [""])
      );

      config = pkgs.writeText "${name}.deps.json" (
        builtins.toJSON {
          own = hw.sources.relative own.sv;
          allowed = hw.sources.relative allowed.sv;
        }
      );

      tree = hw.sources.tree (sources.sv ++ sources.headers);
      incdirs = hw.sources.relative (hw.sources.incdirs sources);
    in
      pkgs.runCommand "check-deps-${name}" {
        nativeBuildInputs = [hw.tools.verible pkgs.python3];
        passthru = {inherit package allowed;};
        meta.description = "Dependency declaration check for ${name}";
      } ''
        mkdir -p "$out"
        cd ${tree}

        verible-verilog-project file-deps \
          --file_list_path ${fileList} \
          --file_list_root . \
          ${lib.optionalString (incdirs != []) "--include_dir_paths ${lib.concatStringsSep "," incdirs}"} \
          >"$out/file-deps.txt" 2>"$out/parse.log" || true

        python3 ${./strict-deps.py} ${lib.escapeShellArg name} ${config} "$out/file-deps.txt"
      '';
  }
