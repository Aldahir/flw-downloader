CREATE TABLE password_resets (
  id CHAR(32) NOT NULL PRIMARY KEY,
  user_id CHAR(12) NOT NULL,
  code_hash CHAR(64) NOT NULL,
  token_hash CHAR(64) NULL,
  attempts INT NOT NULL DEFAULT 0,
  expires_ms BIGINT NOT NULL,
  INDEX (user_id), UNIQUE INDEX (token_hash), INDEX (expires_ms),
  CONSTRAINT fk_reset_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- id = keyed hash of what is being counted (an email or a visitor), never the value itself
CREATE TABLE throttles (
  id CHAR(64) NOT NULL PRIMARY KEY,
  n INT NOT NULL DEFAULT 0,
  start_ms BIGINT NOT NULL DEFAULT 0,
  last_ms BIGINT NOT NULL DEFAULT 0,
  INDEX (last_ms)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

ALTER TABLE subscriptions ADD COLUMN storage_full_at DATETIME(3) NULL;
