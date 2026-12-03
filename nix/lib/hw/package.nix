/**
A hardware package: files in, the derivations you asked for out.

This is the shape a node in the `hw/` tree takes. It merges its sources —
its own files and the packages it builds on — and produces whichever of
the lint reports, the simulation model and the filelist it was asked for.
A target that is turned off is not merely unbuilt: it is absent from the
result, so asking for it is an evaluation error rather than a surprise.

Nothing here is built eagerly. The attribute set is lazy in its values, so
a package evaluates its sources to work out which targets apply, and only
the target you ask for is ever instantiated.

# Result

```nix
{
  name; sources;                             # always
  lint = {verible; verilator?; slang?;};     # when any lint is on
  model;                                     # when model = true
  filelist;                                  # when filelist = true
}
```

By default `lint` is on — Verible always, Verilator and slang once
something names a `top` — while `model` and `filelist` are off.

Because a package decides its own targets, there is no separate list of
which designs get elaborated: a module that should not be linted standalone
writes `lint.verilator = false`.

# Examples

```nix
{hw, root, ...}:
hw.package {
  name = "prim_clock_timeout";
  src = [
    root.ip.prim.prim_assert        # another package merges as its sources
    root.ip.prim.prim_sync_reqack
    {                               # this node's own files, last
      sv = [./rtl/prim_clock_timeout.sv];
      top = "prim_clock_timeout";
    }
  ];

  model = true;                     # also build a simulation model
  modelOptions.generateMain = true;
  filelist = true;
}
```
*/
{
  root,
  lib,
}: let
  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw maker;

  argsType = (types.struct "hw.package.args" {
    # Names the derivations this package produces. A node is expected to
    # use its own file name, which `hw-package-names` checks.
    name = types.string;

    # This package's own files — and so, exactly what it offers to anything
    # that depends on it. Nothing else is public.
    src = hw.types.sourcesLike;

    # The packages this one is built on. Private, every one of them: their
    # files come along because elaboration needs them, not because this
    # package may name what is in them.
    #
    # There is no way to re-export a dependency, because the rule needs no
    # exception: you declare what you name. A package whose ports are typed
    # from `tlul_pkg` writes `tlul_pkg::…` in its own files, so it names it
    # and declares it — and so does anything else that does.
    deps = types.optionalAttr (types.listOf hw.types.package);

    # Falls back to the top `src` carries.
    top = types.optionalAttr types.string;

    # Passed to everything that elaborates, and to the filelist.
    defines = types.optionalAttr (types.attrsOf hw.types.paramValue);
    params = types.optionalAttr (types.attrsOf hw.types.paramValue);

    # Which lint reports to produce. `true` takes the defaults — Verible
    # always, Verilator and slang when something names a top — and an
    # attribute set turns individual tools on or off against those
    # defaults.
    lint = types.optionalAttr (types.union [types.bool (types.attrsOf types.bool)]);

    # Extra arguments per lint tool, keyed by tool name. Separate from
    # `lint` so that enabling a target and configuring it stay distinct,
    # and so a flow can supply defaults without having to know which
    # targets a node turned on.
    lintOptions = types.optionalAttr (types.attrsOf types.attrs);

    model = types.optionalAttr types.bool;
    modelOptions = types.optionalAttr types.attrs;

    filelist = types.optionalAttr types.bool;

    # Check that this package names every symbol it uses, rather than
    # relying on a dependency to drag it in. On by default: a leak is
    # invisible until the dependency that happened to cover it changes.
    strictDeps = types.optionalAttr types.bool;
  }).override {unknown = false;};
in
  maker {
    name = "hw.package";
    args = argsType;
    result = hw.types.package;
    impl = args: let
      inherit (args) name;

      deps = args.deps or [];

      # What this package offers: its own files, and only those.
      own = hw.sources.merge [args.src];

      # What a build of it needs: its dependencies' closures first, so that
      # a file follows everything it is defined in terms of.
      src = hw.sources.merge (map (d: d.sources) deps ++ [own]);
      top = args.top or own.top;

      common =
        {inherit name src;}
        // lib.optionalAttrs (args ? defines) {inherit (args) defines;}
        // lib.optionalAttrs (args ? params) {inherit (args) params;}
        # Omitted rather than passed as null: the tools take a top only if
        # there is one.
        // lib.optionalAttrs (top != null) {inherit top;};

      toolOptions = tool: args.lintOptions.${tool} or {};

      wanted = let
        spec = args.lint or true;
        byDefault = {
          verible = true;
          verilator = top != null;
          slang = top != null;
        };
      in
        if spec == true
        then byDefault
        else if spec == false
        then lib.mapAttrs (_: _: false) byDefault
        else byDefault // spec;

      reports =
        lib.optionalAttrs wanted.verible {
          # Verible neither elaborates nor expands includes, so it takes no
          # top, defines or parameters.
          verible = hw.lint.verible ({inherit name src;} // toolOptions "verible");
        }
        // lib.optionalAttrs wanted.verilator {
          verilator = hw.lint.verilator (common // toolOptions "verilator");
        }
        // lib.optionalAttrs wanted.slang {
          slang = hw.lint.slang (common // toolOptions "slang");
        };
      # The dependency check is stated in terms of a finished package, so
      # it takes one. Tying the knot here keeps that off every call site;
      # the attribute set is lazy, so nothing is forced building it.
      result =
        {
          __hwPackage = true;
          inherit name own deps;
          sources = src;
        }
        // lib.optionalAttrs (reports != {}) {lint = reports;}
        // lib.optionalAttrs (args.model or false) {
          model = hw.model.verilator (common // (args.modelOptions or {}));
        }
        // lib.optionalAttrs (args.strictDeps or true) {
          strictDeps = hw.check.deps {
            inherit name;
            package = result;
          };
        }
        // lib.optionalAttrs (args.filelist or false) {
          filelist = hw.filelist (
            {inherit name src;}
            // lib.optionalAttrs (args ? defines) {inherit (args) defines;}
          );
        };
    in
      result;
  }
