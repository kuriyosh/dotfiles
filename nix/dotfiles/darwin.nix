{ config, lib, pkgs, dotfilesDir, ... }:

let
  mkSymlink = path: config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/${path}";
  herdrActions = lib.mergeAttrsList (map (name: {
    ".config/herdr-app/mods/${name}/main.js".source = mkSymlink "herdr-app/mods/kuriyosh-actions/main.js";
    ".config/herdr-app/mods/${name}/mod.json".source = mkSymlink "herdr-app/mods/kuriyosh-actions/mod.json";
  }) [ "kuriyosh-pane-next" "kuriyosh-pane-prev" "kuriyosh-toggle-changes" "kuriyosh-new-worktree" ]);
  # 標準レイアウトと sheet-side は Herdr の初回起動時に展開されるため、ビルド時には参照できない。
  buildHerdrLayout = pkgs.writeShellScript "build-herdr-layout" ''
    set -euo pipefail
    app="$HOME/.config/herdr-app"
    src="${dotfilesDir}/herdr-app"
    if [[ ! -f "$app/layouts/main.json" || ! -f "$app/mods/sheet-side/main.js" ]]; then
      echo 'Start Herdr once and run home-manager switch again to install kuriyosh-layout.' >&2
      exit 0
    fi
    tmp=$(mktemp -d "$app/.kuriyosh-layout.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    ${lib.getExe pkgs.jq} -ef "$src/layouts/kuriyosh-layout.jq" "$app/layouts/main.json" > "$tmp/kuriyosh-layout.json"
    ${lib.getExe pkgs.esbuild} "$src/mods/kuriyosh-spaces/main.js" \
      --bundle --format=esm --alias:sheet-side="$app/mods/sheet-side" \
      --external:herdr --external:gpui-kit --external:gpui-base --outfile="$tmp/main.js"
    # 同じ内容でも置換すると Herdr が mod を再読み込みし、フォーカスが外れる。
    for dest in "$app/mods/kuriyosh-spaces/main.js" "$app/layouts/kuriyosh-layout.json"; do
      file="$tmp/''${dest##*/}"
      ${pkgs.diffutils}/bin/cmp -s "$file" "$dest" || mv "$file" "$dest"
    done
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
    patches = [
      # macOS の GPUI は Enter の key_char に改行を渡すため、キー名で判定する。
      ../../herdr-app/patches/copy-mode-enter.patch
      ../../herdr-app/patches/copy-mode-scroll.patch
    ];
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
    run ${buildHerdrLayout}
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

  home.file = herdrActions // {
    ".config/ghostty/config".source = mkSymlink "ghostty/config";
    ".config/karabiner".source = mkSymlink "karabiner";
    # herdr-app は設定や mod と同じディレクトリに状態や型定義を書き込むため、ファイル単位で symlink する
    ".config/herdr-app/settings.json".source = mkSymlink "herdr-app/settings.json";
    ".config/herdr-app/keys.json".source = mkSymlink "herdr-app/keys.json";
    ".config/herdr-app/mods/kuriyosh-spaces/mod.json".source = mkSymlink "herdr-app/mods/kuriyosh-spaces/mod.json";
    ".config/herdr-app/mods/copy-mode" = {
      source = herdrCopyMode;
      recursive = true;
    };
    "Library/KeyBindings/DefaultKeyBinding.dict".source = mkSymlink "macOS/DefaultKeyBinding.dict";
    "Library/Application Support/Cursor/User/keybindings.json".source = mkSymlink "cursor/keybindings.json";
    "Library/Application Support/Cursor/User/settings.json".source = mkSymlink "cursor/settings.json";
    "Library/Application Support/Code/User/settings.json".source = mkSymlink "vscode/settings.json";
    "Library/Application Support/Code/User/keybindings.json".source = mkSymlink "vscode/keybindings.json";
    "Library/Keyboard Layouts/kuriyosh.keylayout".source = mkSymlink "macOS/kuriyosh.keylayout";
  };
}
