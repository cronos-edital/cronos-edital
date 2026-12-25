# Distribuição Linux (AppImage)

O Cronos Edital é distribuído para Linux x86_64 como um AppImage, publicado no
GitHub Releases junto com o APK (`cronos-edital-vX.Y.Z-x86_64.AppImage`).
O AppImage é um arquivo único: não precisa de instalação, root nem gerenciador
de pacotes. Basta torná-lo executável e rodar.

    chmod +x cronos-edital-vX.Y.Z-x86_64.AppImage
    ./cronos-edital-vX.Y.Z-x86_64.AppImage

Conferir a integridade com o `SHA256SUMS.txt` publicado no mesmo release:

    sha256sum -c SHA256SUMS.txt --ignore-missing

## Não atualiza sozinho

O AppImage não tem atualização automática. Quem quiser a versão nova baixa o
novo arquivo no GitHub Releases.

## Como é gerado

- `tool/linux/build_appimage.sh`: roda `flutter build linux --release`, monta o
  AppDir (`AppRun`, `cronos-edital.desktop`, `cronos-edital.png`) e empacota com
  `appimagetool`. A versão vem do `pubspec.yaml`, a mesma do APK.
- `appimagetool` é baixado com SHA256 fixado no script. Se o upstream mudar o
  arquivo, o build para. Para atualizar, confira o binário novo e troque o hash.
- `.github/workflows/release.yml`: instala as dependências GTK/GStreamer, gera o
  AppImage, confirma o conteúdo (`--appimage-extract`) e publica o arquivo e o
  checksum junto com o APK. Se o AppImage falhar, o release inteiro não é
  publicado.
- `.github/workflows/ci.yml`: compila `flutter build linux --release` em todo
  push e pull request, para detectar quebras antes do release.

## Dados do app

- Binário: `cronos_edital`
- Application ID (GTK): `com.cronosedital.app`
- Banco local: SQLite nativo via `sqflite_common_ffi`, configurado em
  `lib/db/database_helper.dart` quando a plataforma é Linux.
- Local do banco: pasta de dados do usuário
  (`~/.local/share/com.cronosedital.app/databases/`).

## Limitações conhecidas

- Só x86_64. Sem build para ARM.
- Sem atualização automática (ver acima).
- Não há assinatura do AppImage. A integridade depende do SHA256SUMS publicado
  no mesmo release.
