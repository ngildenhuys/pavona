/**
Source sets: the nodes of the hardware graph.

A source set is just files, grouped by the role each file plays. There is no
dependency list and no name resolution: a set that builds on another simply
merges it in, so the graph is the shape of the Nix expressions themselves.
Merging is concatenation with duplicates dropped, which puts a file ahead of
everything that merged it in — the ordering SystemVerilog needs.
*/
{
  root,
  lib,
}: let
  inherit (builtins) concatMap dirOf foldl';

  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw filesets maker;

  # The roles a file can play. Adding one here is all it takes for `mk` and
  # `merge` to carry it; only the tool that reads it needs to know more.
  roles = [
    "sv"
    "headers"
    "c"
    "cpp"
    "verilatorConfig"
    "veribleWaivers"
    "veribleRules"
    "ascentWaivers"
  ];

  # Order-preserving deduplication, keyed on the string form of each path.
  # `lib.unique` is quadratic, and merges collapse heavily: everything
  # eventually merges the same handful of primitives.
  dedup = paths: let
    step = acc: p: let
      key = toString p;
    in
      if acc.seen ? ${key}
      then acc
      else {
        seen = acc.seen // {${key} = true;};
        out = acc.out ++ [p];
      };
  in
    (foldl' step {
        seen = {};
        out = [];
      }
      paths)
    .out;

  # The last set to declare a top wins, so a node that merges its
  # dependencies first and its own files last elaborates from its own.
  lastTop =
    foldl' (
      acc: s:
        if s.top == null
        then acc
        else s.top
    )
    null;

  mkSources = maker {
    name = "hw.sources.mk";
    args = hw.types.sourcesArgs;
    result = hw.types.sources;
    impl = args:
      {
        __hwSources = true;
        top = args.top or null;
      }
      // lib.genAttrs roles (role: args.${role} or []);
  };

  # A package merges as its sources, so a node can name another node
  # directly rather than reaching into it.
  coerce = s:
    if s.__hwSources or false
    then s
    else if s.__hwPackage or false
    then s.sources
    else mkSources s;
in {
  /**
  Build a source set from file roles.

  Every role is filled in, so consumers can read `src.sv` and friends
  unconditionally. Rarely called directly: `merge` coerces a bare attribute
  set through it, so a node writes its files inline instead.

  # Inputs

  Structured attribute set with any of `top`, `sv`, `headers`, `c`, `cpp`,
  `verilatorConfig`, `veribleWaivers`, `veribleRules`, `ascentWaivers`.

  # Examples

  ```nix
  hw.sources.mk {
    sv = [ ./rtl/prim_lfsr.sv ];
    top = "prim_lfsr";
  }
  ```
  */
  mk = mkSources;

  /**
  Merge source sets into one, dependencies first.

  Concatenates each role and drops duplicates, which puts a file ahead of
  everything that merged it in — the order SystemVerilog needs. `top` is
  taken from the last set that declares one, so a node that lists its
  dependencies first and its own files last ends up with its own.

  Accepts source sets, packages (which contribute their sources) and bare
  attribute sets interchangeably.

  # Inputs

  `parts`
  : The sets to merge, in dependency order.

  # Examples

  ```nix
  hw.sources.merge [
    root.ip.prim.prim_assert     # a package
    { sv = [ ./rtl/prim_lfsr.sv ]; top = "prim_lfsr"; }
  ]
  ```
  */
  merge = maker {
    name = "hw.sources.merge";
    args = types.listOf hw.types.sourcesLike;
    result = hw.types.sources;
    impl = parts: let
      sets = map coerce parts;
    in
      {
        __hwSources = true;
        top = lastTop sets;
      }
      // lib.genAttrs roles (role: dedup (concatMap (s: s.${role}) sets));
  };

  /**
  The include paths a set needs, as `+incdir+` or `-I` arguments.

  Derived from the headers rather than declared, so a set never names a
  directory it has no file in.

  # Inputs

  `src`
  : The source set.
  */
  incdirs = src: dedup (map dirOf src.headers);

  /**
  The module to elaborate, or an error naming who wanted one.

  Prefers what the caller gave over what the source set carries. Every tool
  that elaborates needs this, and needs the error to say which tool is
  complaining.

  # Inputs

  `what`
  : The maker asking, for the error message.

  `name`
  : The design being built, for the error message.

  `given`
  : The caller's top, or `null`.

  `src`
  : The source set to fall back to.
  */
  topOf = what: name: given: src: let
    top =
      if given != null
      then given
      else src.top;
  in
    if top == null
    then throw "${what}: no top module given, and '${name}' does not name one"
    else top;

  /**
  Paths relative to the repository root, for writing into argument files.

  Keeping them relative means a `.vc` or `.f` file depends on no source
  derivation, so it is cached independently of every source edit.

  # Inputs

  `paths`
  : The paths to rewrite.
  */
  relative = map filesets.relative;

  /**
  A store path holding exactly `files`, and nothing else.

  This is what makes the build granular: each tool is given only the files
  it reads, so changing a Verible waiver does not invalidate a Verilator
  run, and editing one IP does not invalidate another.

  # Inputs

  `files`
  : The files the tree should contain.
  */
  tree = files: filesets.only (dedup files);
}
