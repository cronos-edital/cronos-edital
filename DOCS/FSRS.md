# Repetição espaçada: FSRS-6 e SM-2

Issues: #73 (motor FSRS), #74 (log de revisões), #75 (otimizador).

## Onde está o código

- `lib/srs/fsrs.dart`: porte em Dart puro do agendador FSRS-6 do
  [py-fsrs](https://github.com/open-spaced-repetition/py-fsrs) 6.3.4 (MIT).
  Sem `dart:io` e sem dependências.
- `lib/srs/srs_config.dart`: configuração (algoritmo, retenção desejada,
  intervalo máximo, parâmetros otimizados). Salva em SharedPreferences na
  chave `srs_config_v1`.
- `lib/flashcards_srs.dart`: `reviewSrs()` escolhe SM-2 ou FSRS. O FSRS
  guarda o estado em `card.srs.fsrs` e mantém atualizados os campos comuns
  (`status`, `interval`, `nextReview`, `reviews`, `lapses`, `lastReview`).
  O `ease` do SM-2 nunca é apagado, então dá para trocar de algoritmo sem
  perder dados.
- `lib/srs/revlog.dart`: entradas ricas no log (`ct_flashcard_log`),
  migração SM-2 → FSRS, retenção real e projeção de carga para a Agenda.
- `lib/srs/fsrs_otimizador.dart`: otimizador local de parâmetros.
- `lib/telas/tela_configuracoes_srs.dart`: tela de configuração
  (Flashcards → ícone de ajustes).

## Plataformas (Android, web e desktop)

O antigo `flashcards.js` do desktop não existe mais: o desktop é o build
Flutter (Linux/Windows/macOS) deste mesmo repositório. Todas as plataformas
compilam `lib/srs/fsrs.dart`, então a paridade é garantida pelo próprio
código compartilhado. A paridade com a implementação de referência é
garantida pelos vetores em `test/fixtures/fsrs_vectors.json`, gerados por
`tool/fsrs/gerar_vetores_referencia.py` com o py-fsrs:

    python3 -m venv /tmp/fsrs && /tmp/fsrs/bin/pip install fsrs==6.3.4
    /tmp/fsrs/bin/python tool/fsrs/gerar_vetores_referencia.py test/fixtures/fsrs_vectors.json

`test/srs/fsrs_test.dart` compara estabilidade, dificuldade, estado, passo,
data de vencimento e retrievability com tolerância de 1e-9.

## Padrões

- Instalação nova (sem flashcards): FSRS.
- Instalação existente com cards: continua no SM-2 até o usuário escolher.
  Ao trocar, use "Recalcular cards pelo histórico" para reconstruir o
  estado pelo log; cards sem histórico usam conversão aproximada
  (`estadoFsrsInicialDeSm2`).
- Baralho pode sobrescrever o algoritmo (`deck.srsAlgoritmo`).
- Retenção desejada: 70–97% (padrão 90%). Intervalo máximo configurável.
- Passos de aprendizado: 1 min e 10 min; reaprendizado: 10 min (padrão
  py-fsrs). Fuzz ativado nas revisões reais e desligado nas previsões dos
  botões.

## Log de revisões (#74)

Cada resposta grava, além dos campos antigos, `rating` (1–4),
`algoritmo`, `estadoAnterior`, `intervaloAnterior`, `intervaloNovo`,
`diasDesdeUltima`, `stability`, `difficulty`, `duracaoMs` e `origem`.
A importação de `.apkg` lê a tabela `revlog` do Anki (descartando
reagendamentos manuais) e reconstrói o agendamento dos cards importados.

## Otimizador (#75)

Replay do histórico com os pesos candidatos, perda log-loss nas revisões
feitas ao menos 1 dia depois da anterior, gradiente por diferenças finitas,
Adam e regularização leve em direção aos pesos padrão. Exige 400+ revisões.
Só oferece aplicar quando a perda diminui; "Restaurar parâmetros padrão"
desfaz. Em plataformas nativas roda em isolate; na web cede o event loop a
cada passo.

É uma implementação mínima, não o `fsrs-optimizer` oficial (que usa
PyTorch e pré-treino dos pesos iniciais). Os resultados são parecidos em
dados sintéticos (teste em `test/srs/srs_integracao_test.dart`), mas não
idênticos aos do Anki.
