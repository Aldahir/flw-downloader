-- Daily download allowance of the free plan (server/download-limits.js): how many downloads were
-- started today and how many of them used the one high-quality download of the day.
-- "subject" is "u:<user id>" for an account, or "ip:<keyed hash of the IP>" for a visitor without one
-- (the IP itself is never stored).
CREATE TABLE download_usage (
  subject VARCHAR(80) NOT NULL,
  day DATE NOT NULL,
  downloads INT NOT NULL DEFAULT 0,
  hq INT NOT NULL DEFAULT 0,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (subject, day),
  INDEX (day)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
