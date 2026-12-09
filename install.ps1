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

if (-not (Get-Command mise -ErrorAction SilentlyContinue)) {
    Invoke-Checked winget @('install', '--id', 'jdx.mise', '--exact', '--accept-source-agreements', '--accept-package-agreements')
    # winget が足した PATH をこのセッションに読み直す
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

Set-Location $PSScriptRoot
Invoke-Checked mise @('trust')
Invoke-Checked mise @('bootstrap', '--yes')
