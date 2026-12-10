# Windows のセットアップ。mise を入れて mise bootstrap でデスクトップアプリを揃える
$ErrorActionPreference = 'Stop'

# 外部コマンドは $ErrorActionPreference で止まらないため、終了コードを見て止める
function Invoke-Checked {
    param([string] $Command, [string[]] $Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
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

Set-Location $PSScriptRoot
Invoke-Checked mise @('trust')
Invoke-Checked mise @('bootstrap', '--yes')
