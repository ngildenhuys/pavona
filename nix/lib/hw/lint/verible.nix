/**
Lint a source set's style with Verible.

Verible checks each file on its own: it neither elaborates nor expands
includes. So each file gets its own report, and this one is the
concatenation of them. Two source sets that both pull in the same primitive
lint it once between them, because the per-file derivation hashes the same
in both; and editing one file re-lints that file alone.

# How often a shared file gets linted

A per-file derivation is shared between designs only when its inputs match,
and its inputs include the waivers. Taking each design's own waivers — the
default — means a primitive pulled into two designs with different waiver
sets is linted once for each. Taking a repository-wide set instead would
make every file hash the same everywhere and be linted exactly once, at the
cost of re-linting everything whenever any waiver changes.

This project chose the first: waiver edits are hand-made and a Verible lint
is milliseconds, so paying for a few repeat lints beats invalidating the
whole repository. Pass `waivers` and `rules` explicitly to choose the other.
*/
{
  root,
  pkgs,
  lib,
}: let
  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw maker;

  argsType = (types.struct "hw.lint.verible.args" {
    name = types.string;

    # Supplies the files to lint, and the waivers and rules to judge them
    # by unless those are given separately.
    src = hw.types.sources;

    # The files to lint, if not every `sv` file in `src`.
    subjects = types.optionalAttr (types.listOf types.path);

    # Waivers and rules, if not the ones `src` carries.
    #
    # Passing a set that does not depend on which node a file was reached
    # through is what lets a file be linted once for the whole repository
    # rather than once per enclosing design. Every waiver in this project
    # is scoped with `--location`, so a waiver that does not concern a file
    # has no effect on it and a repository-wide set changes no outcome.
    waivers = types.optionalAttr (types.listOf types.path);
    rules = types.optionalAttr (types.listOf types.path);

    options = types.optionalAttr (types.listOf types.string);
  }).override {unknown = false;};

  defaultOptions = ["--lint_fatal" "--parse_fatal"];
in
  maker {
    name = "hw.lint.verible";
    args = argsType;
    result = types.derivation;
    impl = args: let
      inherit (args) name src;

      subjects = args.subjects or src.sv;
      waivers = args.waivers or src.veribleWaivers;

      rules = let
        given = args.rules or src.veribleRules;
      in
        if lib.length given > 1
        then throw "hw.lint.verible: '${name}' has ${toString (lib.length given)} rules files; Verible reads one"
        else given;

      options =
        defaultOptions
        ++ map (r: "--rules_config=${r}") (hw.sources.relative rules)
        ++ lib.optional (waivers != [])
        "--waiver_files=${lib.concatStringsSep "," (hw.sources.relative waivers)}"
        ++ (args.options or []);

      # One file, plus whatever says which of its findings are accepted. The
      # report is therefore invalidated by an edit to that file or to a
      # waiver, and by nothing else in the graph.
      lintFile = file: let
        relative = lib.head (hw.sources.relative [file]);
      in
        hw.report {
          name = "verible-${baseNameOf file}";
          tool = "verible";
          description = "Verible style lint of ${relative}";
          inputs = [hw.tools.verible];
          tree = hw.sources.tree ([file] ++ waivers ++ rules);
          command = "verible-verilog-lint ${lib.escapeShellArgs options} ${lib.escapeShellArg relative}";
        };

      reports = map lintFile subjects;
    in
      pkgs.runCommand "lint-verible-${name}" {
        passthru = {inherit src reports;};
        meta.description = "Verible style lint of ${name}";
      } ''
        mkdir -p "$out"

        # A set that only gathers other sets, or whose sources are all
        # headers, has nothing to lint. Create the log either way, so that
        # case still produces a readable, passing report.
        : >"$out/verible.log"
        ${lib.concatMapStringsSep "\n" (r: ''cat ${r}/verible.log >>"$out/verible.log"'') reports}
      '';
  }
