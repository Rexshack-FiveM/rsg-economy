-- Only needed with Config.AutoDatabase = false: the new column of rsg-economy 1.3.0.
ALTER TABLE rsg_economy_history ADD COLUMN held BIGINT NOT NULL DEFAULT 0;
