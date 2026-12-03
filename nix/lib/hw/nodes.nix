/**
Walking the tree of packages.

The hardware tree is loaded by haumea, so every `.nix` file under `hw/` is
an attribute and the directory structure is the attribute structure. These
turn such a tree into a tree of something else, or into a list.
*/
{lib}: let
  isNode = node: node.__hwPackage or false;
in {
  /**
  Replace every package in a tree, keeping the tree's shape.

  `mapAttrs` is lazy in its values, so the test deciding whether a node is
  a package or a directory only runs for the attributes actually asked
  for: reaching one report never evaluates the rest of the tree.

  # Inputs

  `f`
  : Called as `f path package`, where `path` is the list of attribute
    names leading to the package.

  `tree`
  : The loaded tree.

  # Examples

  ```nix
  hw.nodes.map (_: p: p.lint or {}) packages
  ```
  */
  map = f: tree: let
    go = path: node:
      if isNode node
      then f path node
      else if lib.isAttrs node
      then lib.mapAttrs (name: go (path ++ [name])) node
      else node;
  in
    go [] tree;

  /**
  Every package in a tree, flattened to `{path, package}` entries.

  Unlike `map` this evaluates the whole tree, because it has to look at
  every node to decide what is in the list. It belongs in targets that are
  batches by nature, not on the path to building one report.

  # Inputs

  `tree`
  : The loaded tree.
  */
  list = tree: let
    go = path: node:
      if isNode node
      then [
        {
          inherit path;
          package = node;
        }
      ]
      else if lib.isAttrs node
      then lib.concatLists (lib.mapAttrsToList (name: go (path ++ [name])) node)
      else [];
  in
    go [] tree;
}
