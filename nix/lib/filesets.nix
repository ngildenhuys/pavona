/**
Helpers for carving narrow source trees out of the repository.

Every derivation should be given a source tree holding exactly the files it
reads, so that editing one block does not invalidate the build of another.
*/
{
  lib,
  pkgs,
  repoRoot,
}: let
  inherit (lib.fileset) toSource unions;
in {
  /**
  Everything the Nix build system itself is made of, including the node
  definitions that sit among the RTL.

  Used by the checks, so that they are not invalidated by unrelated changes
  elsewhere in the repository.
  */
  nix = toSource {
    root = repoRoot;
    fileset = unions [
      (repoRoot + "/flake.nix")
      (repoRoot + "/nix")
      (lib.fileset.fileFilter (file: file.hasExt "nix") (repoRoot + "/hw"))
    ];
  };

  # A source tree containing exactly `files`, rooted at the repository so that
  # paths inside the derivation match their paths in the worktree. That keeps
  # the relative paths written into filelists valid in both places.
  /**
  A source tree containing exactly `files`, rooted at the repository.

  Paths inside the derivation match their paths in the worktree, which
  keeps the relative paths written into filelists valid in both places.
  An empty list gives an empty directory: `unions` cannot derive a root
  from nothing, and a package that only aggregates others legitimately
  contributes no files of its own.

  # Inputs

  `files`
  : The files the tree should contain.
  */
  only = files:
    if files == []
    then pkgs.emptyDirectory
    else
      toSource {
        root = repoRoot;
        fileset = unions files;
      };

  /**
  One path, relative to the repository root.

  Relative paths keep argument files independent of the source derivation,
  so they are cached separately from the sources they name.

  # Inputs

  `path`
  : A path under the repository root.
  */
  relative = path: lib.path.removePrefix repoRoot path;

  /**
  Every file under `dir` with one of `extensions`.

  Found by reading directory entries rather than by evaluating the graph,
  so collecting a repository-wide set of something — every Verible waiver,
  every library module — costs nothing in evaluation.

  # Inputs

  `extensions`
  : Extensions to match, without the dot.

  `dir`
  : The directory to search.

  # Examples

  ```nix
  filesets.byExtension [ "vbl" "vbw" ] (repoRoot + "/hw")
  ```
  */
  byExtension = extensions: dir:
    lib.fileset.toList (
      lib.fileset.fileFilter (file: lib.any file.hasExt extensions) dir
    );
}
