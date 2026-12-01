# Metadados do catálogo Premium (#48)

`php/bin/build_catalog.php` agora limpa os registros antes de assinar: remove a marca de
terceiro de descrições e tags, apaga linhas de `=` e o rótulo de ficha em `banca` e `cargo`,
deriva órgão e título da descrição e falha, citando o `id`, se algum item continuar sem eles.

Conferido em 30/11/2026 contra o catálogo publicado: os 116 itens passam, sem menção à marca.

Pendente: gerar com a chave privada real, publicar na HostGator e então incluir um teste que
valide o catálogo publicado com a chave pública fixa do app. A lista
`/api/editais-premium-gratis` (itens `legado`, sem cargo, banca ou imagem) vem do banco de
produção e não é alterada pelo gerador.
