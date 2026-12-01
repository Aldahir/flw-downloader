-- Account deactivation and removal, data requests, login lock, newsletter cancellation and email retries.
ALTER TABLE users
  ADD COLUMN status ENUM('active','deactivated') NOT NULL DEFAULT 'active',
  ADD COLUMN deactivated_at DATETIME(3) NULL;

-- What is kept, without personal data, so reports stay complete after an account is removed.
CREATE TABLE deleted_accounts (
  id CHAR(12) NOT NULL PRIMARY KEY,
  created_month CHAR(7) NOT NULL,
  deleted_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  last_plan VARCHAR(20) NOT NULL,
  stats JSON NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Payments are never deleted: removing an account only breaks the link to the person.
ALTER TABLE payment_requests DROP FOREIGN KEY fk_pay_user;
ALTER TABLE payment_requests
  MODIFY user_id CHAR(12) NULL,
  MODIFY status ENUM('pending','approved','rejected','cancelled') NOT NULL DEFAULT 'pending',
  ADD COLUMN former_account CHAR(12) NULL;
ALTER TABLE payment_requests ADD CONSTRAINT fk_pay_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL;

CREATE TABLE account_requests (
  id CHAR(12) NOT NULL PRIMARY KEY,
  user_id CHAR(12) NULL,
  kind ENUM('deletion','export') NOT NULL,
  status ENUM('pending','done','cancelled','failed') NOT NULL DEFAULT 'pending',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  done_at DATETIME(3) NULL,
  expires_at DATETIME(3) NULL,
  INDEX (user_id, kind, status), INDEX (kind, status, created_at),
  CONSTRAINT fk_accreq_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- id = keyed hash of the email typed (never the email itself)
CREATE TABLE login_locks (
  id CHAR(64) NOT NULL PRIMARY KEY,
  fails INT NOT NULL DEFAULT 0,
  level INT NOT NULL DEFAULT 0,
  until_ms BIGINT NOT NULL DEFAULT 0,
  updated_ms BIGINT NOT NULL DEFAULT 0,
  INDEX (updated_ms)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

ALTER TABLE newsletter_subscribers ADD COLUMN token CHAR(32) NULL, ADD UNIQUE INDEX idx_news_token (token);

ALTER TABLE mail_log
  ADD COLUMN data JSON NULL,
  ADD COLUMN attempts INT NOT NULL DEFAULT 0,
  ADD COLUMN retry TINYINT(1) NOT NULL DEFAULT 0,
  ADD INDEX idx_mail_retry (retry);
