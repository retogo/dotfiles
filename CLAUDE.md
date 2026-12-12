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
mise.toml              # 全 OS 共通の bootstrap の宣言。デスクトップアプリ（brew-cask / winget）
mise.unix.toml         # macOS / Linux の最小構成。シェルと git の設定などの dotfiles と test task
mise.workstation.toml  # 開発環境の残り。OS パッケージ・ログインシェル・dotfiles・bootstrap task
.miserc.toml           # auto_env を有効にし、mise.unix.toml を unix 系の OS でだけ読ませる
install.sh             # macOS / Linux の入口。mise を入れて mise bootstrap を実行する。
                       # clone せずに curl | bash で実行すると、ghq と同じ場所に clone してから実行し直す
install.ps1            # Windows の入口。winget で mise を入れて mise bootstrap を実行する。
                       # clone せずに irm | iex で実行すると、mise.toml だけを取得して使う
config/                # 配布する設定ファイルの実体。ツールごとに 1 ディレクトリ
  zsh/                 # zshenv zprofile zshrc が ~/.zshenv ~/.zprofile ~/.zshrc の実体。
                       # env.zsh は PATH と環境変数、functions.zsh はシェル関数（cdp, cdw, メモ関数群）
  git/                 # gitconfig と gitignore_global。名前とメールアドレスは ~/.gitconfig.local から読む。
                       # gh.gitconfig は GitHub の認証を gh に任せる。workstation でだけ配り、gitconfig が include する
  mise/                # config.toml は最小構成のツールの版、workstation.toml は開発環境の残りのツールの版。
                       # mise.lock と .mise/locks/ は版ごとのチェックサムと依存の lockfile
  npm/                 # npmrc。min-release-age=7 を強制する
  npm-global/          # npm パッケージの宣言と lockfile。bootstrap task が ~/.npm-global へ npm ci で展開する
  bun/                 # bunfig.toml。bun にも公開から 7 日の制限をかける
  agents/              # コーディングエージェントごとに 1 ディレクトリ（claude codex antigravity grok muse）
    common.md          # 全エージェント共通の rules。各エージェントの rules.md をつなげて、
                       # 手元に無いときだけコピーする。異なるときは差分だけを表示する
    <エージェント>/    # rules.md、statusline.sh、設定ファイルの初期値（settings.json など。
                       # bootstrap task が手元に無いときだけコピーする）
  ghostty/ zellij/ lazygit/ dprint/ uv/ starship/
  fresh/               # Fresh の設定・テーマと自作プラグイン（plugins/packages/markdown-extras）
scripts/
  bootstrap-env.sh     # コンテナの外でだけ workstation を選ぶ
  backup-conflicting-dotfiles.sh  # symlink を張る先の実ファイルを .backup に退避する
  place-agent-file.sh  # エージェントの rules と設定ファイルの配置（手元に無いときだけコピー）
  install-agents.sh    # コーディングエージェントのネイティブインストール
