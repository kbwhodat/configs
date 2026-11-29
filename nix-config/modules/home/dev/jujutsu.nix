{ config, pkgs, ...}:
{
  programs.jujutsu = {
    enable = true;
    settings = {
      user = {
        email = "byantalok@yahoo.com";
        name = "kbwhodat";
      };
      # Sign with the SSH key, once, at push time.  jj rewrites commits
      # constantly; signing every rewrite ("own") is slow and pointless.
      signing = {
        behavior = "drop";
        backend = "ssh";
        key = "~/.ssh/id_ed25519.pub";
      };
      git.sign-on-push = true;
    };
  };
}
