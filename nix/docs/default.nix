# The documentation site for this repository's Nix library.
#
# Every module under `nix/lib` carries its own documentation, as RFC-145
# doc comments: a `/** … */` before the lambda describes the module, and one
# before an attribute describes that attribute. `nixdoc` turns those into
# CommonMark and mdBook turns that into a site, so the documentation cannot
# drift from the code — there is nowhere else for it to live.
#
# Vendored code is left out: Kororā is third-party and keeps its own README.
{
  root,
  pkgs,
  lib,
  repoRoot,
}: let
  # The library being documented, as distinct from nixpkgs' `lib`.
  library = root.nix.lib;
  libRoot = repoRoot + "/nix/lib";

  # Mirrors how haumea loads the tree, so a module's page is titled with the
  # attribute path you would actually use to reach it.
  attrPath = file: let
    relative = lib.removePrefix "./nix/lib/" (library.filesets.relative file);
    parts = lib.splitString "/" (lib.removeSuffix ".nix" relative);
  in
    # `default.nix` documents the directory it sits in.
    if lib.last parts == "default"
    then lib.init parts
    else parts;

  modules =
    map (file: rec {
      inherit file;
      path = attrPath file;
      name = lib.concatStringsSep "." path;
      page = "${name}.md";
    }) (
      lib.filter
      (file: !(lib.hasInfix "/korora/" (toString file)))
      (library.filesets.byExtension ["nix"] libRoot)
    );

  sorted = lib.sort (a: b: a.name < b.name) modules;

  # mdBook wants one nesting level per `-` indent; grouping by the top-level
  # namespace is enough structure for a library this size.
  namespaces = lib.unique (map (m: lib.head m.path) sorted);

  summary =
    ''
      # Summary

      [Overview](index.md)

    ''
    + lib.concatMapStrings (
      ns: let
        inNs = lib.filter (m: lib.head m.path == ns) sorted;
        top = lib.filter (m: lib.length m.path == 1) inNs;
        rest = lib.filter (m: lib.length m.path > 1) inNs;
        entry = m: "[${m.name}](${m.page})";
      in
        (
          # A namespace with no module of its own becomes a draft chapter: a
          # heading that groups its children without pretending to be a page.
          if top != []
          then "- ${entry (lib.head top)}\n"
          else "- [${ns}]()\n"
        )
        + lib.concatMapStrings (m: "  - ${entry m}\n") rest
    )
    namespaces;

  index =
    ''
      # Pavona Nix library

      Generated from the doc comments in `nix/lib`. Each page below is one
      module; the attribute path in its title is how you reach it from
      `lib.<system>` on this flake.

    ''
    + lib.concatMapStrings (m: "- [${m.name}](${m.page})\n") sorted;

  # --- Signatures, read from the korora types the makers were declared with.

  # Type names are already structural — `attrsOf<union<string,int,bool>>` —
  # so rendering one is just its name. Optionality is shown in its own
  # column, so the `optionalAttr<…>` wrapper is unwrapped here rather than
  # repeated.
  bareName = type: let
    n = type.name;
  in
    if lib.hasPrefix "optionalAttr<" n
    then lib.removeSuffix ">" (lib.removePrefix "optionalAttr<" n)
    else n;

  fieldRows = members:
    lib.concatStrings (
      lib.mapAttrsToList (
        field: type: "| `${field}` | `${bareName type}` | ${
          if type.__optional or false
          then "no"
          else "yes"
        } |\n"
      )
      members
    );

  # The body of a signature: what it takes, what it returns, and — when the
  # argument is a struct, which knows its own members — what its fields are.
  renderSignature = sig: let
    inherit (sig) args result;
  in
    ''
      Takes `${args.name}`, returns `${result.name}`.
    ''
    + lib.optionalString (args ? members) ''

      | field | type | required |
      | --- | --- | --- |
      ${fieldRows args.members}
    '';

  isMaker = v: v.__typedMaker or false;

  # Every signature on a page, keyed by the heading nixdoc gives it.
  #
  # A module that is itself a maker has no such heading, so its signature is
  # keyed by the module name and appended under one of its own. Makers that
  # have a page of their own are skipped here, so nothing is documented twice.
  signaturesFor = m: let
    value = lib.attrByPath m.path null library;
    hasOwnPage = attr: lib.any (other: other.name == "${m.name}.${attr}") modules;
  in
    if value == null
    then {}
    else if isMaker value
    then {${m.name} = renderSignature value.signature;}
    else if lib.isAttrs value
    then
      lib.listToAttrs (
        map (attr: lib.nameValuePair "${m.name}.${attr}" (renderSignature value.${attr}.signature)) (
          lib.filter (attr: !hasOwnPage attr && isMaker value.${attr}) (lib.attrNames value)
        )
      )
    else {};

  bookToml = ''
    [book]
    title = "Pavona Nix library"
    src = "src"

    [output.html]
    default-theme = "rust"
    no-section-label = true
  '';
in
  pkgs.runCommand "pavona-nix-docs" {
    nativeBuildInputs = [pkgs.nixdoc pkgs.mdbook pkgs.python3];
    meta.description = "Documentation site for the Pavona Nix library";
  } ''
    mkdir -p book/src

    cp ${pkgs.writeText "book.toml" bookToml} book/book.toml
    cp ${pkgs.writeText "SUMMARY.md" summary} book/src/SUMMARY.md
    cp ${pkgs.writeText "index.md" index} book/src/index.md

    ${lib.concatMapStrings (m: ''
        nixdoc --prefix "" --category ${lib.escapeShellArg m.name} \
          --description ${lib.escapeShellArg m.name} \
          --file ${m.file} >"book/src/${m.page}"
        python3 ${./splice-signatures.py} "book/src/${m.page}" \
          ${pkgs.writeText "${m.name}.signatures.json" (builtins.toJSON (signaturesFor m))}
      '')
      sorted}

    mdbook build book --dest-dir "$out"
  ''
