-- Emails about the end of a plan are sent once per subscription period (server/plan-expiry.js).
ALTER TABLE subscriptions
  ADD COLUMN expiring_mail_at DATETIME(3) NULL,
  ADD COLUMN expired_mail_at DATETIME(3) NULL;
