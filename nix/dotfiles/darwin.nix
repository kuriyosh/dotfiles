{ config, lib, pkgs, dotfilesDir, ... }:

let
  mkSymlink = path: config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/${path}";
  herdrCopyModeSrc = pkgs.fetchFromGitHub {
    owner = "willfish";
    repo = "herdr-copy-mode";
    rev = "3cacfbcd6743041420ea574b20de156edfd5747b";
    hash = "sha256-00fhElKIPos3lgS2s/Izce6DQmiQxD3WdJSAHboNTVo=";
  };
  herdrCopyMode = pkgs.stdenvNoCC.mkDerivation {
    name = "herdr-copy-mode";
    src = "${herdrCopyModeSrc}/mods/copy-mode";
    # macOS の GPUI は Enter の key_char に改行を渡すため、キー名で判定する。
    patches = [ ../../herdr-app/patches/copy-mode-enter.patch ];
    nativeBuildInputs = [ pkgs.esbuild ];
    # Herdr は相対 import の symlink が mod 外の Nix store を指すと読み込みを拒否する。
    installPhase = ''
      mkdir -p "$out"
      cp mod.json "$out/"
      esbuild main.js --bundle --format=esm --external:herdr --external:gpui-kit --outfile="$out/main.js"
    '';
  };
in
{
  home.activation.homebrew = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    # Install Homebrew if not present
    if [ ! -x /opt/homebrew/bin/brew ] && [ ! -x /usr/local/bin/brew ]; then
      run /bin/bash -c "NONINTERACTIVE=1 $(/usr/bin/curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    fi
  '';

  home.activation.macosDefaults = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    # Dock: auto-hide
    run /usr/bin/defaults write com.apple.dock autohide -bool true
    # Disable click desktop to show Desktop
    run /usr/bin/defaults write com.apple.WindowManager EnableStandardClickToShowDesktop -bool false
    # Reduce menu bar item spacing
    run /usr/bin/defaults -currentHost write -globalDomain NSStatusItemSelectionPadding -int 6
    run /usr/bin/defaults -currentHost write -globalDomain NSStatusItemSpacing -int 6
    # Disable hot corner (bottom-right)
    run /usr/bin/defaults write com.apple.dock wvous-br-corner -int 0
  '';

  home.file = {
    ".config/ghostty/config".source = mkSymlink "ghostty/config";
    ".config/karabiner".source = mkSymlink "karabiner";
    # herdr-app は設定や mod と同じディレクトリに状態や型定義を書き込むため、ファイル単位で symlink する
    ".config/herdr-app/settings.json".source = mkSymlink "herdr-app/settings.json";
    ".config/herdr-app/keys.json".source = mkSymlink "herdr-app/keys.json";
    ".config/herdr-app/layouts/tui-keymap.json".source = mkSymlink "herdr-app/layouts/tui-keymap.json";
    ".config/herdr-app/mods/copy-mode" = {
      source = herdrCopyMode;
      recursive = true;
    };
    ".config/herdr-app/mods/tui-keymap-agents/main.js".source = mkSymlink "herdr-app/mods/tui-keymap-agents/main.js";
    ".config/herdr-app/mods/tui-keymap-agents/mod.json".source = mkSymlink "herdr-app/mods/tui-keymap-agents/mod.json";
    ".config/herdr-app/mods/tui-keymap-picker/main.js".source = mkSymlink "herdr-app/mods/tui-keymap-picker/main.js";
    ".config/herdr-app/mods/tui-keymap-picker/mod.json".source = mkSymlink "herdr-app/mods/tui-keymap-picker/mod.json";
    ".config/herdr-app/mods/tui-keymap-spaces/main.js".source = mkSymlink "herdr-app/mods/tui-keymap-spaces/main.js";
    ".config/herdr-app/mods/tui-keymap-spaces/mod.json".source = mkSymlink "herdr-app/mods/tui-keymap-spaces/mod.json";
    "Library/KeyBindings/DefaultKeyBinding.dict".source = mkSymlink "macOS/DefaultKeyBinding.dict";
    "Library/Application Support/Cursor/User/keybindings.json".source = mkSymlink "cursor/keybindings.json";
    "Library/Application Support/Cursor/User/settings.json".source = mkSymlink "cursor/settings.json";
    "Library/Application Support/Code/User/settings.json".source = mkSymlink "vscode/settings.json";
    "Library/Application Support/Code/User/keybindings.json".source = mkSymlink "vscode/keybindings.json";
    "Library/Keyboard Layouts/kuriyosh.keylayout".source = mkSymlink "macOS/kuriyosh.keylayout";
  };
}
