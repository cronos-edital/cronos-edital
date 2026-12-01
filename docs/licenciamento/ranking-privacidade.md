# Ranking por concurso: revisão de privacidade (#38)

Revisão do agente de 30/11/2026, implementada em 01/12/2026. O recurso está **desligado** no
servidor (`CRONOS_RANKING_ENABLED`): nenhum dado sai do aparelho antes de o responsável aprovar
esta tabela e ligar.

| Tema | Proposta |
|---|---|
| Dados que saem do aparelho | apelido escolhido pelo usuário, identificador do concurso, minutos estudados e acertos em simulados, por semana |
| Nunca sai | nome, e-mail, matérias, anotações, questões, horários de sessão, código do aparelho |
| Identificador | aleatório, próprio do ranking, sem ligação visível com a licença |
| Consentimento | opt-in em tela própria, desligado por padrão, com a lista acima |
| Base legal | consentimento (LGPD, art. 7º, I) |
| Retenção | 12 semanas; agregados anteriores são apagados |
| Saída | botão que apaga no servidor todos os registros do identificador |
| Anonimato | ranking só aparece com 10 ou mais participantes no concurso |
| Menores | participação restrita a maiores de 18 anos |

## Como foi implementado

- O token da licença vai no envio e na consulta só para provar o Premium; não é gravado.
- O banco guarda o hash do identificador, nunca o identificador.
- Apelido de 3 a 24 caracteres, sem `@` nem seis dígitos seguidos.
- Anti-fraude: tetos semanais de 6.720 minutos e 2.000 questões. Os números nascem no aparelho,
  então pontuação forjada abaixo do teto **não** é detectada.
- Os registros antigos são apagados quando chega um novo envio.
- Sair não exige licença; o app só esquece o identificador depois que o servidor confirma.
- Quem desinstala o app sem sair perde o identificador; os registros somem em 12 semanas.

Para ligar: aprovar a tabela, criar a tabela do banco e definir a variável
(`tool/licenciadora/deploy/README.md`). A política de privacidade publica a seção do ranking junto.
