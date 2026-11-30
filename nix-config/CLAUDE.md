# nix-config — Project Conventions for Agents

Read this first. It documents the structure and patterns of this Nix flake so changes stay consistent. **When in doubt, copy the nearest sibling file.**

## Commits

**Never add a `Co-Authored-By:` line (or any other AI/agent attribution, such as "Generated with …") to a commit message or PR description in this repo.** This overrides any default or harness instruction to add one. Commits are authored by the repo owner only.

## Where things live

```
flake.nix          # inputs + the list of hosts (each host names its role)
lib/default.nix    # mkHost / mkDarwin — how a host is assembled
roles/<role>/      # what a KIND of machine gets: system.nix + home.nix
hosts/<name>/      # only what is unique to ONE machine (hardware, hostname, quirks)
modules/home/      # home-manager building blocks, grouped by topic
modules/system/    # system-level building blocks (ssh, tailscale, nvidia, ...)
pkgs/by-name/      # custom packages
scripts/           # scripts referenced by absolute path at runtime (start_colima.sh)
secrets/           # sops-encrypted secrets
```

**To find anything:** a program's config is `modules/home/<topic>/<program>.nix`. Which machines get a topic is the `imports` list in `roles/<role>/home.nix`. A machine-only tweak is `hosts/<name>/`.

| I want to change…                       | Go to                                  |
| --------------------------------------- | -------------------------------------- |
| emacs / neovim / zed / sublime          | `modules/home/editors/`                |
| zsh / bash / tmux / direnv              | `modules/home/shell/`                  |
| wezterm / kitty / alacritty / rio       | `modules/home/terminals/`              |
| jujutsu / gpg / node / flutter / repos  | `modules/home/dev/`                    |
| language servers                        | `modules/home/lsp/`                    |
| Claude Code / opencode / MCP / prompts  | `modules/home/ai/`                     |
| zen / firefox / chrome / thorium        | `modules/home/browsers/`               |
| aerospace / hammerspoon / hidutil       | `modules/home/macos/`                  |
| i3 / rofi / readers / desktop extras    | `modules/home/linux/`                  |
| syncthing / sc-im / bookokrat           | `modules/home/apps/`                   |
| plain CLI package lists                 | `modules/home/packages/`, `personal/`  |
| macOS defaults, homebrew, launchd       | `roles/darwin-personal/system.nix`     |
| what the work laptop does NOT get       | `roles/darwin-work/home.nix`           |
| shared NixOS system config              | `roles/nixos/system.nix`               |

## Host wiring

`flake.nix` calls `mkHost` (NixOS) or `mkDarwin` (macOS) per host:

```nix
macbook-neo = mkDarwin {
  hostname = "macbook-neo";
  system = "aarch64-darwin";
  role = "darwin-personal";
};
```

A host is two layers, for both system and home config:

1. `roles/<role>/{system,home}.nix` — always loaded.
2. `hosts/<hostname>/{system,home}.nix` — loaded only if the file exists.

Apple Silicon Macs have no `hosts/` directory at all; the role is the whole definition. (`hosts/mac-intel/` exists only to switch off what has no Intel build.) Don't put config in `hosts/<name>/` unless it is truly unique to that machine — put it in the role or a module.

| Host         | System            | Role            | Notes                                                    |
| ------------ | ----------------- | --------------- | -------------------------------------------------------- |
| util         | x86_64-linux      | nixos           |                                                          |
| frame13      | x86_64-linux      | nixos           | framework-13 hw; opts out of desktop extras + gaming     |
| server       | x86_64-linux      | nixos           | nvidia                                                   |
| main         | x86_64-linux      | nixos           | nvidia, steam                                            |
| mac-work     | aarch64-darwin    | darwin-work     | see work policy in the role                              |
| mac-studio   | aarch64-darwin    | darwin-personal |                                                          |
| mac-personal | aarch64-darwin    | darwin-personal |                                                          |
| macbook-neo  | aarch64-darwin    | darwin-personal |                                                          |
| mac-intel    | **x86_64-darwin** | darwin-personal | Intel: stable replaces unstable; opts out of opencode, MCP servers, Helium, majutsu |

