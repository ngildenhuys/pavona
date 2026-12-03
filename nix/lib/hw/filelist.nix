/**
A `.f` filelist for a source set.

This is the artefact FuseSoC was really being run for in the existing flows,
and the easiest thing to hand to an external or proprietary tool. Unlike
the other artefacts it is tool-neutral, which is why it has no tool
namespace of its own.

It carries repository-relative paths and so depends on no source
derivation; `tree` on the result is what those paths are relative to.
*/
{
  root,
  pkgs,
  lib,
}: let
  types = root.nix.lib.korora;
  inherit (root.nix.lib) hw maker;

  argsType = (types.struct "hw.filelist.args" {
    name = types.string;
    src = hw.types.sources;

    # Include `+define+` lines. Off by default, because most consumers set
    # their defines on their own command line and would then set them
    # twice.
    defines = types.optionalAttr (types.attrsOf hw.types.paramValue);
  }).override {unknown = false;};
in
  maker {
    name = "hw.filelist";
    args = argsType;
    result = types.derivation;
    impl = args: let
      inherit (args) name src;

      f = pkgs.writeText "${name}.f" (
        lib.concatStringsSep "\n" (
          map (d: "+incdir+${d}") (hw.sources.relative (hw.sources.incdirs src))
          ++ lib.mapAttrsToList (k: v: "+define+${k}=${hw.render.define v}") (args.defines or {})
          ++ hw.sources.relative src.sv
          ++ [""]
        )
      );
    in
      pkgs.runCommand "filelist-${name}" {
        passthru = {
          inherit src f;
          tree = hw.sources.tree (src.sv ++ src.headers);
        };
        meta.description = "Filelist for ${name}";
      } ''
        mkdir -p "$out"
        ln -s ${f} "$out/${name}.f"
      '';
  }
