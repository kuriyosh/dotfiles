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
    jq=${lib.getExe pkgs.jq}
    if [[ ! -f "$app/layouts/main.json" || ! -f "$app/mods/sheet-side/main.js" ]]; then
      echo 'Start Herdr once and run home-manager switch again to install kuriyosh-layout.' >&2
      exit 0
    fi
    tmp=$(mktemp -d "$app/.kuriyosh-layout.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    "$jq" -ef "$src/layouts/kuriyosh-layout.jq" "$app/layouts/main.json" > "$tmp/kuriyosh-layout.json"
    ${lib.getExe pkgs.esbuild} "$src/mods/kuriyosh-spaces/main.js" \
      --bundle --format=esm --alias:sheet-side="$app/mods/sheet-side" \
      --external:herdr --external:gpui-kit --external:gpui-base --outfile="$tmp/main.js"
    # 同じ内容でも置換すると Herdr が mod を再読み込みし、フォーカスが外れる。
    for dest in "$app/mods/kuriyosh-spaces/main.js" "$app/layouts/kuriyosh-layout.json"; do
      file="$tmp/''${dest##*/}"
      ${pkgs.diffutils}/bin/cmp -s "$file" "$dest" || mv "$file" "$dest"
    done

    # 起動中に shared.json を直接編集すると、Herdr が保持する状態で上書きされる。
    if [[ -S "$app/herdr-app.sock" ]]; then
      export PATH="$HOME/.local/bin:$PATH" HERDR_APP_HOME="$app"
      if ! status=$(herdr-app status); then
        echo 'Cannot reach Herdr. Run home-manager switch again after restarting Herdr.' >&2
      elif ! "$jq" -e '.layout == "kuriyosh-layout"' <<< "$status" >/dev/null; then
        # 初回生成時は Herdr が新しいレイアウトを検出するまで待つ必要がある。
        herdr-app do layout.switch --name kuriyosh-layout || {
          sleep 1
          herdr-app do layout.switch --name kuriyosh-layout
        }
      fi
    elif [[ ! -f "$app/shared.json" ]]; then
      echo '{"layout":"kuriyosh-layout"}' > "$app/shared.json"
    elif ! "$jq" -e '.layout == "kuriyosh-layout"' "$app/shared.json" >/dev/null; then
      "$jq" -ce '.layout = "kuriyosh-layout"' "$app/shared.json" > "$tmp/shared.json"
      mv "$tmp/shared.json" "$app/shared.json"
    fi
  '';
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
    ".config/herdr-app/mods/kuriyosh-copy-mode/main.js".source = mkSymlink "herdr-app/mods/kuriyosh-copy-mode/main.js";
    ".config/herdr-app/mods/kuriyosh-copy-mode/mod.json".source = mkSymlink "herdr-app/mods/kuriyosh-copy-mode/mod.json";
    "Library/KeyBindings/DefaultKeyBinding.dict".source = mkSymlink "macOS/DefaultKeyBinding.dict";
    "Library/Application Support/Cursor/User/keybindings.json".source = mkSymlink "cursor/keybindings.json";
    "Library/Application Support/Cursor/User/settings.json".source = mkSymlink "cursor/settings.json";
    "Library/Application Support/Code/User/settings.json".source = mkSymlink "vscode/settings.json";
    "Library/Application Support/Code/User/keybindings.json".source = mkSymlink "vscode/keybindings.json";
    "Library/Keyboard Layouts/kuriyosh.keylayout".source = mkSymlink "macOS/kuriyosh.keylayout";
  };
}
