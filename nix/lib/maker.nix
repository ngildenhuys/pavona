/**
Declare a typed function whose signature the documentation can read.

`korora.defun` checks arguments and results but returns a bare lambda, and
a lambda cannot carry attributes — so the types it was declared with are
gone the moment it is built, and the only way to learn what a maker takes
is to read its source.

This wraps `defun` in a functor instead: the result is called exactly like
a function, but it also carries `signature`, which `nix/docs.nix` turns
into the argument and result tables on each page. Documentation that is
generated from the types cannot drift from them.

Declaring the parts by name rather than positionally is the other half of
the point: `defun "x" [a] b impl` reads as four unlabelled arguments.

# Inputs

`name`
: The maker's attribute path, used in type errors.

`args`
: The type of the single argument. Usually a struct, which the
  documentation expands into a field table.

`result`
: The type of the return value.

`impl`
: The implementation.

# Examples

```nix
maker {
  name = "hw.filelist";
  args = argsType;
  result = types.derivation;
  impl = args: pkgs.runCommand … ;
}
```
*/
{root}: let
  types = root.nix.lib.korora;

  # The marker a built maker carries, so documentation can find it.
  makerType = types.new {
    name = "maker";
    verify = v: v.__typedMaker or false;
    explain = _: "value is not a typed maker; build it with maker";
  };

  argsType = (types.struct "maker.args" {
    name = types.string;
    args = types.type;
    result = types.type;
    impl = types.function;
  }).override {unknown = false;};
in
  types.defun "maker" [argsType] makerType (
    args: {
      __typedMaker = true;

      # Callable exactly like the `defun` it wraps.
      __functor = _: types.defun args.name [args.args] args.result args.impl;

      signature = {inherit (args) name args result;};
    }
  )
