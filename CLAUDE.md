# CLAUDE.md

## このリポジトリについて

mise（`mise bootstrap`）によるdotfiles管理。環境ごとに揃える範囲を分けて宣言する。

| 環境                | 揃えるもの                                           | 読む宣言                                              |
| ------------------- | ---------------------------------------------------- | ----------------------------------------------------- |
| macOS・Linux の VM  | 開発環境の全部（workstation）とデスクトップアプリ    | `mise.toml` + `mise.unix.toml` + `mise.workstation.toml` |
| devcontainer        | シェルの設定と最低限のツール（最小構成）             | `mise.toml` + `mise.unix.toml`                        |
| Windows             | デスクトップアプリだけ（開発には使わない）           | `mise.toml`                                           |

WSL は開発に使わない。ローカルの GPU で処理するために使うことになったら、VM と同じ workstation として扱う。

## 構成

```
mise.toml              # 全 OS 共通の bootstrap の宣言。デスクトップアプリ（brew-cask / mas / winget）
mise.unix.toml         # macOS / Linux の最小構成。シェルと git の設定などの dotfiles
mise.workstation.toml  # 開発環境の残り。OS パッケージ・ログインシェル・dotfiles・bootstrap task
.miserc.toml           # auto_env を有効にし、mise.unix.toml を unix 系の OS でだけ読ませる
install.sh             # macOS / Linux の入口。mise を入れて mise bootstrap を実行する
install.ps1            # Windows の入口。winget で mise を入れて mise bootstrap を実行する
config/                # 配布する設定ファイルの実体
  mise/config.toml     # ~/.config/mise/config.toml。最小構成のツールの版
  mise/workstation.toml  # ~/.config/mise/conf.d/workstation.toml。開発環境の残りのツールの版
  .npmrc               # min-release-age=7 を強制する
  bunfig.toml          # bun にも公開から 7 日の制限をかける
  .gitconfig           # .gitignore_global と対。名前とメールアドレスは ~/.gitconfig.local から読む
  git/gh.gitconfig     # GitHub の認証を gh に任せる。workstation でだけ配り、.gitconfig が include する
  claude/              # statusline
  agy/                 # Antigravity CLI の statusline。テストは `bash config/agy/statusline.test.sh`
  codex/               # ~/.codex/config.toml の見本（Codex が書き込むため配布しない）
  agents/              # エージェントの rules。common.md に各エージェント固有の部分をつなげて、
                       # 手元に無いときだけコピーする。異なるときは差分だけを表示する
  ghostty/ zellij/ lazygit/ dprint/ uv/ starship.toml
  fresh/               # Fresh の設定・テーマと自作プラグイン（plugins/packages/markdown-extras）
shell/
  zshenv zprofile zshrc  # ~/.zshenv ~/.zprofile ~/.zshrc の実体
  env.sh               # PATH と環境変数
  common.sh            # 共通シェル関数（cdp, cdw, メモ関数群）
  darwin.sh            # macOS 固有の .zshrc（Docker, uuidgen）
  darwin-profile.sh    # macOS 固有の .zprofile（Homebrew, Obsidian PATH）
npm/
  package.json         # npm パッケージの宣言。bootstrap task が ~/.npm-global へ npm ci で展開
  package-lock.json    # 上記の推移的依存の固定。npm install で再生成する
scripts/
  bootstrap-env.sh     # コンテナの外でだけ workstation を選ぶ。テストは `bash scripts/bootstrap-env.test.sh`
  backup-conflicting-dotfiles.sh  # symlink を張る先の実ファイルを .backup に退避する。
                       # テストは `bash scripts/backup-conflicting-dotfiles.test.sh`
  place-rules-file.sh  # rules ファイルの配置。テストは `bash scripts/place-rules-file.test.sh`
  install-agents.sh    # コーディングエージェントのネイティブインストール
```

## 適用

```sh
./install.sh      # macOS / Linux
powershell -ExecutionPolicy Bypass -File .\install.ps1   # Windows
```

`install.sh` は mise が無ければ `~/.local/bin` に入れ、`scripts/bootstrap-env.sh` で段階を選ぶ。コンテナ（`/.dockerenv` か `/run/.containerenv` がある）では `MISE_ENV` を空にして最小構成に、それ以外では `MISE_ENV=workstation` にして `mise.workstation.toml` を重ねる。続けてこのディレクトリの設定を trust し、symlink を張る先にある実ファイルを `scripts/backup-conflicting-dotfiles.sh` で `<名前>.backup` に退避してから、`mise dotfiles apply` と `mise bootstrap` を実行する。mise は実ファイルを `--force` なしでは置き換えず、`--force` では退避せずに消すため。workstation の bootstrap は次の順に進む。

