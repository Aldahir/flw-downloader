CREATE DATABASE IF NOT EXISTS flw_downloader CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE flw_downloader;

CREATE TABLE IF NOT EXISTS users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(120) NOT NULL,
    email VARCHAR(160) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS api_keys (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    token_id VARCHAR(64) NOT NULL UNIQUE,
    label VARCHAR(120) DEFAULT 'Chave Principal',
    token_hash VARCHAR(255) NOT NULL,
    expires_at DATETIME NOT NULL,
    is_revoked TINYINT(1) NOT NULL DEFAULT 0,
    last_used_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_api_keys_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS download_jobs (
    id VARCHAR(64) PRIMARY KEY,
    user_id INT NULL,
    url TEXT NULL,
    title VARCHAR(255) NULL,
    format_id VARCHAR(120) NULL,
    status VARCHAR(32) NOT NULL DEFAULT 'queued',
    percent DOUBLE NOT NULL DEFAULT 0,
    speed VARCHAR(64) NOT NULL DEFAULT '',
    eta VARCHAR(64) NOT NULL DEFAULT '',
    filename VARCHAR(255) NULL,
    files_json TEXT NULL,
    file_path VARCHAR(512) NULL,
    folder VARCHAR(512) NULL,
    error TEXT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_download_jobs_user_created (user_id, created_at),
    CONSTRAINT fk_download_jobs_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS contact_messages (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    kind VARCHAR(32) NOT NULL,
    name VARCHAR(120) NOT NULL,
    email VARCHAR(160) NOT NULL,
    subject VARCHAR(200) NOT NULL,
    message TEXT NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_contact_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

-- Códigos de reposição de palavra-passe (um por conta, expiram em 15 minutos)
CREATE TABLE IF NOT EXISTS password_resets (
    user_id INT PRIMARY KEY,
    code_hash VARCHAR(255) NOT NULL,
    expires_at DATETIME NOT NULL,
    attempts INT NOT NULL DEFAULT 0,
    CONSTRAINT fk_resets_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

-- Registo de todos os emails (partilhado com a app web)
CREATE TABLE IF NOT EXISTS mail_log (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    to_email VARCHAR(200) NOT NULL,
    template VARCHAR(60) NOT NULL,
    subject VARCHAR(255) NOT NULL,
    sent TINYINT(1) NOT NULL DEFAULT 0,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
);
