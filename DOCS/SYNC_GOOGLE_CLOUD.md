# Sincronização via Google Drive — configuração no Google Cloud

Feito uma vez pelo dono do app. Nada aqui é segredo: IDs de cliente OAuth de apps nativos podem
ficar no código.

1. Acesse https://console.cloud.google.com e crie um projeto (ex.: "Cronos Edital").
2. **APIs e serviços → Biblioteca →** "Google Drive API" → **Ativar**.
3. **Tela de consentimento OAuth** (Google Auth Platform):
   - Tipo de usuário: **Externo**.
   - Nome do app, e-mail de suporte e de contato.
   - **Escopos:** adicione apenas `.../auth/drive.appdata`.
   - Publique em **"Em produção"**. Em "Teste", o login expira a cada 7 dias. Como o escopo
     `drive.appdata` não é sensível, não exige verificação do Google.
4. **Credenciais → Criar credenciais → ID do cliente OAuth** (duas vezes):
   - **Android:** nome do pacote `com.cronosedital.app` e a
     impressão digital **SHA-1** da chave de release (`keytool -list -v -keystore <keystore>`).
     Se usar também builds de debug, crie outro ID com o SHA-1 da chave de debug.
   - **Computador (Desktop app):** sem campos extras.
5. Envie ao desenvolvedor, por qualquer canal, os dois **IDs de cliente** (terminam em
   `.apps.googleusercontent.com`). **Não envie** a chave do keystore nem senhas. O "client secret" do
   tipo Desktop, se aparecer, também não é segredo real, mas só será usado se o fluxo exigir.
