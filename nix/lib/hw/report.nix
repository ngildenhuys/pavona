/**
Run a tool over a source tree and keep what it said.

Every tool that reports on a design wants the same thing: run where the
sources are, keep the output as `$out/<tool>.log`, and on failure print that
log rather than leaving it in a store path nobody can reach. This is that
convention, named once.

`command` is a shell string rather than an argument list, because the
quoting a tool needs is the tool's business: this owns where it runs and
what happens to its output, not how it is spelled.
*/
{
  root,
  pkgs,
}: let
  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw maker;

  argsType = (types.struct "hw.report.args" {
    # The derivation name, so a failure names the design and the tool.
    name = types.string;

    # Names the log file, and the tool whose report this is.
    tool = types.string;

    # Run with this as the working directory, so the relative paths in a
    # tool argument file resolve.
    tree = hw.types.storePath;

    inputs = types.listOf types.derivation;
    command = types.string;
    description = types.string;

    passthru = types.optionalAttr types.attrs;
  }).override {unknown = false;};
in
  maker {
    name = "hw.report";
    args = argsType;
    result = types.derivation;
    impl = args:
      pkgs.runCommand args.name {
        nativeBuildInputs = args.inputs;
        passthru = (args.passthru or {}) // {inherit (args) tree;};
        meta.description = args.description;
      } ''
        mkdir -p "$out"
        cd ${args.tree}

        if ! ${args.command} >"$out/${args.tool}.log" 2>&1; then
          cat "$out/${args.tool}.log" >&2
          exit 1
        fi
        cat "$out/${args.tool}.log"
      '';
  }
