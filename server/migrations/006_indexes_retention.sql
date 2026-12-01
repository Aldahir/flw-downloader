-- Indexes for frequent queries and for the daily clean-up of old personal data (server/retention.js).
-- "current subscription" = latest row per user (ORDER BY id DESC LIMIT 1)
ALTER TABLE subscriptions ADD INDEX idx_subs_user_latest (user_id, id);
-- clean-up by age, and removing an address's emails when its account is deleted
ALTER TABLE mail_log ADD INDEX idx_mail_created (created_at), ADD INDEX idx_mail_to (to_email);
ALTER TABLE login_events ADD INDEX idx_login_at (at);
ALTER TABLE qr_scans ADD INDEX idx_scans_at (at);
