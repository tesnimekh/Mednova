-- =============================================================================
-- Migration 002: Update Alignment
-- =============================================================================

-- -----------------------------------------------------------------------------
-- QCM Answers & Resume State
-- -----------------------------------------------------------------------------
ALTER TABLE qcm_attempts
    ADD COLUMN IF NOT EXISTS status VARCHAR(12) NOT NULL DEFAULT 'in_progress'
        CHECK (status IN ('in_progress', 'submitted')),
    ADD COLUMN IF NOT EXISTS submitted_at TIMESTAMPTZ NULL;

CREATE TABLE IF NOT EXISTS attempt_answers (
    id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    attempt_id INT NOT NULL REFERENCES qcm_attempts(id) ON DELETE CASCADE,
    question_id INT NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
    option_id INT NOT NULL REFERENCES options(id) ON DELETE CASCADE,
    UNIQUE (attempt_id, question_id, option_id)
);

-- -----------------------------------------------------------------------------
-- Learning Progress Tracking
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lecture_progress (
    user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    lecture_id INT NOT NULL REFERENCES lectures(id) ON DELETE CASCADE,
    percent SMALLINT NOT NULL DEFAULT 0 CHECK (percent BETWEEN 0 AND 100),
    completed BOOLEAN NOT NULL DEFAULT FALSE,
    last_opened_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, lecture_id)
);

-- -----------------------------------------------------------------------------
-- MedSwap Listing Fields
-- -----------------------------------------------------------------------------
ALTER TABLE medswap_items
    ADD COLUMN IF NOT EXISTS direction VARCHAR(10) NOT NULL DEFAULT 'offering'
        CHECK (direction IN ('requesting', 'offering')),
    ADD COLUMN IF NOT EXISTS price NUMERIC(10, 2) NULL,
    ADD COLUMN IF NOT EXISTS location VARCHAR(255) NULL,
    ADD COLUMN IF NOT EXISTS status VARCHAR(10) NOT NULL DEFAULT 'open'
        CHECK (status IN ('open', 'closed')),
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- -----------------------------------------------------------------------------
-- Discussion Threads (Category, Tags, Drafts) and Thread-Level Upvotes
-- -----------------------------------------------------------------------------
ALTER TABLE threads
    ADD COLUMN IF NOT EXISTS category VARCHAR(50) NULL,
    ADD COLUMN IF NOT EXISTS tags TEXT[] NOT NULL DEFAULT '{}';

ALTER TABLE threads DROP CONSTRAINT IF EXISTS threads_status_check;
ALTER TABLE threads ADD CONSTRAINT threads_status_check
    CHECK (status IN ('draft', 'open', 'resolved', 'locked'));

CREATE TABLE IF NOT EXISTS thread_votes (
    id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    thread_id INT NOT NULL REFERENCES threads(id) ON DELETE CASCADE,
    user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (thread_id, user_id)
);

-- -----------------------------------------------------------------------------
-- Flat Comments on QCM Results Screen
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS source_comments (
    id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_id INT NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    body TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- -----------------------------------------------------------------------------
-- (Exam Timer, Materials Metadata, User Profile)
-- -----------------------------------------------------------------------------
ALTER TABLE sources
    ADD COLUMN IF NOT EXISTS duration_minutes INT NULL,
    ADD COLUMN IF NOT EXISTS description VARCHAR(255) NULL;

ALTER TABLE course_materials
    ADD COLUMN IF NOT EXISTS page_count INT NULL,
    ADD COLUMN IF NOT EXISTS kind VARCHAR(30) NOT NULL DEFAULT 'course_pdf';

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS university VARCHAR(255) NULL,
    ADD COLUMN IF NOT EXISTS monthly_goal SMALLINT NOT NULL DEFAULT 30,
    ADD COLUMN IF NOT EXISTS notification_prefs JSONB NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE users DROP COLUMN IF EXISTS email_verified;

-- -----------------------------------------------------------------------------
-- Personal Notes 
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS user_notes (
    id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    lecture_id INT NULL REFERENCES lectures(id) ON DELETE SET NULL,
    title VARCHAR(255) NOT NULL,
    body TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- -----------------------------------------------------------------------------
-- Residanat Unification
-- -----------------------------------------------------------------------------
ALTER TABLE modules
    ADD COLUMN IF NOT EXISTS track VARCHAR(50) NULL;

-- Replace (year_id, name) uniqueness so shared module names across tracks
ALTER TABLE modules DROP CONSTRAINT IF EXISTS modules_year_id_name_key;
CREATE UNIQUE INDEX IF NOT EXISTS uq_modules_year_track_name
    ON modules (year_id, COALESCE(track, ''), name);

INSERT INTO years (name, display_order)
VALUES ('Résidanat', 7)
ON CONFLICT (name) DO NOTHING;

-- Assign track & unified year_id to existing Residanat modules
UPDATE modules m
SET
    track = CASE y.name
        WHEN 'Résidanat - Biologie' THEN 'Biologie'
        WHEN 'Résidanat - Médecine' THEN 'Médecine'
        WHEN 'Résidanat - Chirurgie' THEN 'Chirurgie'
        ELSE m.track
    END,
    year_id = (SELECT id FROM years WHERE name = 'Résidanat' LIMIT 1)
FROM years y
WHERE m.year_id = y.id
  AND y.name IN ('Résidanat - Biologie', 'Résidanat - Médecine', 'Résidanat - Chirurgie');

-- Re-point any users registered under a split Residanat year
UPDATE users
SET year_id = (SELECT id FROM years WHERE name = 'Résidanat' LIMIT 1)
WHERE year_id IN (
    SELECT id FROM years
    WHERE name IN ('Résidanat - Biologie', 'Résidanat - Médecine', 'Résidanat - Chirurgie')
);

-- Remove the 3 old split year rows now that nothing references them
DELETE FROM years
WHERE name IN ('Résidanat - Biologie', 'Résidanat - Médecine', 'Résidanat - Chirurgie');

-- -----------------------------------------------------------------------------
-- Performance Indexes
-- -----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_users_year_score ON users (year_id, total_score DESC);
CREATE INDEX IF NOT EXISTS idx_attempt_answers_attempt ON attempt_answers (attempt_id);
CREATE INDEX IF NOT EXISTS idx_source_comments_source ON source_comments (source_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_user_notes_user ON user_notes (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_modules_year_track ON modules (year_id, track);