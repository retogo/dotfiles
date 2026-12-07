# CLAUDE.md

## このリポジトリについて

Nix flake + home-manager によるdotfiles管理。シェル設定・パッケージを宣言的に管理する。

## 構成

```
flake.nix              # エントリポイント。darwin/linux/wsl2 の homeConfigurations を定義
home/
  common.nix           # 共通パッケージ + zsh 設定（programs.zsh）
  darwin.nix           # macOS 固有（profileExtra, initContent, ghostty）
  linux.nix            # Linux 固有（最小限、将来用）
  wsl2.nix             # WSL2 固有（linux.nix に重ねる。wsl-open, BROWSER）
config/                # 配布する設定ファイルの実体
  mise/config.toml     # mise が管理するツールの版（node / bun / java と、binary cache に無いもの、CA バンドル、skill が呼ぶスクリプト）
  .npmrc               # min-release-age=7 を強制する
  .textlintrc.json     # textlint のルールセット
  .gitconfig           # .gitignore_global と対
  claude/              # statusline
  agy/                 # Antigravity CLI の statusline。テストは `bash config/agy/statusline.test.sh`
  codex/               # ~/.codex/config.toml の見本（Codex が書き込むため配布しない）
  agents/              # エージェントの rules。common.md に各エージェント固有の部分をつなげて生成し、
                       # 手元に無いときだけコピーする。異なるときは差分だけを表示する
  ghostty/ tmux/ zellij/ lazygit/ dprint/ uv/ starship.toml
  fresh/               # Fresh の設定・テーマと自作プラグイン（plugins/packages/markdown-extras）
shell/
  common.sh            # 共通シェル関数（cdp, cdw, メモ関数群）
  darwin.sh            # macOS 固有の initContent（Docker, uuidgen）
  darwin-profile.sh    # macOS 固有の profileExtra（Homebrew, Obsidian PATH）
npm/
  package.json         # npm パッケージの宣言。switch 時に ~/.npm-global へ npm ci で展開
  package-lock.json    # 上記の推移的依存の固定。npm install で再生成する
scripts/
  place-rules-file.sh  # rules ファイルの配置。テストは `bash scripts/place-rules-file.test.sh`
```

## ビルド・適用

`install.sh` 経由で実行する（OS 判定 + `--impure` を自動付与）。Linux では `/proc/version` に `microsoft` があれば `wsl2`、なければ `linux` を選び、Nix の zsh をログインシェルに設定する:

```sh
./install.sh
```

`install.sh` は switch に加えて `mise install` と、未インストールのコーディングエージェントのネイティブインストールまで実行する。直接実行する場合は switch だけなので、mise 管理のランタイムを実体化するには続けて `mise install` が要る。`[env]` の `SSL_CERT_FILE` は `http:cacert` のインストール先を指すため、初回は `mise install http:cacert` を先に実行する（未インストールのままだと uv などが TLS 検証に失敗する）。

```sh
home-manager switch --flake .#darwin --impure   # macOS
home-manager switch --flake .#linux  --impure   # Linux
home-manager switch --flake .#wsl2   --impure   # WSL2
mise install http:cacert   # SSL_CERT_FILE が指す CA バンドルを先に入れる
mise install
```

新しいファイルを追加したら `git add` してからビルドすること（flake は未追跡ファイルを無視する）。

## 設計方針

- シェルは zsh に統一（bash 設定は不要）
- `.zshrc` / `.zshenv` / `.zprofile` は全て home-manager が Nix store への symlink として管理。手動 symlink は使わない
- シェル設定は `programs.zsh` の各オプションで管理し、実際のシェルスクリプトは `shell/` ディレクトリに分離
- 環境固有の設定は `home/{darwin,linux,wsl2}.nix` + `shell/{darwin,darwin-profile}.sh` で分離
- `initExtra` は非推奨。`initContent` を使うこと（`lib.mkBefore` / `lib.mkAfter` で順序制御）
- unfree パッケージを入れる場合は `flake.nix` に `allowUnfreePredicate` を足して明示的に許可する（現在は該当なし）
- `home.username` / `home.homeDirectory` はリポジトリに固定値を含めず、`flake.nix` で `builtins.getEnv "USER"` / `"HOME"` から取得する。これにより `--impure` 評価が必須になる

## パッケージの管理先

追加するパッケージをどこで宣言するかは、上から順に機械的に判定する。裁量で判断しない。

| # | 条件              | 管理先                                                 |
| - | ----------------- | ------------------------------------------------------ |
| 1 | node / bun / java | `config/mise/config.toml`                              |
| 2 | nixpkgs にある    | `home/common.nix` の `home.packages`                   |
| 3 | npm パッケージ    | `npm/package.json`                                     |
| 4 | 上記以外          | `config/mise/config.toml`（`http` / `github` backend） |