1. `mas` を入れてから、`[bootstrap.packages]` のデスクトップアプリと OS パッケージを入れる（Linux は sudo を求める）
2. `[dotfiles]` の symlink を張る
3. ログインシェルを `/bin/zsh` にする
4. ツールを入れる
5. `[tasks.bootstrap]` を実行する（`npm ci`、rules の配置、エージェントのインストール）

最小構成は上の 2 と 4 だけで、devcontainer の起動ごとに数十秒で終わる。

`mise dotfiles apply` を先に実行するのは、bootstrap がツールを入れる段で `~/.config/mise/` の宣言を読めるようにするため。設定ファイルだけを配り直すなら `MISE_ENV=workstation mise dotfiles apply` でよい。`MISE_ENV` を付けないと最小構成の分しか配らない。

## 設計方針

- シェルは zsh に統一（bash 設定は不要）
- `.zshrc` / `.zshenv` / `.zprofile` は `shell/` への symlink。実体の中で `${${(%):-%x}:A:h}` から `shell/` を引き、他のスクリプトを読む
- `shell/` は最小構成でも動くように書く。workstation にしか無いコマンドに頼る設定は、コマンドがあるときだけ有効にする
- symlink の先はこのリポジトリなので、インストーラーが `~/.zshrc` に追記すると作業ツリーが変わる。`scripts/install-agents.sh` は各インストーラーに追記させないよう環境変数を渡し、止める手段の無い Antigravity CLI のインストーラーは捨てる HOME で実行する
- `git config --global` と `gh auth setup-git` は symlink をたどって `config/.gitconfig` を書き換える。名前とメールアドレスは `git config --file ~/.gitconfig.local` で書き、GitHub の認証は workstation で配る `config/git/gh.gitconfig` の `gh auth git-credential` に任せる（`gh auth login` だけでよい）。devcontainer には gh が無いので配らず、ホストから渡された認証を使う
- シェルの中の OS ごとの違いは `$OSTYPE` で実行時に判定する。設定ファイルの出し分けは `[dotfiles]` の `variants` で行う
- mise の shell 統合は `shell/zshrc` に書く。`[bootstrap.mise_shell_activate]` は無効にしている

## パッケージの管理先

追加するパッケージをどこで宣言するかは、上から順に機械的に判定する。裁量で判断しない。

| # | 条件                                                         | 管理先                                                                     |
| - | ------------------------------------------------------------ | -------------------------------------------------------------------------- |
| 1 | デスクトップアプリ                                           | `mise.toml` の `[bootstrap.packages]`（`brew-cask:` / `mas:` / `winget:`） |
| 2 | 他のパッケージと `node_modules` を共有する npm パッケージ     | `npm/package.json`                                                         |
| 3 | `mise registry <pkg>` に同じプロジェクトがある               | mise の `[tools]`（registry 名で書く）                                     |
| 4 | npm パッケージ                                               | `npm/package.json`                                                         |
| 5 | PyPI パッケージ                                              | mise の `[tools]`（`pipx:`）                                               |
| 6 | GitHub Releases に build 済みバイナリがある                  | mise の `[tools]`（`github:`）                                             |
| 7 | 上記以外                                                     | `mise.workstation.toml` の `[bootstrap.packages]`（OS のパッケージマネージャー） |

