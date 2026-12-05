{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  inputs,
  isWork,
  ...
}:
let
  neovim = inputs.neovim-config.packages.${pkgs.stdenv.hostPlatform.system}.nvim-minimal;
  agent-sandbox = inputs.agent-sandbox-nix.lib.${pkgs.stdenv.hostPlatform.system};
  readSecret = name: "$(${pkgs.coreutils}/bin/cat $SOPS_DECRYPTED_DIR/${name})";
  accounts = {
    work = {
      claudeSecretName = "claude-code-oauth-token-work";
      githubSecretName = "github-pat-work";
      claudeConfigDir = "$HOME/.claude";
    };
    personal = {
      claudeSecretName = "claude-code-oauth-token-personal";
      githubSecretName = "github-read-token-personal";
      claudeConfigDir = "$HOME/.claude-personal";
    };
  };
  defaultAccount = if isWork then accounts.work else accounts.personal;
  configDirNames = lib.optional isWork ".claude" ++ [ ".claude-personal" ];
  mkClaudeSandbox =
    {
      outName,
      configDir,
      claudeSecretName,
      githubSecretName,
    }:
    agent-sandbox.mkSandbox {
      pkg = pkgs-unstable.claude-code;
      binName = "claude";
      outName = outName;
      allowedPackages = agent-sandbox.commonTools ++ [ neovim ];
      rwDirs = [ configDir ];
      roFiles = [ "$HOME/.config/git/config" ];
      maskedDirs = lib.optional (!isWork) "$HOME/vaults";
      env = {
        EDITOR = "nvim";
        COLORTERM = "truecolor";
        CLAUDE_CONFIG_DIR = configDir;
      };
      injectedCredentials = {
        GH_TOKEN = {
          secret = readSecret githubSecretName;
          placeholder = "dummy";
          hosts."api.githubcopilot.com" = {
            scheme = "bearer";
          };
        };
        CLAUDE_CODE_OAUTH_TOKEN = {
          secret = readSecret claudeSecretName;
          placeholder = "sk-ant-oat01-dummy";
          hosts."api.anthropic.com" = {
            scheme = "bearer";
          };
        };
      };
      allowedDomains = {
        "anthropic.com" = "*";
        "claude.com" = "*";
        "api.githubcopilot.com/mcp/readonly" = [
          "GET"
          "POST"
        ];
        "githubusercontent.com" = [
          "GET"
          "HEAD"
        ];
      };
    };
  claude-sandboxed = mkClaudeSandbox {
    outName = "claude-sandboxed";
    configDir = defaultAccount.claudeConfigDir;
    claudeSecretName = defaultAccount.claudeSecretName;
    githubSecretName = defaultAccount.githubSecretName;
  };
  claude-sandboxed-personal = mkClaudeSandbox {
    outName = "claude-sandboxed-personal";
    configDir = "$HOME/.claude-personal";
    claudeSecretName = accounts.personal.claudeSecretName;
    githubSecretName = accounts.personal.githubSecretName;
  };
in
{
  home.packages = [
    pkgs-unstable.claude-code
    claude-sandboxed
  ]
  ++ lib.optional isWork claude-sandboxed-personal;
  home.sessionVariables.CLAUDE_CONFIG_DIR = defaultAccount.claudeConfigDir;

  # write the file - don't symlink it, so claude can edit it if needed
  home.activation.claudeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] (
    lib.concatMapStringsSep "\n" (dir: ''
      run install -Dm644 ${./claude/settings.json} "${config.home.homeDirectory}/${dir}/settings.json"
    '') configDirNames
  );
  # readonly, so symlink is fine
  home.file = lib.listToAttrs (
    lib.concatMap (dir: [
      {
        name = "${dir}/CLAUDE.md";
        value.source = ./claude/CLAUDE.md;
      }
      {
        name = "${dir}/output-styles/terse.md";
        value.source = ./claude/output-styles/terse.md;
      }
    ]) configDirNames
  );
  programs.bash.initExtra = ''
    qq() { local msg="$1"; shift; claude-sandboxed --model sonnet "$@" -p "$msg"; }
  '';
}
