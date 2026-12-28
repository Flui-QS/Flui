{
  description = "Flui - Fluid, minimalist Dynamic Island shell built with Quickshell";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems =
        f: nixpkgs.lib.genAttrs supportedSystems (system: f (import nixpkgs { inherit system; }));
    in
    {
      # Standard Nixpkgs Overlay
      overlays.default = final: prev: {
        flui = final.callPackage ./package.nix { };
      };

      # Packages
      packages = forAllSystems (pkgs: {
        default = pkgs.callPackage ./package.nix { };
        flui = pkgs.callPackage ./package.nix { };
      });

      # Formatter
      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);

      # Dev Shell (sets QML_IMPORT_PATH for Flui.* modules so `qs -p shell.qml` works directly)
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = with pkgs; [
            quickshell
            rustc
            cargo
            python3
            curl
            dbus
            libnotify
            bluez
          ];

          shellHook = ''
            export QML_IMPORT_PATH="$PWD''${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
          '';
        };
      });

      # Home Manager Module
      homeManagerModules.default =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.programs.flui;

          mkExtraPlugin =
            src:
            if builtins.pathExists (src + "/Cargo.toml") then
              let
                manifest = builtins.fromJSON (builtins.readFile (src + "/plugin.json"));
                bin = pkgs.rustPlatform.buildRustPackage {
                  pname = "flui-plugin-${manifest.id}";
                  version = manifest.version or "0.1.0";
                  src = lib.cleanSourceWith {
                    inherit src;
                    filter =
                      path: _:
                      let
                        b = baseNameOf path;
                      in
                      b != "target" && b != "bin";
                  };
                  cargoLock.lockFile = src + "/Cargo.lock";
                };
              in
              pkgs.runCommand "flui-plugin-dir-${manifest.id}" { } ''
                mkdir -p "$out/bin"
                cp -r ${src}/* "$out/"
                chmod -R u+w "$out"
                rm -rf "$out/target"
                cp -f ${bin}/bin/* "$out/bin/"
              ''
            else
              src;

          extraPluginPaths = map (p: toString (mkExtraPlugin p)) cfg.extraPlugins;
        in
        {
          options.programs.flui = {
            enable = lib.mkEnableOption "Flui desktop shell";

            package = lib.mkPackageOption self.packages.${pkgs.system} "flui" {
              default = [ "default" ];
            };

            systemd = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Whether to start Flui automatically with graphical-session.target via systemd.";
              };
            };

            bluetoothTransfer = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Install Bluetooth OBEX file transfer runtime dependencies (bluez, dbus, libnotify). Python D-Bus deps are scoped privately inside the flui wrapper to avoid colliding with a global python3.";
              };
            };

            extraPlugins = lib.mkOption {
              type = lib.types.listOf lib.types.path;
              default = [ ];
              description = "Extra plugin directories (flake inputs or local folders following the standard plugin.json layout). Plugins with a Cargo.toml are built automatically.";
            };
          };

          config = lib.mkIf cfg.enable {
            home.packages = [
              cfg.package
            ]
            ++ lib.optionals cfg.bluetoothTransfer.enable [
              pkgs.bluez
              pkgs.dbus
              pkgs.libnotify
            ];

            home.activation.fluiSync = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
              configDir="''${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
              $DRY_RUN_CMD mkdir -p "$configDir"
              $DRY_RUN_CMD ${pkgs.rsync}/bin/rsync -a --chmod=u+w \
                --exclude '/settings.json' \
                --exclude '/.current_theme' \
                --exclude '/.current_theme.backup' \
                --exclude '/styles/themes/matugen/Theme.qml' \
                "${cfg.package}/share/flui/" "$configDir/"

              if [ ! -f "$configDir/settings.json" ] && [ -f "$configDir/settings.json.example" ]; then
                $DRY_RUN_CMD cp --no-preserve=mode "$configDir/settings.json.example" "$configDir/settings.json"
              fi

              $DRY_RUN_CMD mkdir -p "$configDir/styles/themes/matugen"
              if [ ! -f "$configDir/styles/themes/matugen/Theme.qml" ] && [ -f "$configDir/styles/themes/matugen/Theme.qml.example" ]; then
                $DRY_RUN_CMD cp --no-preserve=mode "$configDir/styles/themes/matugen/Theme.qml.example" "$configDir/styles/themes/matugen/Theme.qml"
              fi

              cacheDir="''${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
              $DRY_RUN_CMD mkdir -p "$cacheDir"
              $DRY_RUN_CMD printf '%s\n' ${lib.escapeShellArg (builtins.toJSON extraPluginPaths)} > "$cacheDir/hm-plugins.json"
            '';

            systemd.user.services.flui = lib.mkIf cfg.systemd.enable {
              Unit = {
                Description = "Flui desktop shell";
                PartOf = [ "graphical-session.target" ];
                After = [ "graphical-session.target" ];
              };

              Service = {
                Type = "simple";
                ExecStart = "${cfg.package}/bin/flui";
                Restart = "on-failure";
                RestartSec = 2;
              };

              Install = {
                WantedBy = [ "graphical-session.target" ];
              };
            };
          };
        };

      homeManagerModules.flui = self.homeManagerModules.default;

      # NixOS Module (system-level enablement)
      nixosModules.default =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.programs.flui;
        in
        {
          options.programs.flui = {
            enable = lib.mkEnableOption "Flui desktop shell";
            package = lib.mkPackageOption self.packages.${pkgs.system} "flui" {
              default = [ "default" ];
            };
          };

          config = lib.mkIf cfg.enable {
            environment.systemPackages = [ cfg.package ];
          };
        };

      nixosModules.flui = self.nixosModules.default;
    };
}