- 3・5・6 の mise の `[tools]` は、devcontainer でも使うものを `config/mise/config.toml`（最小構成）に、それ以外を `config/mise/workstation.toml` に置く
- 1 の macOS は cask を優先し、cask に無い Mac App Store のアプリだけを `mas:`（App Store の数字の ID）で書く。`mas` は App Store へのサインインが要り、mise は `mas` コマンドを自分では入れないため、`config/mise/workstation.toml` の `mas` を `pre-packages` hook で先に入れる
- 1 の macOS は `[bootstrap.brew]` の `adopt = true` により、手で入れたアプリが配布物と同じ中身なら置き換えずに管理下に入れる
- 1 の Windows では、開発に使わないため開発用のアプリを宣言しない。Teams など OS に同梱のアプリも宣言しない。mise は winget の宣言による削除（`state = "absent"`）に対応していないため、要らない同梱アプリは `winget uninstall` で手で消す
- 2 は typescript-language-server と typescript のように、同じ場所に入っている相手を探すもの。mise の `npm:` backend はパッケージごとに別の場所へ入れるため、`npm/package.json` で一緒に入れる
- 3 は名前だけで判断しない。registry の同名のエントリが別のプロジェクトを指すことがあるので、`mise registry <pkg>` の backend で指す先を確かめる
- 2・4 は workstation の bootstrap task が `~/.npm-global` へ `npm ci` で展開し、`~/.npm-global/node_modules/.bin` が PATH に通る
- `npm/package.json` を編集したら `npm install --package-lock-only --prefix npm` で `package-lock.json` を再生成して両方 commit する
- バージョンは 2〜6 で固定する。1 のデスクトップアプリは各自の自動更新に、7 の OS パッケージは distro の版に従い、固定しない
- npm パッケージは min release age 7 日を満たす版のみ採用する
- npm・uv・bun はどれも公開から 7 日未満の版を入れない（`config/.npmrc` の `min-release-age`、`config/uv/uv.toml` の `exclude-newer`、`config/bunfig.toml` の `minimumReleaseAge`）。悪性の版の多くは公開から数日で見つかって消されるため、この待ち時間でサプライチェーン攻撃を避ける
- min release age は `config/.npmrc` の `min-release-age=7` が強制する。7 日未満の版を指定すると `npm install` が `ETARGET ... with a date before <7日前>` で失敗する。ユーザーが例外を承認したときだけ `--min-release-age=0` を明示的に渡す
- `npm ci` は resolution をせず lockfile 通りに展開するため min-release-age を見ない。lockfile さえ生成できれば bootstrap task の `npm ci` はこの制約に阻まれない
- rust は mise が rustup ごと入れる。`idiomatic_version_file_enable_tools = ["rust"]` により各リポジトリの `rust-toolchain.toml` が優先される。go は `GOTOOLCHAIN`、python は `uv` の `requires-python` がプロジェクト単位の版を解決する
- コーディングエージェント (Claude Code / Codex / Antigravity CLI / grokbuild / musecode) は上の表の対象外。更新が速く各自の auto update に任せるため、`scripts/install-agents.sh` が公式のネイティブインストーラーで `~/.local/bin` に入れる（未インストール時のみ）
- mise 自体も表の対象外。`install.sh` が `~/.local/bin` に入れ、更新は `mise self-update` で行う

### mise

- `~/.config/mise/config.toml` と `~/.config/mise/conf.d/workstation.toml` はリポジトリへの symlink なので、`mise use -g` で書き換えると作業ツリーが変わる。`config/mise/` を直接編集して commit する
- プロジェクト単位の上書きは各リポジトリの `mise.toml` で行う
- `mise activate` は対話シェルにしか効かない。非対話プロセスから解決させるため `~/.local/share/mise/shims` を `shell/env.sh` で PATH に入れる

## 設定ファイルの配置先

実体は `config/` に置き、`[dotfiles]` に `"<配置先>" = "<実体のパス>"` で宣言する（symlink で配る）。devcontainer でも使うものは `mise.unix.toml` に、それ以外は `mise.workstation.toml` に書く。ディレクトリ単位で配るものはディレクトリを指す。特定の OS だけに配るものは `variants` で配置先を書く。

## リポジトリ管理外の環境固有設定

特定のネットワークや組織にしか当てはまらない設定はリポジトリに入れない。以下は手で用意する前提で、マシンを再構築したときはここから復元する。

| パス                           | 役割                                                                                                                        |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------- |
| `~/.gitconfig.local`           | git の名前とメールアドレス。リポジトリの `.gitconfig` が最後に読み、無ければ読み飛ばす                                         |
| `~/.config/certs/`             | TLS を終端するプロキシ配下で使う組織の root CA                                                                              |
| `~/.config/mise/conf.d/*.toml` | mise が読む環境固有の上書き（`NODE_OPTIONS` など）。`workstation.toml` はリポジトリが配るのでこの名前は使わない             |

`conf.d/` は `config.toml` とは別に mise が読むため、`config.toml` が symlink でも環境固有の上書きを置ける。
