# Evaluate the Kororā test suite and report which cases fail.
#
# The suite is written for `nix-unit`, which is the better tool for working on
# it interactively:
#
#   nix run nixpkgs#nix-unit -- --flake '.#lib.x86_64-linux.korora.tests'
#
# This exists so the suite also runs under `nix flake check`, without taking
# on another flake input or recursive Nix inside a derivation. It is not a
# full nix-unit replacement: `expectedError` cases are only checked to throw,
# not for the error type, because `tryEval` does not report one.
{lib}: let
  inherit (builtins) tryEval;

  check = name: test: let
    evaluated = tryEval (
      # Deep-force, so a lazily thrown error inside a list or attribute set
      # is caught here rather than escaping the check.
      lib.deepSeq test.expr test.expr
    );
  in
    if test ? expectedError
    then
      if evaluated.success
      then ["${name}: expected an error, got ${lib.generators.toPretty {} evaluated.value}"]
      else []
    else if !evaluated.success
    then ["${name}: threw an error, expected ${lib.generators.toPretty {} test.expected}"]
    else if evaluated.value != test.expected
    then [
      ''
        ${name}:
             expected: ${lib.generators.toPretty {} test.expected}
                  got: ${lib.generators.toPretty {} evaluated.value}''
    ]
    else [];

  walk = prefix: attrs:
    lib.concatLists (
      lib.mapAttrsToList (
        name: value:
          if value ? expr
          then check "${prefix}${name}" value
          else if lib.isAttrs value
          then walk "${prefix}${name}." value
          else []
      )
      attrs
    );
in
  # The list of failures; empty when the suite passes.
  tests: walk "" tests
