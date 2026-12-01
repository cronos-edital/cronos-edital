# Correção de discursivas por IA (#35)

Implementada em 01/12/2026 e **desligada** até o responsável ligar no servidor.
Decisões tomadas pelo agente:

| Tema | Decisão |
|---|---|
| Provedor | Anthropic, chamada só pelo backend; modelo em `CRONOS_CORRECTION_MODEL` (padrão `claude-opus-5-5`) |
| Chave | `ANTHROPIC_API_KEY` no `.env` do servidor; nunca no app nem no repositório |
| Limite | 10 correções por aparelho licenciado por mês (`CRONOS_CORRECTION_MONTHLY_LIMIT`); falha ou recusa não consome |
| Entrada | texto digitado: enunciado (até 5.000), resposta (50 a 15.000) e espelho opcional (até 8.000) |
| Retenção | o servidor não grava nem registra os textos |
| Aviso | "Estimativa gerada por IA. Não substitui a correção oficial da banca." |
| Acesso | licença Premium ativa, conferida pelo token; assinatura só pela Google Play não tem token e não acessa |

O contador mensal fica no cache em arquivo: `php artisan cache:clear` o zera.

A chamada usa HTTP direto em vez do SDK oficial em PHP, porque o pacote vem do
GitHub e a rede de desenvolvimento estava sem IPv4. Trocar pelo SDK quando
possível.

## Rotas

- `GET /api/premium/correcao` → `{"habilitada": bool, "limite": n}`
- `POST /api/premium/correcao` com `token`, `enunciado`, `resposta`, `criterios`

O botão no Banco de Questões só aparece quando `habilitada` é verdadeiro.

## Para ligar

Definir orçamento, criar a chave, conferir a política de privacidade publicada
(a seção da IA aparece junto com a variável) e definir
`CRONOS_CORRECTION_ENABLED=1`. Nunca foi chamada com chave real.

Fora do escopo desta versão: foto da resposta manuscrita.
