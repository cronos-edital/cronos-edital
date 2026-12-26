# Instala em silencio, abre o app, confere que o banco foi criado e desinstala.
$ErrorActionPreference = 'Stop'

$setup = Get-ChildItem build\windows\installer\*-setup.exe | Select-Object -First 1
if (-not $setup) { throw 'Instalador nao encontrado' }
Start-Process $setup.FullName -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CURRENTUSER' -Wait

$pasta = "$env:LOCALAPPDATA\Programs\Cronos Edital"
$app = Start-Process "$pasta\cronos_edital.exe" -WorkingDirectory $pasta -PassThru
Start-Sleep -Seconds 30
if ($app.HasExited) { throw "O app fechou sozinho (codigo $($app.ExitCode))" }
$banco = "$env:APPDATA\com.cronosedital\Cronos Edital\databases\cronos_edital.db"
if (-not (Test-Path $banco)) {
  Get-ChildItem -Recurse "$env:APPDATA\com.cronosedital" -ErrorAction SilentlyContinue
  throw "Banco nao foi criado em $banco"
}
Stop-Process -Id $app.Id -Force
Start-Process "$pasta\unins000.exe" -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES' -Wait
Write-Host 'Instalacao, abertura, banco e desinstalacao: OK'
