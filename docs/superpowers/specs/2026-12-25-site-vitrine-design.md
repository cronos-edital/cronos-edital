# Site do Cronos Edital: vitrine de uma tela

Data: 2026-12-25. Alvo: repositório `cronos-edital/cronos-edital.github.io`, arquivo `index.html`.

## Intenção

O site atual não chama atenção, não prende o visitante e cansa pela rolagem.
O visitante deve entender o app e baixar sem precisar rolar.

## Objetivos

- No computador (a partir de 1024 x 640), a página inteira cabe na janela.
- Telas reais do app aparecem logo na abertura.
- O botão de baixar o APK fica sempre visível.

## Fora do escopo

- Versão web do app (PWA), formulário de contato, medição de visitas.
- Framework ou etapa de build: continua um `index.html` estático.
- Link do AppImage Linux, até existir uma release com o arquivo.

## Falharia se

- a informação sumisse atrás de cliques a ponto de o visitante não achar o download ou a privacidade;
- o movimento passasse sozinho, sem controle do visitante;
- o texto prometesse algo que o app não faz.

## Abordagens consideradas

| Abordagem | Ganho | Custo |
|---|---|---|
| A. Vitrine de uma tela, com abas (**escolhida**) | Sem rolagem; o visitante controla o que vê | Pouco texto visível |
| B. Página curta em três blocos | Formato familiar, melhor para busca | Ainda exige rolar |
| C. Tour animado | Mais chamativo | Ritmo imposto ao visitante |

## Desenho

```
┌ [ícone] Cronos Edital      Instalar · Privacidade · GitHub ┐
│                                                            │
│  Seu edital vira                        ┌────────────┐     │
│  plano de estudo.                       │  tela do   │     │
│  Gratuito, sem anúncios, offline.       │  app na    │     │
│                                         │  moldura   │     │
│  [ Baixar APK ]  v1.3.0 · 68 MB         │  de        │     │
│                                         │  celular   │     │
│  (Edital)(Cronograma)(Cronômetro)(Revisão)  └────────┘     │
│  Uma frase sobre a aba escolhida.                          │
└────────────────────────────────────────────────────────────┘
```

- Trocar de aba troca a tela do app e a frase, com transição curta. Sem troca automática.
- "Instalar" abre um painel com os quatro passos e o SHA-256.
- O painel reúne também "sem conta", "dados no aparelho" e "código aberto (MIT)".
- Privacidade e Termos continuam sendo `privacidade.html` e `termos.html`; o app aponta para eles.
- Cores e fontes atuais: fundo escuro, laranja, Sora e IBM Plex Sans.
- No celular: título, botão, tela e abas em coluna. Uma rolagem curta é aceitável.
- Abas acessíveis por teclado; animação desligada com `prefers-reduced-motion`.
- Metadados de compartilhamento (Open Graph) com imagem própria.

## Restrições

- Versão, tamanho, link e SHA-256 continuam vindo de `version.json`, que o
  workflow de release atualiza. Sem o arquivo, o botão usa o link da última release.
- O workflow sobrescreve `version.json` e `app/`. Não altera `index.html`.

## A critério de quem constrói

- Telas do app: capturadas do app real, com um concurso de exemplo fictício, sem dados pessoais.
- Textos das abas, espaçamentos e tempo de transição.
