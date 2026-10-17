INSERT INTO usuarios (id, nome, email, senha_hash, senha_salt, papel, plano_dias, ativo, criado_em)
VALUES (7, 'Ana Oliveira', 'ana@example.com', 'hash-exemplo', 'salt-exemplo', 'USUARIO', 30, TRUE, '2026-10-16 12:34:56.123456+00');
INSERT INTO dispositivos (id, usuario_id, device_hash, criado_em, liberado)
VALUES (9, 7, 'device-hash-exemplo', '2026-10-16 12:35:00+00', FALSE);
INSERT INTO licencas (id, usuario_id, dispositivo_id, codigo, plano_dias, emitido_em, valido_ate, ativa)
VALUES (3, 7, 9, 'licenca-assinada-exemplo', 30, '2026-10-16 12:36:00+00', '2026-11-15 12:36:00+00', TRUE);
INSERT INTO sessoes (token_hash, usuario_id, expira_em)
VALUES ('sessao-hash-exemplo', 7, '2026-10-17 12:00:00+00');
INSERT INTO configuracoes_site (chave, valor) VALUES ('titulo', 'Cronos Edital');
INSERT INTO editais (id, titulo, pasta, arquivo, imagem, premium)
VALUES ('edital-um', 'Edital Público', 'editais', 'arquivo.json', '', TRUE);
INSERT INTO notificacoes_editais (id, usuario_id, dispositivo_id, edital_id, titulo, orgao)
VALUES (4, 7, 9, 'edital-um', 'Novo edital', 'Órgão A');
INSERT INTO leads_marketing (id, nome, email, whatsapp, origem)
VALUES (5, 'Ana Oliveira', 'ana@example.com', '11999999999', 'site');
INSERT INTO editais_candidatos (id, titulo, link_fonte, fonte, edital_id)
VALUES (6, 'Candidato', 'https://example.com/edital', 'fonte', 'edital-um');
INSERT INTO uso_premium_gratuito (device_code, mes_referencia, edital_id)
VALUES ('device-um', '2026-10', 'edital-um');
