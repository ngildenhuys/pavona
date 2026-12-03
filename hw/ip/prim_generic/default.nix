# Technology-independent implementations of the primitives.
#
# Each of these has a sibling for every other technology — Xilinx, ASAP7.
# FuseSoC picked between them with a virtual core and `--mapping`; here each
# is simply its own package, and a design merges the one it wants.
{
  root,
  self,
  ...
}: let
  inherit (root.nix.hw.library) package;
in {
  prim_buf = package {
    name = "prim_buf";
    deps = [root.hw.ip.prim.prim_assert];
    src = {
      sv = [./rtl/prim_buf.sv];
      top = "prim_buf";
    };
  };

  prim_flop = package {
    name = "prim_flop";
    deps = [root.hw.ip.prim.prim_assert];
    src = {
      sv = [./rtl/prim_flop.sv];
      top = "prim_flop";
    };
  };

  prim_flop_2sync = package {
    name = "prim_flop_2sync";
    deps = [
      root.hw.ip.prim.prim_assert
      root.hw.ip.prim.prim_cdc_rand_delay
      self.prim_flop
    ];
    src = {
      sv = [./rtl/prim_flop_2sync.sv];
      top = "prim_flop_2sync";
      ascentWaivers = [./lint/prim_generic_flop_2sync.waiver];
    };
  };
}
