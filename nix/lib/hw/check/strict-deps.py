"""Report symbols a package uses without declaring where they come from.

`verible-verilog-project file-deps` prints one line per edge:

    "a.sv" depends on "b.sv" for symbols { x, y }

An edge out of one of the package's *own* files is a use of something it
named directly, so the file it lands in must be one the package is allowed
to name: its own, or one made visible by a direct dependency. An edge out of
a dependency's file is that dependency's business, not ours.

Usage: strict-deps.py <name> <deps.json> <file-deps output>

`deps.json` carries `own` and `allowed`, both lists of repository-relative
paths.
"""

import json
import re
import sys

EDGE = re.compile(r'^"(?P<src>[^"]+)" depends on "(?P<dst>[^"]+)" for symbols \{(?P<syms>[^}]*)\}')


def main(name, config, edges):
    with open(config) as handle:
        cfg = json.load(handle)

    own = set(cfg["own"])
    allowed = set(cfg["allowed"])

    # symbol -> file it was found in, for everything undeclared
    leaks = {}

    with open(edges) as handle:
        for line in handle:
            match = EDGE.match(line.strip())
            if not match:
                continue
            if match.group("src") not in own:
                continue
            if match.group("dst") in allowed:
                continue
            for symbol in match.group("syms").split(","):
                symbol = symbol.strip()
                if symbol:
                    leaks.setdefault(symbol, match.group("dst"))

    if not leaks:
        return 0

    print(f"{name} uses symbols it does not depend on:", file=sys.stderr)
    for symbol, where in sorted(leaks.items()):
        print(f"  {symbol:<32} defined in {where}", file=sys.stderr)
    print(
        "\nThese resolve only because some dependency happens to pull them in."
        "\nAdd the package that provides each one to `src`, or have the"
        "\ndependency `exports` it if it is part of that dependency's"
        "\ninterface.",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2], sys.argv[3]))
