;;; init.el --- Emacs 31.x  -*- lexical-binding: t; -*-

;; ===============================================================
;; Custom file
;; ===============================================================

(setq custom-file (locate-user-emacs-file "custom.el")) ; custom-set-variables を別ファイルに分離
(load custom-file 'noerror)

;; ===============================================================
;; Japanese settings
;; ===============================================================

;; Japanese 言語環境は記号を全角幅にするため、Ghostty の legacy 桁幅と合わない。
(set-language-environment "UTF-8")
(prefer-coding-system 'utf-8-unix)

;; ===============================================================
;; Package Setting
;; ===============================================================

(require 'package)
(setopt package-archives
        '(("gnu"    . "https://elpa.gnu.org/packages/")
          ("nongnu" . "https://elpa.nongnu.org/nongnu/")
          ("melpa"  . "https://melpa.org/packages/")))
(setopt use-package-always-ensure t)

(defvar my/package-archives-refreshed nil
  "このセッションで `package-refresh-contents' を失敗時に実行済みなら non-nil。")

(define-advice package-install (:around (fn pkg &rest rest) refresh-on-failure)
  "インストール失敗時にアーカイブを再取得して一度だけやり直す。
MELPA は各パッケージの最新ビルドしか残さないため、ローカルの archive-contents が
古いと削除済みの tarball を指して 404 になる。use-package は該当エントリが
キャッシュに存在すれば refresh せずに `package-install' を呼ぶので、ここで補う。"
  (condition-case err
      (apply fn pkg rest)
    (error
     (when my/package-archives-refreshed
       (signal (car err) (cdr err)))
     (setq my/package-archives-refreshed t)
     (package-refresh-contents)
     (apply fn pkg rest))))

;; TODO: 必要かどうか吟味する
;; (use-package exec-path-from-shell ; シェルの PATH を Emacs に引き継ぐ
;;   :if (memq window-system '(mac ns))
;;   :config
;;   (exec-path-from-shell-initialize))

(use-package skk
  :ensure ddskk
  :bind ("C-x C-j" . skk-mode)
  :commands skk-tutorial
  :preface
  ;; MELPA 版は isearch 連携を自分で登録する必要がある。
  ;; DDSKK はフック名に skk が含まれるかを調べるため、名前付き関数を使う。
  (defun my/skk-isearch-setup-maybe ()
    "SKK が有効なバッファで検索用の入力状態を準備する。"
    (when (and (bound-and-true-p skk-mode) skk-isearch-mode-enable)
      (require 'skk-isearch)
      (skk-isearch-mode-setup)))
  (defun my/skk-isearch-cleanup-maybe ()
    "SKK で検索した場合に入力状態を戻す。"
    (when (bound-and-true-p skk-isearch-switch)
      (skk-isearch-mode-cleanup)))
  :hook ((isearch-mode . my/skk-isearch-setup-maybe)
         (isearch-mode-end . my/skk-isearch-cleanup-maybe))
  :init
  (setq default-input-method "japanese-skk"
        skk-large-jisyo (expand-file-name "~/.local/share/skk/SKK-JISYO.L")
        skk-server-host nil
        ;; 共有辞書は EUC-JP のため、個人辞書だけ UTF-8 を指定する。
        skk-jisyo (cons (locate-user-emacs-file "skk-jisyo") 'utf-8-unix)
        skk-backup-jisyo (locate-user-emacs-file "skk-jisyo.bak")
        skk-show-annotation t
        skk-egg-like-newline t
        ;; SKK は self-insert-command を通らず、smartparens が動かない。
        skk-auto-insert-paren t)
  :config
  (require 'context-skk))

;; ===============================================================
;; Global Setting
;; ===============================================================

(use-package emacs
  :ensure nil
  :bind (("M-d"   . delete-word-at-point)     ; カーソル上の単語を削除 (キルリングに入れない)
         ("M-g"   . goto-line)                ; 指定行へジャンプ
         ("C-h"   . delete-backward-char)     ; Backspace として使用
         ("C-:"   . toggle-truncate-lines)    ; 行の折り返し切替
         ("<f1>"  . read-only-mode)           ; 読み取り専用モード切替
         ("C-a"   . move-beginning-alt)       ; インデント考慮の行頭移動
         ("C-z"   . undo-only)                ; 元に戻す
         ("C-/"   . undo-redo)                ; やり直し
         ("C-q C-q" . quoted-insert)          ; 制御文字の直接入力
         ("C-q f"   . project-find-file)      ; プロジェクト横断ファイル名検索
         :map minibuffer-local-completion-map
         ("C-w" . backward-kill-word))        ; ミニバッファで前方単語削除
  :bind* (("M-h" . backward-delete-word))     ; 前方の単語を削除 (キルリングに入れない, 全モード優先)
  :init
  (make-directory (locate-user-emacs-file "backup/") t)      ; バックアップ用ディレクトリを作成

  (setq default-directory "~/")
  (setq-default indent-tabs-mode nil ; タブをスペースに置き換え
                tab-width 2)         ; タブ幅は2スペース

  (setopt inhibit-startup-message t                    ; 起動メッセージを非表示
          use-short-answers t                          ; yes/no を y/n で回答可能に
          ring-bell-function 'ignore                   ; ビープ音を無効化
          truncate-partial-width-windows nil            ; 分割ウィンドウで行を折り返す
          frame-resize-pixelwise t                     ; フレームサイズをピクセル単位で調整可能に
          delete-by-moving-to-trash t                  ; 削除時にゴミ箱へ移動
          trash-directory "~/.Trash"                   ; ゴミ箱のパス
          create-lockfiles nil                         ; ロックファイルを生成しない
          auto-save-list-file-prefix nil               ; 自動保存リストファイルを生成しない
          backup-directory-alist                       ; バックアップファイルの保存先
          `(("." . ,(locate-user-emacs-file "backup/")))
          auto-save-file-name-transforms              ; オートセーブファイルの保存先
          `((".*" ,(locate-user-emacs-file "backup/") t))
          recentf-auto-cleanup 60                     ; recentf を60秒ごとにクリーンアップ
          recentf-max-saved-items 2000                ; 最近開いたファイルの最大記録数
          recentf-exclude '(".recentf"                ; recentf から除外するパターン
                            "COMMIT_EDITMSG"
                            "/.?TAGS"
                            "^/sudo:"
                            ".emacs.d/games/.*-scores"
                            "output-html/.*")
          tab-always-indent 'complete                 ; TABでまずインデント、次に補完
          completion-auto-help 'always                ; 補完候補を常に表示
          global-auto-revert-non-file-buffers t       ; Dired等の非ファイルバッファも自動更新
          split-width-threshold nil                   ; ウィンドウ分割を常に横割り (上下) にする
          recentf-autosave-interval 30                ; recentf を30秒ごとに自動保存
          recentf-show-messages nil                   ; recentf の保存メッセージを抑制
          kill-region-dwim 'emacs-word                ; 選択範囲がなければ C-w で前の単語を削除
          quit-window-kill-buffer t                   ; quit-window でバッファを常に kill
          switch-to-prev-buffer-skip-regexp           ; next/previous-buffer で飛ばすバッファ
          (rx bos (or "*Messages*" "*Help*" "*Shell Command Output*") eos))

  :config
  (blink-cursor-mode -1)            ; カーソルの点滅を止める
  (menu-bar-mode -1)                ; メニューバーを非表示
  (tool-bar-mode -1)                ; ツールバーを非表示

  (delete-selection-mode 1)         ; 選択範囲を上書き入力可能に
  (recentf-mode 1)                  ; 最近開いたファイルの記録を有効化
  (savehist-mode 1)                 ; ミニバッファの履歴を保存
  (global-auto-revert-mode 1)       ; 外部変更を自動で反映
  (winner-mode 1)                   ; ウィンドウレイアウトの undo/redo
  (repeat-mode 1)                   ; リピートキーで prefix 省略可能に
  (editorconfig-mode 1)             ; .editorconfig を自動適用
  (which-key-mode 1)                ; プレフィックスキーの続き候補を表示

  (show-paren-mode -1)                   ; smartparens 側でハイライトするため無効化
  (global-display-line-numbers-mode 1)   ; 全モードで行番号表示
  (global-visual-wrap-prefix-mode 1)     ; 折り返し行をインデント揃えで表示 (Emacs 30+)

  ;; scratch バッファーは削除させない
  (with-current-buffer "*scratch*"
    (emacs-lock-mode 'kill))

  ;; スクリプトファイルに実行権限を与えて保存
  (add-hook 'after-save-hook
            #'executable-make-buffer-file-executable-if-script-p)

  ;; recentf-show-messages は cleanup のメッセージには効かない
  (advice-add 'recentf-cleanup :around
              (lambda (fn &rest args) (let ((inhibit-message t)) (apply fn args))))

  ;; Shift+Space を Space と等価にする (どのモードでも素の SPC と同じ振る舞い)
  ;; - 端末: kitty keyboard protocol のシーケンスを space にデコード
  ;; - 全環境: key-translation-map で S-SPC を SPC に翻訳しモード上書きを回避
  (unless (display-graphic-p)
    (define-key input-decode-map "\e[32;2u" [?\s]))
  (define-key key-translation-map [S-space] [?\s])

  (unbind-key "C-t")   ; tmux プレフィックスと競合しないように解放
  (unbind-key "C-q")   ; プレフィックスとして解放
  (bind-key "M-n" (lambda () (interactive) (forward-line 5)))   ; 5行下へ移動
  (bind-key "M-p" (lambda () (interactive) (forward-line -5)))) ; 5行上へ移動

;; ===============================================================
;; macOS specific
;; ===============================================================

(when (eq system-type 'darwin)
  (setq dired-use-ls-dired nil)            ; macOS の ls は --dired 非対応
  (when (display-graphic-p)
    (add-to-list 'default-frame-alist '(ns-transparent-titlebar . t)) ; タイトルバーを透過
    (add-to-list 'default-frame-alist '(ns-appearance . dark))))      ; ダークモード外観

;; terminal Emacs 用のクリップボード連携 (GUI は標準で統合済み)
;; macOS: xclip (pbcopy/pbpaste を自動検出)
(use-package xclip
  :if (and (not (display-graphic-p)) (eq system-type 'darwin))
  :config
  (xclip-mode 1))

;; SSH 接続先: OSC 52 で接続元ホストのクリップボードへコピー
(use-package clipetty
  :unless (or (display-graphic-p) (eq system-type 'darwin))
  :hook (after-init . global-clipetty-mode))

;; ===============================================================
;; Appearance settings
;; ===============================================================

(defun my/setup-japanese-fonts (frame)
  "FRAME にインストール済みの日本語・アイコン・絵文字フォントを設定する。"
  ;; 端末の描画は端末アプリが行うため、Emacs のフォント設定は GUI に限る。
  (when (display-graphic-p frame)
    (with-selected-frame frame
      (when-let* ((font (font-spec :family "Sarasa Term J"))
                  (_ (find-font font frame)))
        (set-face-attribute 'default frame :family "Sarasa Term J")
        (dolist (script '(han kana cjk-misc))
          (set-fontset-font nil script font frame))
        (set-fontset-font nil '(#x2000 . #x2bff) font frame))
      (when-let* ((font (font-spec :family "Symbols Nerd Font Mono"))
                  (_ (find-font font frame)))
        (dolist (range '((#xe000 . #xf8ff) (#xf0000 . #xffffd)))
          (set-fontset-font nil range font frame)))
      (when-let* ((family (if (eq system-type 'darwin)
                             "Apple Color Emoji"
                           "Noto Color Emoji"))
                  (font (font-spec :family family))
                  (_ (find-font font frame)))
        (set-fontset-font nil 'emoji font frame 'prepend)))))

(my/setup-japanese-fonts (selected-frame))
(add-hook 'after-make-frame-functions #'my/setup-japanese-fonts)

;; CUI 利用時に端末の左右端からパディングを取る (GUI はフリンジで余白があるため不要)
(use-package emacs
  :ensure nil
  :if (not (display-graphic-p))
  :init
  (defun my/apply-window-margins (&optional _)
    "全ウィンドウに右マージンを設定し、端末右端からパディングを取る。"
    (dolist (win (window-list))
      (set-window-margins win (car (window-margins win)) 1))) ; 左は diff-hl に任せ、右1
  :hook
  (window-configuration-change . my/apply-window-margins))

(use-package nerd-icons) ; Nerd Fonts アイコン表示

(use-package nerd-icons-dired ; Dired にアイコン表示
  :hook (dired-mode . nerd-icons-dired-mode))

(use-package nerd-icons-completion ; Vertico/Marginalia にアイコン表示
  :after marginalia
  :config
  (nerd-icons-completion-mode 1)
  (add-hook 'marginalia-mode-hook #'nerd-icons-completion-marginalia-setup))

(use-package nerd-icons-corfu ; Corfu 補完候補にアイコン表示
  :after corfu
  :config
  (add-to-list 'corfu-margin-formatters #'nerd-icons-corfu-formatter))

(use-package doom-modeline ; doom-modeline は nerd-icons を自動利用
  :init (doom-modeline-mode 1)
  :custom
  (doom-modeline-height 18)
  (doom-modeline-bar-width 3)
  (doom-modeline-minor-modes nil)
  (doom-modeline-enable-word-count nil)
  ;; file-name 以外では、狭いウィンドウでパスがファイル名だけに置き換わる。
  (doom-modeline-buffer-file-name-style 'file-name)
  :config
  (defun my/doom-modeline-file-path (name)
    (if-let* ((file (buffer-file-name (buffer-base-buffer))))
        (let* ((project (project-current nil (file-name-directory file)))
               (path (if project
                         (file-relative-name file (project-root project))
                       (expand-file-name file)))
               (directory (file-name-directory path)))
          (add-text-properties 0 (length path) (text-properties-at 0 name) path)
          (when directory
            (put-text-property 0 (length directory)
                               'face 'doom-modeline-buffer-path path))
          path)
      name))
  (advice-add 'doom-modeline-buffer-file-name :filter-return
              #'my/doom-modeline-file-path))

(use-package doom-themes
  :custom
  ;; Global settings (defaults)
  (doom-themes-enable-bold t)   ; if nil, bold is universally disabled
  (doom-themes-enable-italic t) ; if nil, italics is universally disabled
  :config
  (load-theme 'doom-one t)

  ;; 全行番号を見やすい色にし、カレント行だけ強調
  (let ((bright-fg (face-foreground 'line-number-current-line nil t)))
    (set-face-attribute 'line-number nil :foreground bright-fg)
    (set-face-attribute 'line-number-current-line nil :foreground "#da8548"))  ; オレンジ

  ;; ターミナルの背景色をそのまま使う
  (unless (display-graphic-p)
    (set-face-background 'default "unspecified-bg")))

;; ===============================================================
;; Various Package Setting
;; ===============================================================

(use-package open-junk-file ; 日付付きの一時ファイルを素早く作成
  :bind ("C-x j" . open-junk-file)
  :custom
  (open-junk-file-format "~/junk/%Y-%m-%d-%H%M%S."))

(use-package logview ; ログファイルの閲覧用モード
  :mode ("\\.log\\'" . logview-mode))

(use-package multiple-cursors ; 複数カーソル編集
  :bind (("C-S-c"   . mc/edit-lines)                ; 選択行に一括カーソル
         ("C->"     . mc/mark-next-like-this-symbol) ; 次の同一シンボルをマーク
         ("C-<"     . mc/mark-previous-like-this-symbol) ; 前の同一シンボルをマーク
         ("C-c C-<" . mc/mark-all-like-this)))       ; 全ての同一シンボルをマーク

;; smartparens — カスタムペア (「」/【】/'') が必要なので維持
(use-package smartparens ; 括弧の自動補完・操作
  :config
  (require 'smartparens-config)
  (sp-pair "「" "」") ; 日本語かぎ括弧
  (sp-pair "【" "】") ; 日本語すみ付き括弧
  (sp-pair "『" "』")
  (sp-pair "（" "）")
  (sp-pair "'" "'")   ; シングルクォート
  (sp-local-pair 'org-mode "$" "$") ; Org mode で数式用
  (show-smartparens-global-mode)   ; 対応する括弧をハイライト
  (smartparens-global-mode))       ; 全バッファで有効化

(use-package treemacs ; ファイルツリー (C-o でトグル表示)
  :bind* (("C-o" . my/treemacs-toggle)) ; 全モードで優先
  :custom
  (treemacs-position 'right)
  (treemacs-width 35)
  :config
  (treemacs-project-follow-mode 1) ; カレントプロジェクトに自動追従
  (defun my/treemacs-toggle ()
    "Treemacs にフォーカス中なら閉じ、表示中なら移動、非表示なら表示する。"
    (interactive)
    (if-let* ((w (treemacs-get-local-window)))
        (if (eq (selected-window) w)
            (delete-window w)
          (select-window w))
      (treemacs-select-window))))

(use-package treemacs-nerd-icons ; treemacs に nerd-icons アイコンを表示
  :after treemacs
  :config
  (treemacs-load-theme "nerd-icons"))

(use-package avy ; 画面内の任意の位置にジャンプ
  :bind* ("C-j" . avy-goto-word-1)
  :bind ("M-l" . avy-goto-line)
  :custom
  (avy-keys '(?a ?s ?d ?f ?g ?h ?j ?k ?l
                 ?w ?e ?r ?u ?i ?o
                 ?x ?c ?v ?n ?m)))

(use-package undo-fu-session ; ファイルを閉じても undo 履歴を保持
  :init
  (undo-fu-session-global-mode 1))


(use-package goto-chg ; 最後の変更箇所にジャンプ
  :bind (("C-," . goto-last-change)))

;; ===============================================================
;; Completion: Vertico + Orderless + Marginalia + Consult + Embark
;; ===============================================================

(use-package vertico ; ミニバッファの縦リスト補完 UI
  :init
  (vertico-mode 1))

(use-package orderless ; スペース区切りの順不同マッチング
  :custom
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  (completion-category-overrides
   '((file (styles basic partial-completion))))) ; ファイルパスは部分一致も許可

(use-package marginalia ; 補完候補に注釈を付与 (キーバインド、ファイルサイズ等)
  :init
  (marginalia-mode 1))

(use-package consult ; 高機能な検索・移動コマンド集
  :bind (("C-s"   . consult-line)       ; バッファ内インクリメンタル検索
         ("C-x b" . consult-project-buffer) ; プロジェクト内バッファ切り替え
         ("M-y"   . consult-yank-pop)   ; kill-ring からヤンク
         ("C-q s" . consult-ripgrep))   ; プロジェクト横断テキスト検索
  :config
  (defvar my/consult-source-always-buffers
    `(:name     "Always"
                :narrow   ?a
                :category buffer
                :face     consult-buffer
                :history  buffer-name-history
                :state    ,#'consult--buffer-state
                :items    ,(lambda ()
                             (seq-filter #'get-buffer '("*scratch*" "*Messages*"))))
    "consult-project-buffer に常時混ぜる固定バッファ群")
  (add-to-list 'consult-project-buffer-sources
               'my/consult-source-always-buffers))

(use-package embark ; 補完候補に対するアクションメニュー
  :bind (("C-." . embark-act))
  ;; MEMO: embark の操作に慣れたらいくつか外す
  ;; :custom
  ;; (embark-confirm-act-all nil) ; act-all 実行時の確認を省略
  )

(use-package embark-consult ; Embark と Consult の連携
  :after (embark consult))

;; ===============================================================
;; In-buffer completion: Corfu + Cape + Tempel
;; ===============================================================

(use-package corfu ; バッファ内補完のポップアップ UI
  :demand t
  :custom
  (corfu-auto t)           ; 入力中に自動で補完候補を表示
  (corfu-auto-delay 0.2)   ; 表示までの遅延 (秒)
  (corfu-auto-prefix 2)    ; 2文字入力で補完開始
  :config
  (global-corfu-mode 1))

(use-package cape ; 補完ソースの拡張 (ファイルパス、dabbrev 等)
  :init
  (add-to-list 'completion-at-point-functions #'cape-file)    ; ファイルパス補完
  (add-to-list 'completion-at-point-functions #'cape-dabbrev)) ; バッファ内の単語補完

(use-package tempel ; 軽量テンプレート/スニペット展開
  :bind ("M-+" . tempel-complete)
  :init
  (add-to-list 'completion-at-point-functions #'tempel-complete))

;; ===============================================================
;; Programming: Eglot + tree-sitter
;; ===============================================================

(use-package treesit ; tree-sitter grammar の管理・モード切り替え
  :ensure nil
  :custom
  (treesit-enabled-modes t)              ; 組み込みの ts-mode をすべて有効化
  (treesit-auto-install-grammar 'always) ; 組み込み ts-mode の起動時に grammar を自動インストール
  :config
  ;; 組み込み ts-mode は Emacs 31 から commit 固定のレシピを自分で登録する。
  ;; ここではレシピを登録しないサードパーティのモード分だけ足す。
  ;; これらは treesit-ensure-installed を呼ばないため、起動時にインストールする
  (dolist (recipe
           '((prisma "https://github.com/victorhqc/tree-sitter-prisma")
             (vue    "https://github.com/tree-sitter-grammars/tree-sitter-vue")
             (nix    "https://github.com/nix-community/tree-sitter-nix")
             ;; v0.25 以降は "end" が匿名ノードから外れ、scala-ts-mode の font-lock query が
             ;; treesit-query-error になるためタグ固定
             (scala  "https://github.com/tree-sitter/tree-sitter-scala" "v0.24.1")))
    (add-to-list 'treesit-language-source-alist recipe)
    (unless (treesit-language-available-p (car recipe))
      (treesit-install-language-grammar (car recipe))))
  ;; .env / .env.* (.env.local, .env.production など) は bash-ts-mode で開く
  (add-to-list 'auto-mode-alist '("\\.env\\(\\..*\\)?\\'" . bash-ts-mode))
  (add-to-list 'auto-mode-alist '("\\.importlinter\\'" . conf-mode)))

(use-package prisma-ts-mode ; Prisma schema ファイルのメジャーモード
  :mode "\\.prisma\\'")

(use-package vue-ts-mode ; Vue SFC のメジャーモード (tree-sitter ベース)
  :vc (:url "https://github.com/8uff3r/vue-ts-mode" :branch "main")
  :mode "\\.vue\\'")

(use-package markdown-mode ; Markdown ファイルのメジャーモード
  :mode ("\\.md\\'" . gfm-mode)
  :custom
  (markdown-header-scaling nil)
  :hook
  (markdown-mode . my/markdown-flatten-heading-heights)
  :preface
  (defun my/markdown-flatten-heading-heights ()
    "見出し行の高さを default face に揃え、範囲選択時の行ズレを抑える。"
    (let ((h (face-attribute 'default :height nil 'default)))
      (dolist (face '(markdown-header-face-1
                      markdown-header-face-2
                      markdown-header-face-3
                      markdown-header-face-4
                      markdown-header-face-5
                      markdown-header-face-6))
        (face-remap-add-relative face :height h)))))

(use-package solidity-mode ; Solidity のメジャーモード
  :mode "\\.sol\\'"
  :bind (:map solidity-mode-map
              ("TAB" . indent-for-tab-command)))

(use-package terraform-mode
  :hook (terraform-mode . terraform-format-on-save-mode))

(use-package nix-ts-mode ; Nix のメジャーモード (tree-sitter ベース)
  :mode "\\.nix\\'")

(use-package scala-ts-mode ; Scala のメジャーモード (tree-sitter ベース)
  ;; Canton のブートストラップスクリプト (.canton) は Scala
  :mode ("\\.canton\\'" . scala-ts-mode))

(use-package haskell-mode ; 自作 daml-mode の派生元 (Daml は Haskell 方言)
  :defer t)

(use-package daml-mode ; Daml のメジャーモード (user-lisp/daml-mode.el)
  :ensure nil
  :mode "\\.daml\\'")

(use-package hideshow ; コードブロックの折りたたみ (非 tree-sitter モード用)
  :ensure nil
  :hook (prog-mode . hs-minor-mode))

(use-package treesit-fold ; tree-sitter ベースのコード折りたたみ
  :hook (prog-mode . treesit-fold-mode)
  :config
  ;; tsx-ts-mode に JSX ノードの折りたたみルールを追加
  (let ((entry (assq 'tsx-ts-mode treesit-fold-range-alist)))
    (when entry
      (setcdr entry (append (cdr entry)
                            '((jsx_element     . treesit-fold-range-seq)
                              (jsx_expression  . treesit-fold-range-seq)))))))

(defun toggle-fold--treesit-p ()
  "現在のバッファで treesit-fold が使えるなら非 nil。"
  (and (bound-and-true-p treesit-fold-mode)
       (treesit-node-at (point))))

(defun toggle-fold ()
  "tree-sitter モードなら treesit-fold、それ以外なら hideshow で折りたたみを切り替える。"
  (interactive)
  (if (toggle-fold--treesit-p)
      (treesit-fold-toggle)
    (hs-toggle-hiding)))
;; C-; は端末 (herdr) が修飾を落として素の ; を送るため届かない。
;; ASCII 制御文字で表せる C-q プレフィックスに載せる。
(keymap-global-set "C-q ;" #'toggle-fold)

(defvar-local toggle-fold-all--folded nil
  "非 nil ならバッファ全体が折りたたまれている。")

(defun toggle-fold-all ()
  "バッファ全体の折りたたみを切り替える。
`toggle-fold' と同じく tree-sitter モードなら treesit-fold、
それ以外なら hideshow を使う。"
  (interactive)
  (if toggle-fold-all--folded
      (if (toggle-fold--treesit-p) (treesit-fold-open-all) (hs-show-all))
    (if (toggle-fold--treesit-p) (treesit-fold-close-all) (hs-hide-all)))
  (setq toggle-fold-all--folded (not toggle-fold-all--folded)))
(keymap-global-set "C-q :" #'toggle-fold-all)

(use-package apheleia ; 保存時に非同期フォーマッタを実行
  :init (apheleia-global-mode +1))

(use-package flymake
  :ensure nil
  :config
  (custom-set-faces
   '(flymake-error ((t (:background "#5f2020" :underline nil))))))

(use-package eglot ; LSP クライアント (補完・定義ジャンプ・診断等)
  :ensure nil
  :hook ((python-ts-mode     . eglot-ensure)
         (go-ts-mode         . eglot-ensure)
         (rust-ts-mode       . eglot-ensure)
         (typescript-ts-mode . eglot-ensure)
         (tsx-ts-mode        . eglot-ensure)
         (terraform-mode     . eglot-ensure)
         (dockerfile-ts-mode . eglot-ensure)
         (vue-ts-mode        . eglot-ensure)
         (daml-mode          . eglot-ensure)
         (solidity-mode      . eglot-ensure)
         (eglot-managed-mode . my/solidity-completion-setup))
  :config
  (defun my/solidity-completion-setup ()
    (when (and (eglot-managed-p) (derived-mode-p 'solidity-mode))
      ;; LSP が候補を返さない未完成の import でも相対パスを補完する。
      (add-hook 'completion-at-point-functions #'cape-file nil t)))
  ;; typescript-language-server looks for the workspace TypeScript only by
  ;; walking *up* from rootUri, so a git-root project misses node_modules in
  ;; subdirectories and silently falls back to the bundled TypeScript.
  ;; Use the pnpm workspace root (or nearest package.json) as the LSP root only
  ;; while eglot is resolving it, so other project commands keep the git root.
  ;; Returning a `vc' project keeps `project-files' on git ls-files, which
  ;; keeps node_modules out of eglot's file watching.
  (defun my/project-find-js-root (dir)
    (when (and eglot-lsp-context
               (derived-mode-p 'js-base-mode 'typescript-ts-base-mode))
      (when-let* ((root (or (locate-dominating-file dir "pnpm-workspace.yaml")
                            (locate-dominating-file dir "package.json"))))
        (setq root (expand-file-name root))
        (list 'vc (vc-responsible-backend root t) root))))
  (add-hook 'project-find-functions #'my/project-find-js-root)
  ;; TypeScript 7 では tsserver.js がなくなり、tsc 自体が LSP を提供する。
  (defun my/eglot-typescript-server (_interactive project)
    (let* ((dir (expand-file-name "node_modules/typescript/" (project-root project)))
           (tsc (expand-file-name "bin/tsc" dir)))
      (if (and (file-executable-p tsc)
               (not (file-exists-p (expand-file-name "lib/tsserver.js" dir))))
          (list (file-local-name tsc) "--lsp" "--stdio")
        '("typescript-language-server" "--stdio"))))
  (add-to-list 'eglot-server-programs
               '(((js-mode :language-id "javascript")
                  (js-ts-mode :language-id "javascript")
                  (tsx-ts-mode :language-id "typescriptreact")
                  (typescript-ts-mode :language-id "typescript")
                  (typescript-mode :language-id "typescript"))
                 . my/eglot-typescript-server))
  (add-to-list 'eglot-server-programs
               '((rust-ts-mode rust-mode) "mise" "exec" "--" "rust-analyzer"))
  (add-to-list 'eglot-server-programs
               '(solidity-mode "nomicfoundation-solidity-language-server" "--stdio")))

;; ===============================================================
;; Git
;; ===============================================================

(use-package magit ; Git の操作を Emacs 内で完結させる
  :bind ("C-x g" . magit-status)
  :defer 2 ; 起動 2 秒後のアイドル時に先読みし、初回 C-x g のロード待ちをなくす
  :custom
  ;; /usr/bin/git は Command Line Tools へのシムで 1 呼び出しごとに遅い。
  ;; Nix の git があればフルパスで直接使う
  (magit-git-executable
   (let ((nix-git (expand-file-name "~/.nix-profile/bin/git")))
     (if (file-executable-p nix-git) nix-git "git")))
  ;; magit-status 時に未保存バッファの保存確認をしない
  (magit-save-repository-buffers nil)
  :config
  (bind-key "C-h" 'transient-help transient-map)) ; transient 内では C-h をヘルプに戻す

(use-package diff-hl ; 変更行をフリンジにカラー表示
  :hook
  ((magit-pre-refresh  . diff-hl-magit-pre-refresh)   ; magit 操作前に更新
   (magit-post-refresh . diff-hl-magit-post-refresh)) ; magit 操作後に更新
  :init
  (global-diff-hl-mode)
  (diff-hl-flydiff-mode)
  (diff-hl-margin-mode))

;; ===============================================================
;; Original Functions
;; ===============================================================

(defun my/copy-relative-filename-with-line ()
  "Copy the buffer's project-relative path to the kill ring.
When a region is active, append #L<start>-L<end> line range."
  (interactive)
  (let* ((filename (if (equal major-mode 'dired-mode)
                       default-directory
                     (buffer-file-name)))
         (root (when filename
                 (if-let* ((proj (project-current)))
                     (project-root proj)
                   (file-name-directory filename))))
         (relpath (when filename
                    (file-relative-name filename root)))
         (result (when relpath
                   (if (use-region-p)
                       (format "%s#L%d-L%d" relpath
                               (line-number-at-pos (region-beginning))
                               (line-number-at-pos (region-end)))
                     relpath))))
    (when result
      (kill-new result)
      (message result))))

(defun count-string-matches (regexp string)
  (with-temp-buffer
    (insert string)
    (count-matches regexp (point-min) (point-max))))

(defun seq (format-string from to)
  "Insert sequences with FORMAT-STRING.
FORMAT-STRING is like `format', but it can have multiple %-sequences."
  (interactive
   (list (read-string "Input sequence Format: ")
         (read-number "From: " 1)
         (read-number "To: ")))
  (save-excursion
    (cl-loop for i from from to to do
             (insert (apply #'format format-string
                            (make-list (count-string-matches "%[^%]" format-string) i))
                     "\n")))
  (end-of-line))

(defun delete-word-at-point ()
  "単語上にカーソルがある時、その単語を削除する (キルリングに入れない)."
  (interactive)
  (let ((char (char-to-string (char-after (point)))))
    (cond
     ((string= " " char) (delete-horizontal-space))
     ((string-match "[\\t\\n -@\\[-`{-~]" char)
      (let ((beg (point)))
        (forward-word 1)
        (delete-region beg (point))))
     (t
      (forward-char)
      (backward-word)
      (let ((beg (point)))
        (forward-word 1)
        (delete-region beg (point)))))))

(defun backward-delete-word (arg)
  "後方の単語を削除する (キルリングに入れない)."
  (interactive "p")
  (let ((kill-ring kill-ring)
        (kill-ring-yank-pointer kill-ring-yank-pointer)
        (interprogram-cut-function nil))
    (backward-kill-word arg)))

(defun finder-current-dir-open ()
  "カレントバッファを Finder で開く."
  (interactive)
  (shell-command "open ."))

(defun move-beginning-alt ()
  "`C-a' でインデント加味して行頭に移動."
  (interactive)
  (if (bolp)
      (back-to-indentation)
    (beginning-of-line)))

;;; init.el ends here
