{ config, pkgs, lib, username, homeDirectory, dotfilesDir, ... }:

let
  mkSymlink = path: config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/${path}";
  inherit (pkgs.stdenv) isDarwin;
in
{
  home.username = username;
  home.homeDirectory = homeDirectory;

  home.stateVersion = "24.11";

  home.packages = with pkgs; [
    # utilities
    colordiff
    jq
    lesspipe
    nkf
    sourceHighlight
    inetutils
    ripgrep
    tree
    bat
    eza
    duckdb
    btop

    # git
    gh

    # cloud
    awscli2

    # shell
    starship
    zoxide
    carapace
    tmux

    # dev tools
    mise
  ] ++ lib.optionals isDarwin [
    mas
  ] ++ lib.optionals (!isDarwin) [
    emacs31-nox
    sarasa-gothic
    nerd-fonts.symbols-only
    noto-fonts-color-emoji
  ];

  fonts.fontconfig.enable = !isDarwin;

  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      navigate = true;
      line-numbers = true;
      side-by-side = false;
    };
  };

  programs.git = {
    enable = true;
    signing = {
      key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJWSr+IAxFWhQcgJcbQ6mYIZuIL4hjgyvSR9FKflvr5F";
      signByDefault = true;
      format = "ssh";
    } // lib.optionalAttrs isDarwin {
      signer = "/Applications/1Password.app/Contents/MacOS/op-ssh-sign";
    };
    lfs.enable = true;
    settings = {
      user = {
        name = "kuriyosh";
        email = "yosyos0306@gmail.com";
      };
      alias = {
        lg = "log --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit --date=relative";
        co = "checkout";
        c = "commit";
        sw = "switch";
        st = "status -sb";
        b = "branch";
        aicm = "!f() { COMMITMSG=$(claude -p 'Generate ONLY a one-line Git commit message in English, using imperative mood, summarizing what was changed and why, based strictly on the contents of `git diff --cached`. You MUST follow the conventional commit format. Do not add explanation or a body. Output only the commit summary line.'); git commit -m \"$COMMITMSG\" -e; }; f";
      };
      core = {
        quotepath = false;
        # commit message 編集は server/client を使わず、軽量設定 (cli.el) のみで起動する
        editor = "emacs -nw -q -l ~/.emacs.d/cli.el";
        ignorecase = false;
      };
      init.defaultBranch = "main";
      push.default = "current";
      commit.template = "~/.gitmessage";
      rerere.enabled = true;
      rebase = {
        autoSquash = true;
        autoStash = true;
      };
    };
    ignores = [
      ".envrc"
      "venv"
      ".kuriyosh"
      "mise.local.toml"
      ".DS_Store"
      ".clinerules"
      "**/.claude/settings.local.json"
      ".serena"
      ".wtp.yml"
      ".symphony-prompt.md"
      "**/.claude/worktrees/"
    ];
    # 環境ごとの上書き用。git は存在しない include.path を黙って無視するので、
    # ファイルが無いマシンでもそのまま動く
    includes = [{ path = "~/.config/git/local.gitconfig"; }];
  };

  home.file.".gitmessage".source = mkSymlink "git/.gitmessage";
  home.file.".local/share/skk/SKK-JISYO.L".source =
    "${pkgs.skkDictionaries.l}/share/skk/SKK-JISYO.L";

  # ~/.zprofile は Nix 管理外にする。
  # 各種インストーラ (Homebrew / OrbStack / Kiro CLI など) が直接追記するため、
  # store の読み取り専用 symlink にすると書き込みに失敗する。
  # 新しい home-manager は profileExtra が空でも .zprofile を生成するので明示的に無効化する。
  home.file."./.zprofile".enable = false;

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  home.sessionVariables = {
    EDITOR = "emacsclient -nw -a ''";
    CARAPACE_BRIDGES = "zsh,fish,bash,inshellisense";
  };

  home.sessionPath = [
    "${homeDirectory}/.local/bin"
    "${homeDirectory}/.cargo/bin"
    "${homeDirectory}/.cache/lm-studio/bin"
    "${homeDirectory}/.foundry/bin"
  ];

  programs.zsh = {
    enable = true;
    oh-my-zsh = {
      enable = true;
      plugins = [ "git" ];
      theme = "";
    };
    # 新しい home-manager は login シェル用のセッション変数を .zprofile に置き、
    # .zshenv 側は `[[ ! -o login ]]` で除外する。
    # .zprofile を Nix 管理外にしているため、login シェル分を .zshenv で補う。
    envExtra = ''
      if [[ -o login ]]; then
        . "${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh"
      fi
    '';
    initContent = lib.mkMerge [
      (lib.mkBefore ''
        # fpath (must be before compinit)
        fpath=($HOME/.docker/completions $fpath)
      '')
      (lib.optionalString (!isDarwin) ''
        # SSH agent socket を固定パスに張り替える
        # tmux 再接続後も新しいソケットを参照でき、鍵取得の失敗を防ぐ
        if [ -n "$SSH_CONNECTION" ]; then
          if [ -S "$SSH_AUTH_SOCK" ] && [ "$SSH_AUTH_SOCK" != "$HOME/.ssh/ssh_auth_sock" ]; then
            ln -sf "$SSH_AUTH_SOCK" "$HOME/.ssh/ssh_auth_sock"
          fi
          export SSH_AUTH_SOCK="$HOME/.ssh/ssh_auth_sock"
        fi
      '')
      ''
        # completion (after oh-my-zsh to avoid being overwritten)
        zmodload zsh/complist
        zstyle ':completion:*' format $'\e[2;37mCompleting %d\e[m'
        source <(carapace _carapace)
        [ -f ~/.pnpm-completion.zsh ] && source ~/.pnpm-completion.zsh
        zstyle ':completion:*' menu select
        bindkey '^n' menu-complete

        # keybindings
        bindkey -r "^G" # unbind list-expand to free ^G prefix

        # mise
        eval "$(mise activate zsh)"

        # direnv
        eval "$(direnv hook zsh)"

        # starship
        eval "$(starship init zsh)"

        # zoxide
        eval "$(zoxide init --cmd cd zsh)"

        # git worktree を fzf で選んで移動 (Enter) / 削除 (Ctrl-D)
        # 現在いる worktree には * が付く
        wt() {
          local cur out key line dir ans
          cur=$(git rev-parse --show-toplevel 2>/dev/null) || {
            echo "wt: not in a git repository" >&2
            return 1
          }
          out=$(git worktree list | awk -v cur="$cur" -v home="$HOME" '{
            disp = $0; sub("^" home, "~", disp)
            mark = ($1 == cur) ? "*" : " "
            printf "%s\t%s %s\n", $1, mark, disp
          }' | fzf --delimiter '\t' --with-nth 2 \
                --header 'Enter: 移動 / Ctrl-D: 削除' \
                --expect ctrl-d \
                --preview 'git -C {1} status --short --branch; echo; git -C {1} log --oneline --color=always -15' \
                --preview-window 'right,55%') || return
          key=''${out%%$'\n'*}
          line=''${out#*$'\n'}
          dir=''${line%%$'\t'*}
          [ -n "$dir" ] || return
          if [ "$key" = ctrl-d ]; then
            if [ "$dir" = "$cur" ]; then
              echo "wt: 今いる worktree は削除できない" >&2
              return 1
            fi
            printf 'remove %s? [y/N] ' "$dir"
            read -r ans
            [ "$ans" = y ] && git worktree remove "$dir"
          else
            cd "$dir"
          fi
        }

        # Rex のセッション名を、1 つ目のタブの 1 つ目のペインがいる git リポジトリ名 (なければディレクトリ名) にする。
        # init.lua の rex.on はサーバー側で動かないため、各ペインのシェルの chpwd で rename する
        if [[ -n $REX_BLOCK ]] && (( $+commands[rex] )); then
          _rex_autolabel() {
            local state=$HOME/.local/state/rex-autolabel sid label first nblocks f dir common name
            { read -r sid; read -r label; read -r first; read -r nblocks } < <(
              rex session inspect "$REX_BLOCK" --json 2>/dev/null | jq -r '
                def leaf: if .block_id then .block_id else .split.before | leaf end;
                .session_id, .label,
                ([.windows[0].layers[] | select(.kind == "tiled") | .layout | leaf][0]),
                ([.windows[].layers[].layout | .. | objects | .block_id // empty] | length)')
            [[ -n $first && $first != null ]] || return
            f=$state/''${sid#session:}
            if [[ ! -e $f ]]; then
              # 既存セッションの名前は上書きしない。管理するのはこのシェルと同時に作られたセッションだけ
              [[ $1 == init && $nblocks == 1 ]] || return
              mkdir -p $state
              print -r -- "$label" >| $f
            fi
            # 前回付けた名前と違う = 手動で rename された。以後は触らない
            [[ $label == "$(<$f)" ]] || { command rm -f $f; return }
            if [[ $first == $REX_BLOCK ]]; then
              # chpwd の時点では新しい cwd が Rex にまだ報告されていない
              dir=$PWD
            else
              dir=$(rex block call -b "$first" pwd 2>/dev/null | jq -r '.pwd // empty')
              [[ -n $dir ]] || return
              dir=/''${dir#file://*/}
              printf -v dir '%b' "''${dir//\%/\\x}"
            fi
            common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
            if [[ -n $common ]]; then
              # worktree でも元のリポジトリ名にするため、toplevel ではなく common dir から取る
              if [[ $common:t == .git ]]; then name=$common:h:t; else name=''${''${common:t}%.git}; fi
            else
              name=$dir:t
            fi
            [[ -n $name && $name != $label ]] || return
            rex session rename "$sid" "$name" >/dev/null 2>&1 && print -r -- "$name" >| $f
          }
          _rex_autolabel_chpwd() { _rex_autolabel &! }
          autoload -Uz add-zsh-hook
          add-zsh-hook chpwd _rex_autolabel_chpwd
          _rex_autolabel init &!
        fi
      ''
    ];
    shellAliases = {
      e = ''emacsclient -nw -a ""'';
      ekill = ''emacsclient -e "(kill-emacs)"'';
      cr = "cd $(git rev-parse --show-toplevel)";
      o = "open";
      pull = "git pull";
      push = "git push";
      diff = "colordiff";
      ls = "eza --grid --color auto --icons --sort=type";
      ll = "eza -la --icons --group-directories-first --git";
      la = "eza --grid --all --color auto --icons --sort=type";
      lt = "eza --tree --level=2 --icons";
      rgf = "rg --files | rg";
      mise-local = "mise use -p ~/.config/mise/config.local.toml";
      ssh-pass = "ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no";
    } // lib.optionalAttrs isDarwin {
      rm = "trash";
    };
  };

  programs.home-manager.enable = true;
}
