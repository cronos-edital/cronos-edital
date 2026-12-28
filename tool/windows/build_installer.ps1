# Compila o app e gera o instalador. Rodar na raiz do repositorio, no Windows.
$ErrorActionPreference = 'Stop'

$linha = Select-String -Path pubspec.yaml -Pattern '^version:\s*(\d+\.\d+\.\d+)\+\d+'
if (-not $linha) { throw 'Versao nao encontrada no pubspec.yaml' }
$versao = $linha.Matches[0].Groups[1].Value

$defines = @()
if ($env:GOOGLE_CLIENT_ID) {
  $defines += "--dart-define=GOOGLE_CLIENT_ID=$($env:GOOGLE_CLIENT_ID)"
  $defines += "--dart-define=GOOGLE_CLIENT_SECRET=$($env:GOOGLE_CLIENT_SECRET)"
}
flutter build windows --release @defines
if ($LASTEXITCODE -ne 0) { throw 'flutter build windows falhou' }

# Runtime do Visual C++ junto do app: nem todo Windows ja tem.
$release = 'build\windows\x64\runner\Release'
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  Copy-Item "$env:SystemRoot\System32\$dll" $release -Force
}

$iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
if (-not (Test-Path $iscc)) {
  choco install innosetup -y --no-progress
  if ($LASTEXITCODE -ne 0) { throw 'Instalacao do Inno Setup falhou' }
}
& $iscc "/DAppVersion=$versao" 'windows\installer\cronos-edital.iss'
if ($LASTEXITCODE -ne 0) { throw 'ISCC falhou' }
