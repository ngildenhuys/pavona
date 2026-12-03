{
  description = "A very basic flake";

  inputs = {
    nixpkgs = {
      url = "github:nixos/nixpkgs?ref=nixos-unstable";
    };
    pyproject-nix = {
      url = "github:pyproject-nix/pyproject.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pyproject-build-systems = {
      url = "github:pyproject-nix/build-system-pkgs";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.pyproject-nix.follows = "pyproject-nix";
    };
    uv2nix = {
      url = "github:pyproject-nix/uv2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    haumea = {
      url = "github:nix-community/haumea/v0.2.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    nixpkgs,
    pyproject-nix,
    pyproject-build-systems,
    uv2nix,
    haumea,
    ...
  }: let
    systems = [
      "x86_64-linux"
      "aarch64-linux"
      # "x86_64-darwin"
      # "aarch64-darwin"
    ];

    forAllSystems = nixpkgs.lib.genAttrs systems;

    # One tree, rooted at the repository. Every `.nix` file anywhere under
    # it is an attribute at the path of its location, so the build system and
    # the hardware it builds are the same tree: `root.nix.lib.hw` is the
    # library, `root.nix.hw` is this project's policy, and `root.hw` is the
    # hardware itself. A file takes what it needs from `root` rather than
    # from a binding threaded through here.
    #
    # haumea reads a directory only when something asks for it, so rooting
    # here does not walk `sw/` or `third_party/` unless a path leads there.
    #
    # `liftDefault` merges a directory's `default.nix` into the directory, so
    # `korora` is the type system rather than `korora.default`, and the
    # packages in `hw/ip/prim/default.nix` sit directly under `ip.prim`.
    mkTree = system: let
      pkgs = nixpkgs.legacyPackages.${system};
    in
      haumea.lib.load {
        src = ./.;
        inputs = {
          inherit pkgs;
          inherit (pkgs) lib;
          repoRoot = ./.;
          flakeInputs = {
            inherit pyproject-build-systems pyproject-nix uv2nix;
          };
        };
        # Everything but this file, which is the tree's own definition.
        loader = [
          {
            matches = file: file != "flake.nix" && nixpkgs.lib.hasSuffix ".nix" file;
            loader = haumea.lib.loaders.default;
          }
        ];
        transformer = haumea.lib.transformers.liftDefault;
      };

    trees = forAllSystems mkTree;
  in {
    lib = forAllSystems (system: trees.${system}.nix.lib);
    legacyPackages = forAllSystems (
      system:
        trees.${system}.nix.packages
        // {
          inherit (trees.${system}.nix) docs;
          hw = trees.${system}.nix.hw.flows;
        }
    );

    packages = forAllSystems (system: {inherit (trees.${system}.nix) docs;});
    devShells = forAllSystems (system: trees.${system}.nix.devShells);
    checks = forAllSystems (system: trees.${system}.nix.checks);
  };
}
