{
  root,
  pkgs,
}: let
  inherit (root.nix) docs;
  inherit (root.nix.hw) flows;
  # The library under test, as distinct from nixpkgs' `lib`.
  library = root.nix.lib;
  # Only the Nix sources, so these checks do not get invalidated by unrelated
  # changes elsewhere in the repository.
  nixSources = library.filesets.nix;

  inherit (pkgs.lib) concatStringsSep;
in {
  # Formatting, matching `nix fmt`.
  nix-format =
    pkgs.runCommand "check-nix-format" {
      nativeBuildInputs = [pkgs.alejandra];
    } ''
      alejandra --check ${nixSources}
      touch $out
    '';

  # Anti-patterns (statix) and dead code (deadnix). An argument a
  # fixed-signature callback cannot drop should be prefixed with an
  # underscore to exempt it from the dead code check.
  nix-lint =
    pkgs.runCommand "check-nix-lint" {
      nativeBuildInputs = [pkgs.statix pkgs.deadnix];
    } ''
      statix check ${nixSources}
      deadnix --fail ${nixSources}
      touch $out
    '';

  # The type library is vendored and has been patched, so its own test suite
  # runs here.
  korora-tests = let
    failures = library.korora.runTests library.korora.tests;
  in
    pkgs.runCommand "check-korora-tests" {} ''
      ${
        if failures == []
        then ""
        else ''
          cat >&2 <<'FAILURES'
          ${concatStringsSep "\n" failures}
          FAILURES
          exit 1
        ''
      }
      touch $out
    '';

  # The documentation is generated from the doc comments in `nix/lib`, so a
  # malformed one is a broken build rather than a page nobody notices.
  inherit docs;

  # Every package's `name` must match the file it is defined in: the name is
  # what its derivations are called, so letting it drift from the tree makes
  # targets hard to find. Checking it forces the whole tree, which also
  # catches a typo in a package nothing has asked for yet.
  hw-package-names = pkgs.runCommand "check-hw-package-names" {} ''
    ${
      if flows.misnamed == []
      then ""
      else ''
        echo "packages whose 'name' does not match their file:" >&2
        echo "  ${concatStringsSep "\n  " flows.misnamed}" >&2
        exit 1
      ''
    }
    touch $out
  '';
}