```

テストは対象の隣に `<名前>.test.sh` で置く。`mise run test` が全部を実行する。

## 適用

```sh
./install.sh      # macOS / Linux（clone 済み）
curl -fsSL https://raw.githubusercontent.com/retogo/dotfiles/main/install.sh | bash   # macOS / Linux（clone しない）
irm https://raw.githubusercontent.com/retogo/dotfiles/main/install.ps1 | iex   # Windows（clone しない）
```

`install.sh` は clone の外（パイプ）から実行されると、`~/git/github.com/retogo/dotfiles`（ghq get と同じ場所）に無ければ `git clone` し、その `install.sh` を実行し直す。既にあれば clone し直さない。続けて `~/.local/bin` に mise が無ければ入れ、`scripts/bootstrap-env.sh` で段階を選ぶ。コンテナ（`/.dockerenv` か `/run/.containerenv` がある）では `MISE_ENV` を空にして最小構成に、それ以外では `MISE_ENV=workstation` にして `mise.workstation.toml` を重ねる。続けてこのディレクトリの設定を trust し、symlink を張る先にある実ファイルを `scripts/backup-conflicting-dotfiles.sh` で `<名前>.backup` に退避してから、`mise dotfiles apply` と `mise bootstrap` を実行する。mise は実ファイルを `--force` なしでは置き換えず、`--force` では退避せずに消すため。workstation の bootstrap は次の順に進む。

1. `[bootstrap.packages]` のデスクトップアプリと OS パッケージを入れる（Linux では sudo を求める。失敗すると後の段へ進まない）
2. `[dotfiles]` の symlink を張る
3. ログインシェルを `/bin/zsh` にする
4. ツールを入れる
5. `[tasks.bootstrap]` を実行する（`npm ci`、rules と設定ファイルの配置、エージェントのインストール）

最小構成は上の 2 と 4 だけで、devcontainer の起動ごとに数十秒で終わる。

`mise dotfiles apply` を先に実行するのは、bootstrap がツールを入れる段で `~/.config/mise/` の宣言を読めるようにするため。設定ファイルだけを配り直すなら `MISE_ENV=workstation mise dotfiles apply` でよい。`MISE_ENV` を付けないと最小構成の分しか配らない。

## 設計方針

- シェルは zsh に統一（bash 設定は不要）
- `.zshrc` / `.zshenv` / `.zprofile` は `config/zsh/` への symlink。実体の中で `${${(%):-%x}:A:h}` から `config/zsh/` を引き、他のスクリプトを読む
- `config/zsh/` は最小構成でも動くように書く。workstation にしか無いコマンドに頼る設定は、コマンドがあるときだけ有効にする
- symlink の先はこのリポジトリなので、インストーラーが `~/.zshrc` に追記すると作業ツリーが変わる。`scripts/install-agents.sh` は各インストーラーに追記させないよう環境変数を渡し、止める手段の無い Antigravity CLI のインストーラーは捨てる HOME で実行する
- `git config --global` と `gh auth setup-git` は symlink をたどって `config/git/gitconfig` を書き換える。名前とメールアドレスは `git config --file ~/.gitconfig.local` で書き、GitHub の認証は workstation で配る `config/git/gh.gitconfig` の `gh auth git-credential` に任せる（`gh auth login` だけでよい）。devcontainer には gh が無いので配らず、ホストから渡された認証を使う
- シェルの中の OS ごとの違いは `$OSTYPE` で実行時に判定する。設定ファイルの出し分けは `[dotfiles]` の `variants` で行う
- mise の shell 統合は `config/zsh/zshrc` に書く。`[bootstrap.mise_shell_activate]` は無効にしている

## パッケージの管理先

追加するパッケージをどこで宣言するかは、上から順に機械的に判定する。裁量で判断しない。

| # | 条件                                                         | 管理先                                                                     |
| - | ------------------------------------------------------------ | -------------------------------------------------------------------------- |
| 1 | デスクトップアプリ・フォント                                 | `mise.toml` の `[bootstrap.packages]`（`brew-cask:` / `winget:`） |
| 2 | 他のパッケージと `node_modules` を共有する npm パッケージ     | `config/npm-global/package.json`                                           |
| 3 | `mise registry <pkg>` に同じプロジェクトがある               | mise の `[tools]`（registry 名で書く）                                     |
| 4 | npm パッケージ                                               | `config/npm-global/package.json`                                           |
| 5 | PyPI パッケージ                                              | mise の `[tools]`（`pipx:`）                                               |
| 6 | GitHub Releases に build 済みバイナリがある                  | mise の `[tools]`（`github:`）                                             |
| 7 | 上記以外                                                     | `mise.workstation.toml` の `[bootstrap.packages]`（OS のパッケージマネージャー） |

- 3・5・6 の mise の `[tools]` は、devcontainer でも使うものを `config/mise/config.toml`（最小構成）に、それ以外を `config/mise/workstation.toml` に置く
- 1 の macOS は cask で入れる。Mac App Store のアプリは宣言せず、App Store から手で入れる
- 1 の macOS は `[bootstrap.brew]` の `adopt = true` により、手で入れたアプリが配布物と同じ中身なら置き換えずに管理下に入れる
- 1 の Windows では、開発に使わないため開発用のアプリを宣言しない。Teams など OS に同梱のアプリも宣言しない。mise は winget の宣言による削除（`state = "absent"`）に対応していないため、要らない同梱アプリは `winget uninstall` で手で消す
- 2 は typescript-language-server と typescript のように、同じ場所に入っている相手を探すもの。mise の `npm:` backend はパッケージごとに別の場所へ入れるため、`config/npm-global/package.json` で一緒に入れる
- 3 は名前だけで判断しない。registry の同名のエントリが別のプロジェクトを指すことがあるので、`mise registry <pkg>` の backend で指す先を確かめる
- 2・4 は workstation の bootstrap task が `~/.npm-global` へ `npm ci` で展開し、`~/.npm-global/node_modules/.bin` が PATH に通る
- `config/npm-global/package.json` を編集したら `npm install --package-lock-only --prefix config/npm-global` で `package-lock.json` を再生成して両方 commit する
- バージョンは 2〜6 で固定する。1 のデスクトップアプリは各自の自動更新に、7 の OS パッケージは distro の版に従い、固定しない
- npm パッケージは min release age 7 日を満たす版のみ採用する
- npm・uv・bun・mise はどれも公開から 7 日未満の版を入れない（`config/npm/npmrc` の `min-release-age`、`config/uv/uv.toml` の `exclude-newer`、`config/bun/bunfig.toml` の `minimumReleaseAge`、`config/mise/config.toml` の `minimum_release_age`）。悪性の版の多くは公開から数日で見つかって消されるため、この待ち時間でサプライチェーン攻撃を避ける
- min release age は `config/npm/npmrc` の `min-release-age=7` が強制する。7 日未満の版を指定すると `npm install` が `ETARGET ... with a date before <7日前>` で失敗する。ユーザーが例外を承認したときだけ `--min-release-age=0` を明示的に渡す
- `npm ci` は resolution をせず lockfile 通りに展開するため min-release-age を見ない。lockfile さえ生成できれば bootstrap task の `npm ci` はこの制約に阻まれない
- rust は mise が rustup ごと入れる。`idiomatic_version_file_enable_tools = ["rust"]` により各リポジトリの `rust-toolchain.toml` が優先される。go は `GOTOOLCHAIN`、python は `uv` の `requires-python` がプロジェクト単位の版を解決する
- コーディングエージェント (Claude Code / Codex / Antigravity CLI / grokbuild / musecode) は上の表の対象外。更新が速く各自の auto update に任せるため、`scripts/install-agents.sh` が公式のネイティブインストーラーで `~/.local/bin` に入れる（未インストール時のみ）
- mise 自体も表の対象外。`install.sh` が `~/.local/bin` に入れ、更新は `mise self-update` で行う

### mise

- `~/.config/mise/config.toml` と `~/.config/mise/conf.d/workstation.toml` はリポジトリへの symlink なので、`mise use -g` で書き換えると作業ツリーが変わる。`config/mise/` を直接編集して commit する
- `minimum_release_age` は `mise ls-remote` と `mise latest` の候補から 7 日未満の版を外す。版を完全に指定した宣言には効かないので、版は候補から選ぶ
- `config/mise/mise.lock` は全 OS の版・チェックサム・URL を持ち、配布物が一致しないと mise は入れない。npm と PyPI のツールの依存は `config/mise/.mise/locks/` に入る
- `config/mise/` のツールの版を編集したら、`./install.sh` で適用してから `mise lock --global` で lockfile を再生成し、一緒に commit する。全 OS の分を取りに行くので 5 分ほどかかる
- `lockfile_auto_prune = false` は、最小構成の環境が workstation のツールの項目を lockfile から削らないようにする。宣言から外したツールの項目は、`mise lock --global` を実行するまで残る
- プロジェクト単位の上書きは各リポジトリの `mise.toml` で行う
- `mise activate` は対話シェルにしか効かない。非対話プロセスから解決させるため `~/.local/share/mise/shims` を `config/zsh/env.zsh` で PATH に入れる

## 設定ファイルの配置先

実体は `config/<ツール名>/` に、配置先の名前から先頭のドットを除いた名前で置く。`config/` の直下にはファイルを置かない。`[dotfiles]` に `"<配置先>" = "<実体のパス>"` で宣言する（symlink で配る）。devcontainer でも使うものは `mise.unix.toml` に、それ以外は `mise.workstation.toml` に書く。ディレクトリ単位で配るものはディレクトリを指す。特定の OS だけに配るものは `variants` で配置先を書く。

## リポジトリ管理外の環境固有設定

特定のネットワークや組織にしか当てはまらない設定はリポジトリに入れない。以下は手で用意する前提で、マシンを再構築したときはここから復元する。

| パス                           | 役割                                                                                                                        |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------- |
| `~/.gitconfig.local`           | git の名前とメールアドレス。リポジトリの `.gitconfig` が最後に読み、無ければ読み飛ばす                                         |
| `~/.config/mise/conf.d/*.toml` | mise が読む環境固有の上書き（`NODE_OPTIONS` など）。`workstation.toml` はリポジトリが配るのでこの名前は使わない             |

`conf.d/` は `config.toml` とは別に mise が読むため、`config.toml` が symlink でも環境固有の上書きを置ける。
