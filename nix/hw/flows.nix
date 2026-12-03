# The outputs built from the hardware tree.
#
# Each node is already a package carrying its own targets, so a flow here is
# a projection of the tree rather than a function applied to it: `lint` is
# every package's lint reports, laid out in the same shape as `hw/`.
{
  root,
  lib,
  pkgs,
}: let
  inherit (root.nix.lib) hw;

  # The hardware tree is part of this same haumea tree, so there is nothing
  # to load here: `root.hw` is `hw/` itself.
  packages = root.hw;

  dotted = lib.concatStringsSep ".";

  all = hw.nodes.list packages;
in {
  inherit packages;

  # Same shape as `hw/`. A node that turned a target off simply does not
  # have the attribute.
  lint = hw.nodes.map (_: p: p.lint or {}) packages;

  # Whether each package names every symbol it uses, rather than relying on
  # a dependency to drag it in.
  strictDeps = hw.nodes.map (_: p: p.strictDeps or null) packages;
  models = hw.nodes.map (_: p: p.model or null) packages;
  filelists = hw.nodes.map (_: p: p.filelist or null) packages;

  # One derivation that succeeds when every report in the tree does.
  #
  # The per-file Verible results underneath are shared across packages, so
  # the only real cost here is one elaboration per package that names a top.
  # A package that should not be elaborated says so itself, with
  # `lint.verilator = false`.
  # Every dependency-declaration check in the tree.
  ci.strictDeps = pkgs.linkFarm "strict-deps-all" (
    map (node: {
      name = dotted node.path;
      path = node.package.strictDeps;
    }) (lib.filter (node: node.package ? strictDeps) all)
  );

  ci.lint = pkgs.linkFarm "lint-all" (
    lib.concatMap (
      node:
        lib.mapAttrsToList (tool: report: {
          name = "${dotted node.path}.${tool}";
          path = report;
        }) (node.package.lint or {})
    )
    all
  );

  # Packages whose `name` does not match the file they are defined in. A
  # name is what the derivations are called, so letting it drift from the
  # tree makes targets hard to find.
  misnamed = map (node: dotted node.path) (
    lib.filter (node: node.package.name != lib.last node.path) all
  );
}
