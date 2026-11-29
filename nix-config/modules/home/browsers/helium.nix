{ pkgs, lib, ... }:
{
  # No Intel Mac build upstream.
  home.packages = lib.optional (pkgs.stdenv.hostPlatform.system != "x86_64-darwin")
    pkgs.nur.repos.forkprince.helium-nightly;
}
