/**
The Verilator argument file for a source set.

Shared by the lint and model flows, so they cannot drift in how they
describe a design.

Paths into the repository are written relative, so the file is identical
whatever the source tree hashes to and is cached on its own.
*/
{
  root,
  pkgs,
  lib,
}: let
  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw maker;

  argsType = (types.struct "hw.args.verilator.args" {
    name = types.string;
    src = hw.types.sources;

    # Omitted by a lint of something that elaborates nothing.
    top = types.optionalAttr types.string;

    defines = types.optionalAttr (types.attrsOf hw.types.paramValue);
    params = types.optionalAttr (types.attrsOf hw.types.paramValue);

    # C and C++ sources to compile into an executable. Left out by lint,
    # which has nothing to link.
    withCSources = types.optionalAttr types.bool;
  }).override {unknown = false;};
in
  maker {
    name = "hw.args.verilator";
    args = argsType;
    result = types.derivation;
    impl = args: let
      inherit (args) src;
    in
      pkgs.writeText "${args.name}.vc" (
        lib.concatStringsSep "\n" (
          map (d: "+incdir+${d}") (hw.sources.relative (hw.sources.incdirs src))
          # Configuration first: Verilator applies `lint_off` to what follows
          # it, so a waiver listed after the file it waives does nothing.
          ++ hw.sources.relative src.verilatorConfig
          ++ hw.sources.relative src.sv
          ++ lib.optionals (args.withCSources or false) (
            hw.sources.relative (src.c ++ src.cpp)
          )
          ++ lib.optional (args.top or null != null) "--top-module ${args.top}"
          ++ lib.mapAttrsToList (k: v: "-G${k}=${hw.render.param v}") (args.params or {})
          ++ lib.mapAttrsToList (k: v: "-D${k}=${hw.render.define v}") (args.defines or {})
          ++ [""]
        )
      );
  }
