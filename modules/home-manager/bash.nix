{ lib, pkgs, ... }:

{
  programs.bash = {
    enable = true;
    enableCompletion = true;
    historyControl = [
      "ignorespace"
      "erasedups"
    ];
    historyFileSize = 10000;
    historySize = 10000;
    shellAliases = {
      ls = "eza";
      reload = ''exec "$SHELL"'';
    };
    # homeManager.sessionVariables aren't persisted after re-login
    sessionVariables = {
      EDITOR = "nvim";
      PROMPT_COMMAND = "history -a;history -c;history -r";
    };
    shellOptions = [
      "histappend"
      "checkwinsize"
    ];
    profileExtra = "source ~/.bashrc";
  }
  // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
    initExtra = ''
      eval "$(/opt/homebrew/bin/brew shellenv)" 
      	''; # Add homebrew to path
  };

}