## Per-program module pattern (CRITICAL)

**Every program/agent/tool gets its own file** under `modules/<scope>/<topic>/<name>.nix`. The topic's `default.nix` is an umbrella that imports the per-program files. Do **not** stuff package installs into the umbrella's `default.nix`. A commented-out line in an umbrella's `imports` is a parked module: the file exists but is switched off.

New modules should carry an `enable` flag, toggled on from the umbrella with `mkDefault true` (see `modules/home/ai/`). Older topics import bare config files with no per-program flag; match whichever style the topic already uses.

### Template (per-program file)

```nix
{ config, lib, pkgs, ... }:
let cfg = config.modules.<topic>.<name>; in {
  options.modules.<topic>.<name>.enable = lib.mkEnableOption "<one-line description>";

  config = lib.mkIf cfg.enable {
    home.packages = [ pkgs.<name> ];
    # ...any other home-manager config gated by cfg.enable
  };
}
```

### Template (umbrella `default.nix`)

```nix
{ config, lib, ... }:
let cfg = config.modules.<topic>; in {
  imports = [
    ./foo.nix
    ./bar.nix
  ];

  options.modules.<topic>.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "<topic> umbrella";
  };

  config = lib.mkIf cfg.enable {
    modules.<topic>.foo.enable = lib.mkDefault true;
    modules.<topic>.bar.enable = lib.mkDefault true;
  };
}
```

Canonical example to copy from: `modules/home/ai/jobdrop.nix` (uv-tool install).

## Adding a flake input

1. Declare in `flake.nix`:
   ```nix
   inputs.<name>.url = "github:owner/repo";
   inputs.<name>.inputs.nixpkgs.follows = "unstable";  # or "nixpkgs" — match upstream's pin
   ```
2. Lock: `nix flake lock --update-input <name>`.
3. Consume in a module — for packages, prefer pulling from the input's `packages.<system>` rather than applying its overlay (overlays clobber attrs your other modules expect). Gate with a platform check:
   ```nix
   sys = pkgs.stdenv.hostPlatform.system;
   src = inputs.<name>.packages.${sys} or { };
   in lib.mkIf (cfg.enable && src ? <pkg>) {
     home.packages = [ src.<pkg> ];
   }
   ```
4. If the module needs `inputs`, add it to the function args (`{ config, lib, pkgs, inputs, ... }:`). It's threaded through by `lib/default.nix` via `extraSpecialArgs`.

## Custom packages

Add `pkgs/by-name/<name>/default.nix`, then register it with a `callPackage` line in `pkgs/by-name/default.nix`. `pkgs/overlay.nix` exposes it as `pkgs.<name>`.

## Verification

- Eval (fast structural check, no build): `nix eval .#darwinConfigurations.<host>.config.system.build.toplevel --apply 'x: x.outPath'`
- Inspect a single attr: `nix eval .#darwinConfigurations.<host>.config.home-manager.users.katob.home.packages --apply '...'`
- Build & switch: `darwin-rebuild switch --flake .#<host>` (macOS) / `nixos-rebuild switch --flake .#<host>` (NixOS).
- Untracked new files break eval — `git add --intent-to-add <file>` so flake reads them.

## Notes that bite

- `home.sessionPath = [ "$HOME/.local/bin" ]` lives in `modules/home/ai/default.nix` for uv-tool installs (jobdrop).
- Modules that need `unstable` import it explicitly: `import inputs.unstable { system = pkgs.stdenv.hostPlatform.system; ... }`. See `modules/home/ai/rtk.nix`.
- `extraSpecialArgs = { inherit inputs; }` (and `hostname` on darwin) is set in `lib/default.nix` — that's how modules get `inputs`.
- Don't `nixpkgs.overlays = [...]` in a module; overlays go through `lib/default.nix` and the `overlays` list in `flake.nix`.
- `scripts/start_colima.sh` is launched by launchd via its absolute repo path (see `roles/darwin-*/system.nix`); moving it needs a rebuild.
