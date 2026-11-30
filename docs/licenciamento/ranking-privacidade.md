# Ranking por concurso: revisão de privacidade (#38)

Rascunho do agente em 30/11/2026. Exige aprovação do responsável antes de qualquer código.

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

Antes de implementar: aprovar esta tabela, atualizar a política de privacidade, definir a
proteção contra pontuação forjada (os números nascem no aparelho) e o custo do backend.
