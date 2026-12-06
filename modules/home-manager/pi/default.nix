{
  lib,
  config,
  pkgs,
  inputs,
  isWork,
  ...
}:
let
  neovim = inputs.neovim-config.packages.${pkgs.stdenv.hostPlatform.system}.nvim-minimal;
  agent-sandbox = inputs.agent-sandbox-nix.lib.${pkgs.stdenv.hostPlatform.system};
  pi = inputs.pi.packages.${pkgs.stdenv.hostPlatform.system}.pi;
  readSecret = name: "$(${pkgs.coreutils}/bin/cat $SOPS_DECRYPTED_DIR/${name})";
  piAppendSystem = pkgs.runCommand "pi-APPEND_SYSTEM.md" { } ''
    ${pkgs.gawk}/bin/awk '
      NR == 1 && /^---$/ { in_frontmatter = 1; next }
      in_frontmatter && /^---$/ { in_frontmatter = 0; next }
      !in_frontmatter && !started && /^$/ { next }
      !in_frontmatter { started = 1; print }
    ' ${../claude-code/claude/output-styles/terse.md} > "$out"
  '';
  pi-sandboxed = agent-sandbox.mkSandbox {
    pkg = pi;
    binName = "pi";
    outName = "pi-sandboxed";
    allowedPackages = agent-sandbox.commonTools ++ [ neovim ];
    rwDirs = [ "$HOME/.pi" ];
    roFiles = [ "$HOME/.config/git/config" ];
    maskedDirs = lib.optional (!isWork) "$HOME/vaults";
    env = {
      EDITOR = "nvim";
      COLORTERM = "truecolor";
      PI_CLIPBOARD_OSC52 = "1";
      PI_SEARCH_MODEL = "\${PI_SEARCH_MODEL:-~anthropic/claude-haiku-latest}";
    };
    injectedCredentials = {
      OPENROUTER_API_KEY = {
        secret = readSecret "openrouter-api-key";
        placeholder = "dummy";
        hosts."openrouter.ai" = [
          {
            scheme = "header";
            header = "x-api-key";
          }
          { scheme = "bearer"; }
        ];
      };
      GH_TOKEN = {
        secret = readSecret "github-read-token-personal";
        placeholder = "dummy";
        hosts."api.githubcopilot.com" = {
          scheme = "bearer";
        };
      };
    };
    allowedDomains = {
      "openrouter.ai" = "*";
      "api.githubcopilot.com/mcp/readonly" = "*";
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
    run install -Dm644 ${./pi/mcp.json} "${config.home.homeDirectory}/.pi/agent/mcp.json"
  '';
  home.file = {
    ".pi/agent/AGENTS.md".source = ../claude-code/claude/CLAUDE.md;
    ".pi/agent/APPEND_SYSTEM.md".source = piAppendSystem;
    ".pi/agent/extensions/zdr-search.ts" = {
      source = ./pi/extensions/zdr-search.ts;
      force = true;
    };
    ".pi/agent/models.json" = {
      source = ./pi/models.json;
      force = true;
    };
    ".pi/agent/keybindings.json".source = ./pi/keybindings.json;
  };
}
