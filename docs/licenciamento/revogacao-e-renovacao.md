# Revogação e renovação de licença (#53)

Decisão do agente em 30/11/2026, por delegação do responsável.

`POST /api/licenca/status` procura a licença pelo próprio token, não pelo código do aparelho.

| Situação | `status` | Efeito no app |
|---|---|---|
| Licença ativa e dentro da validade | `ativa` | nada muda |
| Renovada para o mesmo aparelho | `substituida`, com `codigo` | troca pelo código novo, sem ação do cliente |
| Aparelho substituído ou conta desativada | `revogada` | remove a licença |
| Vencida | `expirada` | remove a licença |
| Token que o servidor não emitiu ou não guarda | `desconhecida` | nada muda |

Entrega do código novo: automática na consulta diária do app. Quem não conectar pode ativar o
código manualmente, copiado do painel. O código novo só é aceito se a assinatura e o código do
aparelho conferirem.

A rota precisa estar publicada na HostGator antes de distribuir o APK: sem confirmação por 30
dias o app suspende o Premium.
