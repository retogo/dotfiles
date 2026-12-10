# Windows のセットアップ。mise を入れて mise bootstrap でデスクトップアプリを揃える。
# clone した中から実行するか、clone せずに次の 1 行で実行する。
#   irm https://raw.githubusercontent.com/retogo/dotfiles/main/install.ps1 | iex

# iex で実行しても、関数と設定を呼び出し元のセッションに残さない
& {
    $ErrorActionPreference = 'Stop'

    $MiseTomlUrl = 'https://raw.githubusercontent.com/retogo/dotfiles/main/mise.toml'
    $MiseTomlName = 'mise.toml'
    # clone せずに実行したときに mise.toml を置く場所。その PC だけの mise.local.toml もここに置く
    $StandaloneDir = Join-Path $env:LOCALAPPDATA 'dotfiles'

    # 外部コマンドは $ErrorActionPreference で止まらないため、終了コードを見て止める。
    # exit は iex で実行したときに呼び出し元の PowerShell ごと閉じるため、throw で止める
    function Invoke-Checked {
        param([string] $Command, [string[]] $Arguments)
        & $Command @Arguments
        if ($LASTEXITCODE -ne 0) {
            throw "$Command $($Arguments -join ' ') failed with exit code $LASTEXITCODE"
        }
    }

    # winget が足した PATH は開いているセッションに届かないため、登録されている値から読み直す
    function Update-SessionPath {
        $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
    }

    # mise を入れる前から開いているセッションでも、入っている mise を見つけられるようにする
    Update-SessionPath
    if (-not (Get-Command mise -ErrorAction SilentlyContinue)) {
        Invoke-Checked winget @('install', '--id', 'jdx.mise', '--exact', '--accept-source-agreements', '--accept-package-agreements')
        Update-SessionPath
    }

    # ファイルから実行したときは clone した中の宣言を、iex で実行したときは取得した宣言を使う
    if ($PSScriptRoot) {
        $ConfigDir = $PSScriptRoot
    } else {
        $ConfigDir = $StandaloneDir
        New-Item -ItemType Directory -Force -Path $ConfigDir | Out-Null
        Invoke-WebRequest -Uri $MiseTomlUrl -OutFile (Join-Path $ConfigDir $MiseTomlName) -UseBasicParsing
    }

    Invoke-Checked mise @('-C', $ConfigDir, 'trust')
    Invoke-Checked mise @('-C', $ConfigDir, 'bootstrap', '--yes')
}
