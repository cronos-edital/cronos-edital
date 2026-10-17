-- Conversion of BancoLicencas._inicializar from PostgreSQL to MySQL 8/MariaDB.
-- Apply to an empty database only. Validate live Neon schema before migration.
SET time_zone = '+00:00';

CREATE TABLE usuarios (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  nome TEXT NOT NULL,
  email VARCHAR(255) COLLATE utf8mb4_bin NOT NULL UNIQUE,
  senha_hash TEXT NOT NULL,
  senha_salt TEXT NOT NULL,
  papel VARCHAR(7) NOT NULL,
  plano_dias INT NULL,
  ativo BOOLEAN NOT NULL DEFAULT TRUE,
  criado_em DATETIME(6) NOT NULL,
  CONSTRAINT usuarios_papel_check CHECK (papel IN ('ADMIN', 'USUARIO'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE dispositivos (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  usuario_id BIGINT NOT NULL UNIQUE,
  device_hash VARCHAR(255) COLLATE utf8mb4_bin NOT NULL UNIQUE,
  criado_em DATETIME(6) NOT NULL,
  liberado BOOLEAN NOT NULL DEFAULT FALSE,
  CONSTRAINT dispositivos_usuario_fk FOREIGN KEY (usuario_id) REFERENCES usuarios(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE licencas (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  usuario_id BIGINT NOT NULL,
  dispositivo_id BIGINT NOT NULL,
  codigo MEDIUMTEXT NOT NULL,
  plano_dias INT NULL,
  emitido_em DATETIME(6) NOT NULL,
  valido_ate DATETIME(6) NULL,
  ativa BOOLEAN NOT NULL DEFAULT TRUE,
  KEY licencas_usuario_ativa_idx (usuario_id, ativa),
  KEY licencas_dispositivo_idx (dispositivo_id),
  CONSTRAINT licencas_usuario_fk FOREIGN KEY (usuario_id) REFERENCES usuarios(id),
  CONSTRAINT licencas_dispositivo_fk FOREIGN KEY (dispositivo_id) REFERENCES dispositivos(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE sessoes (
  token_hash VARCHAR(255) COLLATE utf8mb4_bin NOT NULL PRIMARY KEY,
  usuario_id BIGINT NOT NULL,
  expira_em DATETIME(6) NOT NULL,
  KEY sessoes_expira_em_idx (expira_em),
  CONSTRAINT sessoes_usuario_fk FOREIGN KEY (usuario_id) REFERENCES usuarios(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE configuracoes_site (
  chave VARCHAR(255) COLLATE utf8mb4_bin NOT NULL PRIMARY KEY,
  valor TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE editais (
  id VARCHAR(255) COLLATE utf8mb4_bin NOT NULL PRIMARY KEY,
  titulo TEXT NOT NULL,
  orgao TEXT NOT NULL,
  banca TEXT NOT NULL,
  cargo TEXT NOT NULL,
  ano TEXT NOT NULL,
  descricao TEXT NOT NULL,
  pasta TEXT NOT NULL,
  arquivo TEXT NOT NULL,
  imagem TEXT NOT NULL,
  premium BOOLEAN NOT NULL DEFAULT FALSE,
  criado_em DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  salario TEXT NOT NULL,
  materias TEXT NOT NULL,
  KEY editais_premium_idx (premium)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE notificacoes_editais (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  usuario_id BIGINT NOT NULL,
  dispositivo_id BIGINT NOT NULL,
  edital_id VARCHAR(255) COLLATE utf8mb4_bin NOT NULL,
  titulo TEXT NOT NULL,
  orgao TEXT NOT NULL,
  criado_em DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  lido_em DATETIME(6) NULL,
  KEY notificacoes_editais_dispositivo_criado_idx (dispositivo_id, criado_em DESC),
  KEY notificacoes_editais_nao_lidas_idx (dispositivo_id, lido_em),
  KEY notificacoes_editais_usuario_idx (usuario_id),
  CONSTRAINT notificacoes_usuario_fk FOREIGN KEY (usuario_id) REFERENCES usuarios(id),
  CONSTRAINT notificacoes_dispositivo_fk FOREIGN KEY (dispositivo_id) REFERENCES dispositivos(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE leads_marketing (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  nome TEXT NOT NULL,
  email TEXT NOT NULL,
  whatsapp TEXT NOT NULL,
  origem TEXT NOT NULL,
  criado_em DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  KEY leads_marketing_criado_em_idx (criado_em DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE editais_candidatos (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  titulo TEXT NOT NULL,
  resumo TEXT NOT NULL,
  link_fonte VARCHAR(768) COLLATE utf8mb4_bin NOT NULL,
  fonte TEXT NOT NULL,
  publicado_em TEXT NOT NULL,
  status VARCHAR(32) NOT NULL DEFAULT 'pendente',
  edital_id VARCHAR(255) COLLATE utf8mb4_bin NULL,
  criado_em DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  revisado_em DATETIME(6) NULL,
  cargo TEXT NOT NULL,
  salario TEXT NOT NULL,
  UNIQUE KEY editais_candidatos_link_fonte_uniq (link_fonte),
  KEY editais_candidatos_status_idx (status, criado_em DESC),
  KEY editais_candidatos_edital_idx (edital_id),
  CONSTRAINT editais_candidatos_edital_fk FOREIGN KEY (edital_id) REFERENCES editais(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE uso_premium_gratuito (
  device_code VARCHAR(255) COLLATE utf8mb4_bin NOT NULL,
  mes_referencia CHAR(7) NOT NULL,
  edital_id VARCHAR(255) COLLATE utf8mb4_bin NOT NULL,
  criado_em DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (device_code, mes_referencia, edital_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
