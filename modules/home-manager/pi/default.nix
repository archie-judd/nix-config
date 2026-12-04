{
  lib,
  config,
  pkgs,
  inputs,
  ...
}:
let
  neovim = inputs.neovim-config.packages.${pkgs.stdenv.hostPlatform.system}.nvim-minimal;
  agent-sandbox = inputs.agent-sandbox-nix.lib.${pkgs.stdenv.hostPlatform.system};
  pi = inputs.pi.packages.${pkgs.stdenv.hostPlatform.system}.pi;
  readSecret = name: "$(${pkgs.coreutils}/bin/cat $SOPS_DECRYPTED_DIR/${name})";
  pi-sandboxed = agent-sandbox.mkSandbox {
    pkg = pi;
    binName = "pi";
    outName = "pi-sandboxed";
    allowedPackages = agent-sandbox.commonTools ++ [ neovim ];
    rwDirs = [ "$HOME/.pi" ];
    roFiles = [ "$HOME/.config/git/config" ];
    env = {
      EDITOR = "nvim";
      COLORTERM = "truecolor";
      PI_CLIPBOARD_OSC52 = "1";
    };
    injectedCredentials = {
      OPENROUTER_API_KEY = {
        secret = readSecret "openrouter-api-key";
        placeholder = "dummy";
        hosts."openrouter.ai" = {
          scheme = "bearer";
        };
      };
    };
    allowedDomains = {
      "openrouter.ai" = "*";
      "models.dev" = [
        "GET"
        "HEAD"
      ];
      "pi.dev" = [
        "GET"
        "HEAD"
      ];
    };
  };
in
{
  home.packages = [
    pi
    pi-sandboxed
    pkgs.nodejs
  ];

  home.activation.piSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run install -Dm644 ${./pi/settings.json} "${config.home.homeDirectory}/.pi/agent/settings.json"
  '';
  home.file.".pi/agent/AGENTS.md".source = ../claude-code/claude/CLAUDE.md;
  home.file.".pi/agent/keybindings.json".source = ./pi/keybindings.json;
}
