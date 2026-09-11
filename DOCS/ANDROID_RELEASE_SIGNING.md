# Assinatura Android de produção

Este projeto não deve usar a chave de debug em builds `release`.

A configuração de produção aceita as credenciais por variáveis de ambiente no CI e por `android/key.properties` em builds locais. O keystore nunca deve ser versionado.

## 1. Escolha da chave

Se o aplicativo já foi publicado, reutilize a chave de upload/produção correspondente ao aplicativo publicado. Não gere uma chave nova sem confirmar a estratégia de assinatura existente, pois a identidade de assinatura é usada nas atualizações do Android.

Para um aplicativo ainda não publicado, crie uma chave dedicada de upload. Com Google Play, prefira Play App Signing e use esta chave como upload key.

Exemplo:

```bash
keytool -genkeypair -v -keystore upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Guarde o arquivo e as senhas em local seguro e mantenha backup fora do repositório.

## 2. GitHub Actions

Em **Settings > Secrets and variables > Actions**, cadastre os seguintes Repository Secrets:

- `ANDROID_KEYSTORE_BASE64`: conteúdo Base64 do arquivo `upload-keystore.jks`.
- `ANDROID_KEYSTORE_PASSWORD`: senha do keystore.
- `ANDROID_KEY_ALIAS`: alias da chave, por exemplo `upload`.
- `ANDROID_KEY_PASSWORD`: senha da chave.

No Windows PowerShell, o Base64 pode ser gerado com:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks")) | Set-Content -NoNewline keystore-base64.txt
```

Copie o conteúdo de `keystore-base64.txt` para o secret `ANDROID_KEYSTORE_BASE64` e depois apague o arquivo local se ele não for mais necessário.

## 3. Fingerprint esperado

Obtenha o SHA-256 do certificado:

```bash
keytool -list -v -keystore upload-keystore.jks -alias upload
```

Copie o valor `SHA256` do certificado e cadastre `ANDROID_RELEASE_CERT_SHA256` em **Settings > Secrets and variables > Actions**.

O local preferencial é **Variables > Repository variables**, pois o fingerprint do certificado é público. Por compatibilidade operacional, o workflow também aceita o mesmo nome em **Secrets > Repository secrets** caso já tenha sido cadastrado dessa forma. Se ambos existirem, a Repository Variable tem prioridade.

O pipeline compara esse fingerprint com o keystore antes do build e com o APK depois do build.

## 4. Build local de release

Mantenha o keystore em `android/app/upload-keystore.jks` e crie localmente `android/key.properties`:

```properties
storePassword=SUA_SENHA_DO_KEYSTORE
keyPassword=SUA_SENHA_DA_CHAVE
keyAlias=upload
storeFile=upload-keystore.jks
```

Os arquivos `android/key.properties`, `*.jks` e `*.keystore` já são ignorados por `android/.gitignore`.

Depois execute:

```bash
flutter build apk --release
flutter build appbundle --release
```

Sem uma configuração de assinatura válida, um build `release` deve falhar em vez de usar a chave de debug.

## 5. Saída do CI

O workflow gera e valida:

- `app-release.apk` para instalação direta;
- um `.aab` para publicação no Google Play;
- `SHA256SUMS.txt` com checksums dos artefatos.

O APK é verificado com `apksigner` e só é publicado como artifact se o certificado corresponder a `ANDROID_RELEASE_CERT_SHA256`.
