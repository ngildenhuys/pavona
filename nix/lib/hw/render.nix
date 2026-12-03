/**
Rendering Nix values into the spellings EDA tools expect.
*/
_: let
  inherit (builtins) isBool isString;
in {
  /**
  A Verilog define, as a tool spells it.

  Booleans render as 1/0, which is how a define reads inside an
  `` `ifdef `` guarded source.

  # Inputs

  `value`
  : A string, int or bool.

  # Examples

  ```nix
  render.define true  => "1"
  render.define "foo" => "foo"
  ```
  */
  define = value:
    if isBool value
    then
      (
        if value
        then "1"
        else "0"
      )
    else toString value;

  /**
  An elaboration parameter, as a tool spells it.

  Booleans keep their SystemVerilog spelling and strings are quoted,
  because the value is substituted into the design rather than into the
  preprocessor — which is why this differs from `define`.

  # Inputs

  `value`
  : A string, int or bool.

  # Examples

  ```nix
  render.param true  => "true"
  render.param "foo" => "\"foo\""
  ```
  */
  param = value:
    if isBool value
    then
      (
        if value
        then "true"
        else "false"
      )
    else if isString value
    then ''"${value}"''
    else toString value;
}
