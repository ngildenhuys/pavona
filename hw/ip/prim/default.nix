# The primitive library.
#
# A directory's `default.nix` holds every package in that directory, rather
# than one file per package: these are small and share a `rtl/` and `lint/`
# directory, so keeping them together keeps the whole set readable at once.
# haumea lifts them, so each is still reached at `self.<name>`.
{
  root,
  self,
  ...
}: let
  inherit (root.nix.hw.library) package;
in {
  prim_assert = package {
    name = "prim_assert";
    deps = [root.hw.lint.common];
    src = {
      headers = [
        ./rtl/prim_assert.sv
        ./rtl/prim_assert_dummy_macros.svh
        ./rtl/prim_assert_yosys_macros.svh
        ./rtl/prim_assert_standard_macros.svh
        ./rtl/prim_assert_sec_cm.svh
        ./rtl/prim_flop_macros.sv
      ];
      verilatorConfig = [./lint/prim_assert.vlt];
      ascentWaivers = [./lint/prim_assert.waiver];
    };
  };

  prim_cdc_rand_delay = package {
    name = "prim_cdc_rand_delay";
    deps = [self.prim_assert];
    src.sv = [./rtl/prim_cdc_rand_delay.sv];
  };

  prim_cipher_pkg = package {
    name = "prim_cipher_pkg";
    deps = [root.hw.lint.common];
    src = {
      sv = [./rtl/prim_cipher_pkg.sv];
      ascentWaivers = [./lint/prim_cipher_pkg.waiver];
    };
  };

  prim_clock_timeout = package {
    name = "prim_clock_timeout";
    deps = [
      self.prim_assert
      self.prim_util
      self.prim_sync_reqack
      root.hw.ip.prim_generic.prim_flop
    ];
    src = {
      sv = [./rtl/prim_clock_timeout.sv];
      top = "prim_clock_timeout";
    };

    model = true;
    modelOptions.generateMain = true;

    filelist = true;
  };

  prim_double_lfsr = package {
    name = "prim_double_lfsr";
    deps = [
      self.prim_assert
      self.prim_lfsr
      root.hw.ip.prim_generic.prim_buf
    ];
    src = {
      sv = [./rtl/prim_double_lfsr.sv];
      top = "prim_double_lfsr";
      verilatorConfig = [./lint/prim_double_lfsr.vlt];
      ascentWaivers = [./lint/prim_double_lfsr.waiver];
    };
  };

  prim_lfsr = package {
    name = "prim_lfsr";
    deps = [
      self.prim_assert
      self.prim_cipher_pkg
    ];
    src = {
      sv = [./rtl/prim_lfsr.sv];
      top = "prim_lfsr";
      ascentWaivers = [./lint/prim_lfsr.waiver];
    };
  };

  prim_sync_reqack = package {
    name = "prim_sync_reqack";
    deps = [
      self.prim_assert
      root.hw.ip.prim_generic.prim_flop_2sync
    ];
    src = {
      sv = [./rtl/prim_sync_reqack.sv];
      top = "prim_sync_reqack";
    };
  };

  prim_util = package {
    name = "prim_util";
    deps = [self.prim_assert];
    src.sv = [./rtl/prim_util_pkg.sv];
  };
}
