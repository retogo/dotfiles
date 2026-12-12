# dotfiles

mise（`mise bootstrap`）による環境管理。macOS と Linux の VM は開発環境の全部を、devcontainer はシェルの設定と最低限のツールを、Windows はデスクトップアプリだけを揃える。

## セットアップ

### macOS / Linux

```sh
curl -fsSL https://raw.githubusercontent.com/retogo/dotfiles/main/install.sh | bash
```

前提は git と curl だけ。macOS では Xcode（App Store から手で入れる）か Command Line Tools が git を提供する。Xcode を入れた直後は、ライセンスに同意するまで git が動かないので、先に `sudo xcodebuild -license accept` を実行する。clone 済みなら、そのディレクトリで `./install.sh` を実行してもよい。`install.sh` は次の順に実行する。

1. clone の外から実行されたときは、`~/git/github.com/retogo/dotfiles`（`ghq get` と同じ場所）に clone し、その `install.sh` を実行し直す。既にあれば clone し直さない
2. `~/.local/bin` に mise が無ければインストールする
3. コンテナの中なら最小構成、それ以外なら開発環境の全部（workstation）を選ぶ
4. このディレクトリの設定を trust し、symlink を張る先に既にある実ファイルを `<名前>.backup` に退避してから、`mise dotfiles apply` で設定ファイルの symlink を張る
5. `mise bootstrap` で揃える。最小構成はツールだけ、workstation はデスクトップアプリ・OS パッケージ・ログインシェル・ツール・npm パッケージ・エージェントの rules・コーディングエージェントまで

workstation の Linux では、OS パッケージの導入とログインシェルの変更で sudo のパスワードを求める。ここで失敗すると、後に続くツールの導入へ進まずに止まる。macOS の Mac App Store のアプリ（Xcode・LINE など）は宣言していないので、App Store から手で入れる。

適用後に、git の名前とメールアドレスを設定し、GitHub にログインする。`~/.gitconfig` はこのリポジトリへの symlink なので、`--global` ではなく `~/.gitconfig.local` に書く。

```sh
git config --file ~/.gitconfig.local user.name <名前>
git config --file ~/.gitconfig.local user.email <メールアドレス>
gh auth login
```

GitHub への push と pull は、`.gitconfig` の credential helper が `gh` のトークンを使う。`gh auth setup-git` は実行しない。

### Windows

開発には使わないため、デスクトップアプリだけを揃える。PowerShell で実行する。

```powershell
irm https://raw.githubusercontent.com/retogo/dotfiles/main/install.ps1 | iex
```

mise が無ければ winget で入れ、`mise.toml` を `%LOCALAPPDATA%\dotfiles` に取得して、`mise bootstrap` でそのアプリを入れる。git は要らない。管理者権限が要るアプリがあるため、PowerShell は管理者として開く。

その PC にだけ入れないアプリは、`%LOCALAPPDATA%\dotfiles\mise.local.toml` で同じキーを `{ env = "never" }` に上書きする。

clone した中から実行するなら次のとおり。Windows の既定の実行ポリシーはスクリプトの実行を許さないため、このコマンドの間だけ許可して実行する。

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

## 設定の変更

1. `mise.toml` / `mise.unix.toml` / `mise.workstation.toml` / `config/` のファイルを編集
2. `config/npm-global/package.json` を編集した場合は `npm install --package-lock-only --prefix config/npm-global` で `package-lock.json` を再生成する
3. `config/mise/` のツールの版を編集した場合は `mise lock --global` で `config/mise/mise.lock` を再生成する（5 分ほどかかる）
4. `./install.sh`（Windows は上の PowerShell のコマンド）で再適用する。設定ファイルの中身だけを変えたなら、symlink 先が変わるので再適用は不要

## 構成

| パス                      | 内容                                                                                |
| ------------------------- | ----------------------------------------------------------------------------------- |
| `mise.toml`               | 全 OS 共通の宣言。デスクトップアプリ                                                |
| `mise.unix.toml`          | macOS / Linux の最小構成。シェルと git の設定などの配置                            |
| `mise.workstation.toml`   | 開発環境の残り。OS パッケージ・ログインシェル・設定ファイルの配置・bootstrap task    |
| `config/mise/`            | mise で管理するツールの版（`config.toml` が最小構成、`workstation.toml` が残り）と lockfile |
| `config/`                 | `~` / `~/.config` に配る設定ファイルの実体。ツールごとに 1 ディレクトリ             |
| `config/zsh/`             | zsh の設定（`.zshenv` / `.zprofile` / `.zshrc` とシェル関数）                       |
| `config/npm-global/`      | `~/.npm-global` に展開する npm パッケージと lockfile                                |
| `scripts/`                | 段階の判定・rules ファイルの配置・コーディングエージェントのインストール            |

## パッケージの追加

パッケージの種類によって宣言先が `config/mise/` / `mise.toml` / `mise.workstation.toml` / `config/npm-global/package.json` に分かれる。判定規則は [CLAUDE.md](CLAUDE.md) の「パッケージの管理先」に従う。

## devcontainer

devcontainer CLI に dotfiles のリポジトリを渡すと、コンテナ起動時に最小構成が自動適用される（`install.sh` は既定で実行される）:

```sh
devcontainer up --workspace-folder . --dotfiles-repository https://github.com/retogo/dotfiles.git
```
