"""Put each generated signature under the heading it belongs to.

nixdoc heads every documented attribute with ``## `name```; a module that is
itself a single maker has only its own ``# name``. Either way the signature
belongs directly under that heading, rather than in a second section with the
same name further down the page.

Usage: splice-signatures.py <page.md> <signatures.json>
"""

import json
import re
import sys

HEADING = re.compile(r"^#{1,2} `?([A-Za-z0-9_.]+)`?( \{#|$)")


def main(page, signatures):
    with open(signatures) as handle:
        sigs = json.load(handle)

    out = []
    used = set()

    with open(page) as handle:
        for line in handle:
            out.append(line)
            match = HEADING.match(line.rstrip())
            if match and match.group(1) in sigs and match.group(1) not in used:
                used.add(match.group(1))
                out.append("\n" + sigs[match.group(1)])

    # A module whose own name never appeared as a heading still needs its
    # signature somewhere; give it a section of its own at the end.
    for name, block in sigs.items():
        if name not in used:
            out.append("\n## Signature\n\n" + block)

    with open(page, "w") as handle:
        handle.write("".join(out))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
