-- 006_schedule.sql
ALTER TABLE assessments
  ADD COLUMN starts_at TIMESTAMPTZ,
  ADD COLUMN ends_at   TIMESTAMPTZ,
  ADD CONSTRAINT assessments_window_valid CHECK (starts_at IS NULL OR ends_at IS NULL OR ends_at > starts_at);
