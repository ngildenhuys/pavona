/**
The types of the hardware graph.

Two values are worth naming: a source set, which is files grouped by the
role each file plays, and a package, which is a source set plus the
derivations built from it. Everything else in `hw` is a function taking a
source set and returning a derivation.
*/
{root}: let
  types = root.nix.lib.korora;

  # A normalised source set is recognised by a marker rather than by a
  # structural type. Checking structurally would re-verify every path in the
  # graph at every merge, which is quadratic in the depth of the graph.
  sources = types.new {
    name = "hw.sources";
    verify = v: v.__hwSources or false;
    explain = _: "value is not a source set; build it with hw.sources.mk";
  };

  # A package is likewise recognised by a marker. It carries a source set
  # plus whichever derivations it was asked to produce.
  package = types.new {
    name = "hw.package";
    verify = v: v.__hwPackage or false;
    explain = _: "value is not a hardware package; build it with hw.package";
  };

  # Somewhere in the store a build can run in. Not `types.derivation`:
  # `lib.fileset.toSource` returns a filtered source, which has an `outPath`
  # but is not a derivation.
  storePath = types.new {
    name = "hw.storePath";
    verify = v: v ? outPath;
    explain = _: "value has no outPath, so it is not a store path";
  };

  pathList = types.optionalAttr (types.listOf types.path);

  sourcesArgs = (types.struct "hw.sources.args" {
    # The module a tool should elaborate from. A property of the library
    # rather than of a flow, so it travels with the files. A merge takes
    # the last one that is set, so a set that lists its dependencies first
    # and its own definition last ends up with its own top.
    #
    # There is deliberately no `name` here: a node is named by where it
    # sits in the tree, so naming itself as well would let the two drift.
    top = types.optionalAttr types.string;

    # SystemVerilog that is compiled, in order.
    sv = pathList;

    # SystemVerilog that is reached through `` `include ``. Never compiled
    # on its own; contributes its directory as an include path.
    headers = pathList;

    # DPI and testbench sources.
    c = pathList;
    cpp = pathList;

    # Tool control files. These are sources too: they are inputs to a lint
    # the same way RTL is an input to a compile.
    verilatorConfig = pathList;
    veribleWaivers = pathList;
    veribleRules = pathList;
    ascentWaivers = pathList;
  }).override {unknown = false;};
in {
  /**
  The four types a maker argument is built from.

  - `sources` — a normalised source set, recognised by a marker attribute
    rather than structurally, because a structural check would re-verify
    every path in the graph at every merge.
  - `package` — a source set plus the derivations built from it.
  - `sourcesArgs` — the file roles a source set can be built from.
  - `storePath` — somewhere a build can run. Not `types.derivation`:
    `lib.fileset.toSource` returns a filtered source, which has an
    `outPath` but is not a derivation.
  */
  inherit sources package sourcesArgs storePath;

  /**
  What `hw.sources.merge` accepts.

  A source set, a package (which contributes its sources), or the
  attributes to build a source set from. The last form lets a node write
  its own files inline rather than wrapping them in a constructor.
  */
  sourcesLike = types.union [sources package sourcesArgs];

  /**
  What a Verilog define or elaboration parameter may be set to: a string,
  an int or a bool.
  */
  paramValue = types.union [
    types.string
    types.int
    types.bool
  ];
}
