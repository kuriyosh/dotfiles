{ config, lib, pkgs, dotfilesDir, ... }:

let
  mkSymlink = path: config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/${path}";
  selectHerdrLayout = pkgs.writeShellScript "select-herdr-layout" ''
    set -euo pipefail
    export HERDR_APP_HOME="$HOME/.config/herdr-app"
    jq=${lib.getExe pkgs.jq}

    # 起動中は Herdr がメモリ上の状態を shared.json に書き戻すため、CLI を通す。
    if [[ -S "$HERDR_APP_HOME/herdr-app.sock" ]]; then
      for app in "$HOME/.local/bin/herdr-app" \
                 "$HOME/Applications/Herdr.app/Contents/MacOS/Herdr" \
                 /Applications/Herdr.app/Contents/MacOS/Herdr; do
        [[ -x "$app" ]] && break
      done
      if status=$("$app" status); then
        layout=$("$jq" -er .layout <<< "$status")
        if [[ "$layout" != tui-keymap ]]; then
          # symlink 配置直後はファイル監視が新しい layout をまだ認識していないことがある。
          "$app" do layout.switch --name tui-keymap || {
            sleep 1
            "$app" do layout.switch --name tui-keymap
          }
        fi
        exit 0
      elif [[ $? != 2 ]]; then
        # 終了後に socket だけ残っている場合、status は 2 (no Herdr window) を返す。
        exit 1
      fi
    fi

    shared="$HERDR_APP_HOME/shared.json"
    if [[ -f "$shared" ]] && "$jq" -e '.layout == "tui-keymap"' "$shared" >/dev/null; then
      exit 0
    fi
    tmp=$(mktemp "$shared.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    if [[ -e "$shared" ]]; then
      "$jq" -es '
        if length == 1 and (.[0] | type == "object") then
          .[0] | .layout = "tui-keymap"
        else error("Invalid shared.json") end
      ' "$shared" > "$tmp"
    else
      echo '{"layout":"tui-keymap"}' > "$tmp"
    fi
    mv "$tmp" "$shared"
  '';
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

  home.activation.herdrLayout = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${selectHerdrLayout}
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
    ".config/herdr-app/themes/kanagawa.json".source = mkSymlink "herdr-app/themes/kanagawa.json";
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
