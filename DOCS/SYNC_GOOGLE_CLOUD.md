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
4. **Credenciais → Criar credenciais → ID do cliente OAuth** (uma vez só):
   - Tipo: **App para computador** (Desktop app). O mesmo ID serve para Android e desktop,
     porque o login volta por `http://127.0.0.1`. Não precisa de SHA-1 nem de keystore.
5. Envie ao desenvolvedor o **ID do cliente** e o **client secret** (apps para computador não os tratam como segredo) (o ID termina em
   `.apps.googleusercontent.com`). Eles entram no build por `--dart-define=GOOGLE_CLIENT_ID=...`
   e `--dart-define=GOOGLE_CLIENT_SECRET=...`. **Não envie** keystore nem senhas.
