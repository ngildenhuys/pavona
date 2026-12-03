# The `hw` that node files under `hw/` receive.
#
# It is the generic library from `nix/lib/hw` with this project's defaults
# folded into `hw.package`, so a node states what it is and not what every
# node in the repository has in common. A node can still override any of
# them: the defaults are merged under the node's own arguments.
#
# This exists as its own file because a package builds its derivations when
# it is defined, so the defaults have to reach a node before the tree is
# loaded — while `flows.nix` needs the finished tree. One file could not do
# both without a cycle.
#
# Verible waivers are deliberately *not* defaulted here. A repository-wide
# set would let every file be linted once for the whole repository, since the
# per-file derivations would then hash the same wherever a file was reached
# from — but it would also mean that editing any waiver re-lints everything.
# Taking each design's own waivers instead lints a shared file once per
# distinct waiver set, which is the cheaper failure mode: a Verible lint is
# milliseconds, and waivers are edited by hand.
{
  root,
  # Compile Verilator models through ccache. Needs a one-time setup on the
  # machine; see the `hw.model.verilator` docs.
  ccache ? false,
}: let
  inherit (root.nix.lib) hw;

  defaults = {
    # Lint and synthesis read the synthesisable view of the design, which is
    # what the FuseSoC `lint` targets selected with this same define.
    defines.SYNTHESIS = true;

    modelOptions = {inherit ccache;};
  };
in
  hw
  // {
    package = a: hw.package (defaults // a);
  }
