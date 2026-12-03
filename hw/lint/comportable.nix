# Waivers for the register interface and alert plumbing that every
# comportable IP gets from the generators.
{root, ...}: let
  inherit (root.nix.hw.library) package;
in
  package {
    name = "comportable";
    src = {
      verilatorConfig = [./tools/verilator/comportable.vlt];
      ascentWaivers = [./tools/ascentlint/comportable.waiver];
    };
  }
