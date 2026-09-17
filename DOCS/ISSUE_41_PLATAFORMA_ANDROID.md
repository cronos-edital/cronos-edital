# Issue #41 — plataforma suportada

## Decisão

O projeto Cronos Edital Platform será distribuído e validado somente para Android.

Web, iOS, Linux, macOS e Windows não fazem parte do produto suportado e não serão usados em desenvolvimento, CI, release ou distribuição.

## Matriz de suporte

| Plataforma | Situação | Build e testes |
| --- | --- | --- |
| Android | Suportada | Obrigatórios no CI e no release |
| Web | Retirada do suporte | Não executar |
| iOS | Retirada do suporte | Não executar |
| Linux | Não suportada | Não executar |
| macOS | Não suportada | Não executar |
| Windows | Não suportada | Não executar |

## Critérios de aceite revisados

- [x] Android permanece como única plataforma suportada.
- [x] Web é explicitamente retirada do suporte; não haverá build nem smoke test Web.
- [x] iOS é explicitamente retirado do suporte; não haverá pipeline em runner macOS.
- [x] Plataformas desktop são explicitamente retiradas do suporte.
- [x] Falhas de análise, testes ou build Android bloqueiam o CI ou release Android correspondente.
- [x] Matriz de suporte está documentada neste arquivo.

## Escopo operacional

O CI deve validar somente o projeto Android e os testes Flutter compatíveis com essa decisão. O release deve gerar somente artefatos Android, conforme documentação de release existente.

Não adicionar secrets, runners, builds ou smoke tests para Web, iOS ou desktop.
