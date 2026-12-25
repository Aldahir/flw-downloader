-- Accounts are activated with a code sent by email (existing accounts stay active).
ALTER TABLE users MODIFY status ENUM('active','deactivated','pending') NOT NULL DEFAULT 'active';

CREATE TABLE activation_codes (
  user_id CHAR(12) NOT NULL PRIMARY KEY,
  code_hash CHAR(64) NOT NULL,
  attempts INT NOT NULL DEFAULT 0,
  expires_ms BIGINT NOT NULL,
  CONSTRAINT fk_activation_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Messages from the contact page.
CREATE TABLE tickets (
  id CHAR(8) NOT NULL PRIMARY KEY,
  user_id CHAR(12) NULL,
  kind ENUM('contact','complaint','refund') NOT NULL,
  name VARCHAR(60) NOT NULL,
  email VARCHAR(200) NOT NULL,
  subject VARCHAR(120) NOT NULL,
  message TEXT NOT NULL,
  payment_reference VARCHAR(20) NULL,
  status ENUM('open','closed') NOT NULL DEFAULT 'open',
  reply TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  closed_at DATETIME(3) NULL,
  INDEX (status, created_at), INDEX (email),
  CONSTRAINT fk_ticket_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Optional day and month (no year), and whether to receive season's greetings.
ALTER TABLE user_settings ADD COLUMN birthday CHAR(5) NULL, ADD COLUMN greetings TINYINT(1) NOT NULL DEFAULT 0;

-- So each greeting goes out once a year.
CREATE TABLE greetings_sent (
  user_id CHAR(12) NOT NULL,
  kind VARCHAR(12) NOT NULL,
  year SMALLINT NOT NULL,
  PRIMARY KEY (user_id, kind, year),
  CONSTRAINT fk_greet_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Announcements sent by the team.
CREATE TABLE campaigns (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  template VARCHAR(60) NOT NULL,
  recipients INT NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