- 1 が例外なのは、これらの言語自身がバージョン切り替え機構を持たないため。go は `GOTOOLCHAIN`、rust は `rustup` + `rust-toolchain.toml`、python は `uv` が `requires-python` を解決するので、Nix に置く
- 2 の判定は `nix search nixpkgs --json "^<pkg>$"` で確認する（ヒットすれば nixpkgs にある）
- 2 でも上流から nixpkgs への反映の遅れが問題になるもの（CA バンドル）は 4 に落とす。失効させた CA が手元に残る期間を、nixpkgs の更新待ちで延ばさないため
- 2 でも binary cache に無いものは 4 に落とす。cache の有無は `nix build '.#homeConfigurations.<darwin|linux>.activationPackage' --impure --dry-run` で確認し、`will be built` に出るものが該当する（unfree は Hydra がビルドしないため常に該当）。cache は system ごとに別なので darwin と linux の両方を見る。darwin 上からでも linux の dry-run は評価できる
- ソースビルドを避けるのは switch が遅くなるからだけではない。TLS を終端するプロキシ配下では go を使うパッケージのビルドが通らない。darwin の go は `SSL_CERT_FILE` を見ずキーチェーンを読むが、ビルドサンドボックスからは参照できないため、CA を足す方法では解決しない
- 3 は `home-manager switch` 時に `~/.npm-global` へ `npm ci` で展開され、`~/.npm-global/node_modules/.bin` が PATH に通る。単体 CLI も、textlint のようにプリセットと `node_modules` を共有する必要があるツールチェーンも、ここにまとめる
- `npm/package.json` を編集したら `npm install --package-lock-only --prefix npm` で `package-lock.json` を再生成して両方 commit する
- バージョンはいずれの管理先でも固定する。npm パッケージは min release age 7 日を満たす版のみ採用する
- `npm` は zsh alias で `aikido-npm`（Safe Chain）にラップされる
- min release age は `config/.npmrc` の `min-release-age=7` が強制する。7 日未満の版を指定すると `npm install` が `ETARGET ... with a date before <7日前>` で失敗する。safe-chain の `--safe-chain-skip-minimum-package-age` では解除できず、ユーザーが例外を承認したときだけ `--min-release-age=0` を明示的に渡す
- `npm ci` は resolution をせず lockfile 通りに展開するため min-release-age を見ない。lockfile さえ生成できれば switch の activation（`npm ci --prefix ~/.npm-global`）はこの制約に阻まれない
- 自前 derivation は持たない。nixpkgs に無いものは mise の backend で解決する
- コーディングエージェント (Claude Code / Codex / Antigravity CLI / grokbuild / musecode) は上の表の対象外。更新が速く各自の auto update に任せるため、`install.sh` が公式のネイティブインストーラーで `~/.local/bin` に入れる（未インストール時のみ）。`~/.local/bin` は `home.sessionPath` で PATH に通す

### mise

- mise 自体は nixpkgs から入れる（`programs.mise`）。Nix が mise を導入する層構造にし、2 系統を並立させない
- `programs.mise.package` を明示する。既定は `null` で、`null` のままだとシェル統合が生成されない
- `programs.mise.globalConfig` は空のままにする。設定すると module が `~/.config/mise/config.toml` を生成し、`xdg.configFile` の同名エントリと衝突する
- `~/.config/mise/config.toml` は store への symlink なので `mise use -g` は使えない。`config/mise/config.toml` を編集して `./install.sh` し直す
- プロジェクト単位の上書きは各リポジトリの `mise.toml` で行う
- `mise activate` は対話シェルにしか効かない。非対話プロセスから解決させるため `~/.local/share/mise/shims` を `home.sessionPath` に入れる

## 設定ファイルの配置先

実体は `config/` に置き、home 配下のどこに配るかで宣言方法を機械的に決める。

| 配置先          | 宣言                          |
| --------------- | ----------------------------- |
| `~/.foo`        | `home.file.".foo".source`     |
| `~/.config/foo` | `xdg.configFile."foo".source` |

実行ビットが要るものは `executable = true`、ディレクトリ単位で配るものは `recursive = true` を付ける。

## リポジトリ管理外の環境固有設定

特定のネットワークや組織にしか当てはまらない設定はリポジトリに入れない。以下は手で用意する前提で、マシンを再構築したときはここから復元する。

| パス                           | 役割                                                                                                                        |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------- |
| `~/.config/certs/`             | TLS を終端するプロキシ配下で使う CA。組織の root CA と、mise の CA バンドルに結合した `ca-bundle.crt`、その再生成スクリプト |
| `/etc/nix/nix.custom.conf`     | nix 自身の通信が使う CA を `ssl-cert-file` で指す。nix-installer が生成するため再インストールで戻る                         |
| `~/.config/mise/conf.d/*.toml` | mise が読む環境固有の上書き（`NODE_OPTIONS` など）                                                                          |

`~/.config/mise/config.toml` は store への symlink だが、`conf.d/` は mise が別に読むため環境固有の上書きを置ける。`ssl-cert-file` が効くのは nix 自身の通信までで、ビルダー内には渡らない（→「パッケージの管理先」）。
