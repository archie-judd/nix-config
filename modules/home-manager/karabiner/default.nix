{ config, ... }: {
  # see: https://karabiner-elements.pqrs.org/docs/manual/misc/configuration-file-path/#about-symbolic-link
  home.file.".config/karabiner".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/workspaces/nix-config/modules/home-manager/karabiner/karabiner";
}
