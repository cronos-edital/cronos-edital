# Distribuição Windows

Instalador `cronos-edital-vX.Y.Z-windows-x64-setup.exe`, publicado no GitHub
Releases junto do APK e do AppImage. Instala por usuário, sem administrador.

## Como é gerado

- `tool/windows/build_installer.ps1`: `flutter build windows`, copia o runtime
  do Visual C++ e compila `windows/installer/cronos-edital.iss` (Inno Setup 6).
- `tool/windows/smoke_test.ps1`: instala, abre o app, confere o banco e
  desinstala. Roda no CI e no release.

## Dados do app

`%APPDATA%\com.cronosedital\Cronos Edital\`. Esse caminho vem de `CompanyName`
e `ProductName` em `windows/runner/Runner.rc`: não mude. Desinstalar não apaga
os dados.

## Limitações

- O instalador não é assinado: o SmartScreen avisa "O Windows protegeu o
  computador". Use "Mais informações" e "Executar assim mesmo".
- Sem atualização automática: instale a versão nova por cima.
- Só x64.
