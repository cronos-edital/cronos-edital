# Issue #31 — Licenciamento contra adulteração

## Modelo de ameaça e risco

O licenciamento atual é **client-side**, com licença assinada por Ed25519. Ele protege a autenticidade do código emitido, o vínculo ao fingerprint do dispositivo e a expiração, mas não pode impedir que um atacante com capacidade de modificar o APK remova o portão de licença ou altere o fluxo Dart.

- **Risco comercial:** alto para conteúdo premium e planos pagos.
- **Atacante esperado:** usuário com APK descompilado, root/modificação local ou engenharia reversa.
- **Fora do alcance offline:** revogação imediata, prova de instalação íntegra e enforcement contra patch do binário.
- **Proteções preservadas:** chave privada fora do app, chave pública somente para verificação, assinatura Ed25519, hash do dispositivo e validação de expiração.

A alteração do relógio também é tratada: o app registra o maior horário observado e rejeita retrocesso superior a cinco minutos. O armazenamento local continua sendo apenas um sinal, nunca uma autorização; a assinatura é revalidada a cada abertura.

## Estratégia offline/online

### Offline (política atual

O modo offline permanece disponível para licenças vitalícias e para instalações sem conectividade. A cada abertura, a assinatura, o `deviceHash`, a estrutura do payload, a expiração e o relógio são rechecados. Isso reduz fraude casual sem quebrar o uso legítimo offline.

### Online (recomendação para produção premium

Para planos recorrentes ou conteúdo de alto valor, adicionar um endpoint de ativação/heartbeat com:

1. nonce aleatório e resposta assinada pelo servidor;
2. vínculo da licença a uma conta e limite de dispositivos;
3. revogação server-side e janela curta de concessão offline;
4. armazenamento seguro do token de sessão e proteção contra replay;
5. bloqueio do conteúdo quando a concessão expirar, com período de tolerância documentado.

Essa etapa exige backend e não é simulada neste cliente.

## Proteções nativas avaliadas

- **Android — Play Integrity:** recomendado para builds distribuídos pelo Google Play. Deve ser validado no backend; um veredito recebido pelo cliente não é suficiente para autorizar premium.
- **iOS — App Attest/DeviceCheck:** recomendado para atestar instalações e reduzir abuso. A validação também deve ocorrer no backend, com rotação e revogação server-side.
- **Ofuscação:** usar `flutter build apk --release --obfuscate --split-debug-info=<diretório seguro>` sem distribuir os símbolos. Ofuscação aumenta o custo da engenharia reversa, mas não é uma fronteira de segurança.
- **Detecção básica de adulteração:** pode sinalizar assinatura do pacote, debugger/root e integridade do bundle, mas deve ser tratada como telemetria ou defesa em profundidade. Não substituir a assinatura nem um servidor.

## Testes

`test/licenca_policy_test.dart` cobre licença dentro do prazo, licença expirada, tolerância/recusa de retrocesso do relógio e código adulterado. O teste de licença válida exercita a política de validade; a aceitação criptográfica continua protegida pelo fluxo Ed25519 em produção.

## Política de decisão

- Licença assinada + dispositivo compatível + não expirada + relógio íntegro: liberar.
- Assinatura, payload, dispositivo ou expiração inválidos: bloquear.
- Retrocesso relevante do relógio: bloquear até o horário superar o maior horário observado.
- Sem rede: seguir offline somente dentro das regras acima; não inventar validade.
- Revogação e cobrança: responsabilidade do backend quando a estratégia online for implantada.
