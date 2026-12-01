# Completude do buscador (#40)

Decisão do agente em 30/11/2026, por delegação do responsável.

- **Banca:** preenchida na aprovação do candidato quando o título ou o resumo citam exatamente
  uma banca conhecida (`BancaDetector`). Ambíguo ou desconhecido fica vazio, e a edição manual
  continua prevalecendo.
- **Conteúdo programático:** não extrair PDF automaticamente. Os formatos variam por banca e um
  erro de extração viraria plano de estudo errado. Continua manual, na tela de edição, até
  existir uma fonte estruturada.
