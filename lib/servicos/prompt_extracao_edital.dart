/// Prompt genérico para o usuário copiar e colar em alguma IA (ChatGPT,
/// Claude, Gemini etc.) junto com o PDF/texto do edital, pra gerar o JSON
/// que esta tela importa na etapa "Importar edital".
const String kPromptExtracaoEdital = '''
Você é um extrator de conteúdo programático de editais de concurso
público. Vou colar abaixo o texto (ou anexar o PDF) de um edital.
Extraia as matérias, tópicos e subtópicos do conteúdo programático e
devolva SOMENTE um JSON neste formato, sem texto antes ou depois:

{
  "materias": [
    {
      "nome": "Língua Portuguesa",
      "topicos": [
        {
          "nome": "Crase",
          "subtopicos": ["Casos obrigatórios", "Casos facultativos"]
        },
        { "nome": "Concordância verbal e nominal", "subtopicos": [] }
      ]
    }
  ]
}

Regras:
- Use os nomes dos temas principais do conteúdo programático como
  "materias" (ex.: "Língua Portuguesa", "Direito Administrativo",
  "Segurança da Informação").
- Cada subtema numerado dentro de uma matéria vira um "topico".
- Se um tópico tiver itens ainda mais detalhados, liste-os em
  "subtopicos"; senão deixe a lista vazia.
- Se o edital tiver uma parte comum a todos os cargos e uma parte
  específica do cargo que você quer estudar, inclua as duas, nessa
  ordem, dentro da mesma lista "materias".
- Não invente conteúdo que não está no edital.
- Responda só com o JSON, sem comentários, sem markdown, sem texto
  explicativo.

Texto/edital:
''';
