{ config, lib, dotfilesDir, ... }:

let
  mkSymlink = path: config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/${path}";
in
{
  home.file = {
    ".config/home-manager".source = mkSymlink "";
    ".config/starship.toml".source = mkSymlink "starship/starship.toml";
    ".emacs.d/init.el".source = mkSymlink ".emacs.d/init.el";
    ".emacs.d/early-init.el".source = mkSymlink ".emacs.d/early-init.el";
    ".emacs.d/cli.el".source = mkSymlink ".emacs.d/cli.el";
    ".emacs.d/user-lisp".source = mkSymlink ".emacs.d/user-lisp";
    ".config/tmux".source = mkSymlink "tmux";
    # herdr はログ・ソケットを ~/.config/herdr/ に書くため config.toml のみ symlink する
    ".config/herdr/config.toml".source = mkSymlink "herdr/config.toml";
    ".config/mise/config.toml".source = mkSymlink "mise/config.toml";
    # 認証情報やセッションは端末に残し、設定ファイルだけ symlink する
    ".pi/agent/settings.json".source = mkSymlink "pi/settings.json";
    ".pi/agent/keybindings.json".source = mkSymlink "pi/keybindings.json";
    ".terraformrc".source = mkSymlink "terraform/.terraformrc";
  };

  # plugin_cache_dir は terraform 側で自動作成されない。
  # 存在しないと警告だけ出してキャッシュが無効になるため、事前に掘っておく
  home.activation.terraformPluginCache = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${config.home.homeDirectory}/.terraform.d/plugin-cache"
  '';
}
