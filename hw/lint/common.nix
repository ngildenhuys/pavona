# Waivers and lint rules shared by every block in the repository.
#
# The FuseSoC core this replaces also depended on
# `lowrisc:tool:check_tool_requirements`, which asserted that the tools on
# $PATH were the expected versions. Nix pins the tools, so there is nothing
# left to check.
#
# Ascent Lint's `ascentlint-config.tcl` is not carried here yet; it belongs
# with the Ascent Lint flow, which has not been ported.
{root, ...}: let
  inherit (root.nix.hw.library) package;
in
  package {
    name = "common";
    src = {
      verilatorConfig = [./tools/verilator/common.vlt];
      veribleWaivers = [./tools/veriblelint/common.vbl];
      veribleRules = [./tools/veriblelint/lowrisc-styleguide.rules.verible_lint];
      ascentWaivers = [./tools/ascentlint/common.waiver];
    };
  }
