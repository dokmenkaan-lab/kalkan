-- Kalkan PostgreSQL 16 Schema (KVKK & GDPR Privacy-by-Design)
-- Notice: NO raw audio, video or full conversation transcripts are ever stored.

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TYPE user_role AS ENUM ('protected_person', 'caregiver', 'admin');
CREATE TYPE neuro_profile_type AS ENUM (
  'autism',
  'down_syndrome',
  'intellectual_disability',
  'non_verbal',
  'epilepsy',
  'dementia_alzheimer',
  'elderly',
  'other'
);

CREATE TABLE users (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email             TEXT UNIQUE,
  phone_e164        TEXT UNIQUE,
  password_hash     TEXT NOT NULL,
  role              user_role NOT NULL DEFAULT 'protected_person',
  display_name      TEXT NOT NULL,
  preferred_lang    VARCHAR(8) NOT NULL DEFAULT 'tr',
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE protected_profiles (
  user_id                       UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  profile_type                  neuro_profile_type NOT NULL,
  sensory_vocalization_discount REAL NOT NULL DEFAULT 1.0 CHECK (sensory_vocalization_discount BETWEEN 0.3 AND 1.0),
  baseline_hr_bpm               SMALLINT NOT NULL DEFAULT 72,
  high_hr_threshold_bpm         SMALLINT NOT NULL DEFAULT 135,
  low_spo2_threshold_pct        SMALLINT NOT NULL DEFAULT 90,
  night_mode_start_hour         SMALLINT NOT NULL DEFAULT 22,
  night_mode_end_hour           SMALLINT NOT NULL DEFAULT 7,
  -- Encrypted emergency card JSON (blood type, allergies, calming instructions)
  emergency_card_enc            BYTEA,
  qr_public_token               VARCHAR(64) UNIQUE
);

CREATE TABLE caregiver_links (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  protected_user_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  caregiver_user_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  priority_order      SMALLINT NOT NULL DEFAULT 1,
  relationship        TEXT NOT NULL,
  can_view_location   BOOLEAN NOT NULL DEFAULT TRUE,
  can_cancel_alarm    BOOLEAN NOT NULL DEFAULT TRUE,
  fcm_token           TEXT,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (protected_user_id, caregiver_user_id)
);

CREATE TABLE consent_preferences (
  user_id                     UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  share_gps_location          BOOLEAN NOT NULL DEFAULT TRUE,
  share_battery_level         BOOLEAN NOT NULL DEFAULT TRUE,
  share_risk_score            BOOLEAN NOT NULL DEFAULT TRUE,
  share_detected_sound_label  BOOLEAN NOT NULL DEFAULT TRUE,
  share_fall_status           BOOLEAN NOT NULL DEFAULT TRUE,
  share_last_movement_time    BOOLEAN NOT NULL DEFAULT TRUE,
  share_network_status        BOOLEAN NOT NULL DEFAULT TRUE,
  share_thirty_second_summary BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at                  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE device_heartbeats (
  user_id             UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  battery_percent     SMALLINT NOT NULL CHECK (battery_percent BETWEEN 0 AND 100),
  internet_status     VARCHAR(32) NOT NULL,
  latitude            DOUBLE PRECISION,
  longitude           DOUBLE PRECISION,
  last_movement_at    TIMESTAMPTZ,
  last_seen_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE alert_events (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  protected_user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  alarm_level           SMALLINT NOT NULL CHECK (alarm_level BETWEEN 1 AND 4),
  risk_score_percent    SMALLINT NOT NULL CHECK (risk_score_percent BETWEEN 0 AND 100),
  detected_event        VARCHAR(64) NOT NULL,
  sound_types           TEXT[] NOT NULL DEFAULT '{}',
  fall_detected         BOOLEAN NOT NULL DEFAULT FALSE,
  latitude              DOUBLE PRECISION,
  longitude             DOUBLE PRECISION,
  battery_percent       SMALLINT,
  internet_status       VARCHAR(32),
  thirty_sec_summary    JSONB,
  acknowledged_by       UUID REFERENCES users(id),
  acknowledged_at       TIMESTAMPTZ,
  resolution_status     VARCHAR(32) NOT NULL DEFAULT 'active',
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_alert_events_user_time ON alert_events (protected_user_id, created_at DESC);

CREATE TABLE risk_history (
  id                  BIGSERIAL PRIMARY KEY,
  protected_user_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  risk_score_percent  SMALLINT NOT NULL,
  primary_reason      VARCHAR(64),
  recorded_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_risk_history_user_time ON risk_history (protected_user_id, recorded_at DESC);

CREATE TABLE geofences (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  protected_user_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name                TEXT NOT NULL,
  center_lat          DOUBLE PRECISION NOT NULL,
  center_lng          DOUBLE PRECISION NOT NULL,
  radius_meters       INTEGER NOT NULL CHECK (radius_meters BETWEEN 20 AND 50000),
  active_hours_only   BOOLEAN NOT NULL DEFAULT FALSE,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE medication_schedules (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  protected_user_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  medication_name     TEXT NOT NULL,
  dosage_note         TEXT,
  time_of_day         TIME NOT NULL,
  days_of_week        SMALLINT[] NOT NULL DEFAULT '{1,2,3,4,5,6,7}',
  is_active           BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE routine_logs (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  protected_user_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  routine_type        VARCHAR(32) NOT NULL, -- 'medication_taken', 'wake_up', 'sleep'
  status              VARCHAR(24) NOT NULL, -- 'completed', 'missed', 'delayed'
  logged_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE audit_logs (
  id                  BIGSERIAL PRIMARY KEY,
  actor_user_id       UUID REFERENCES users(id),
  action              VARCHAR(64) NOT NULL,
  target_user_id      UUID,
  metadata            JSONB,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
