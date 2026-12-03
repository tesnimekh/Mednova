-- =============================================================================
-- Migration 003: Edit Scope & Database Security Hardening
-- =============================================================================

-- 1. Drop excluded Flashcards tables (child-first order)
DROP TABLE IF EXISTS card_reviews;
DROP TABLE IF EXISTS flashcards;
DROP TABLE IF EXISTS decks;

-- 2. Direct signup without admin approval
ALTER TABLE users
    ALTER COLUMN status SET DEFAULT 'approved';

UPDATE users
SET status = 'approved'
WHERE status = 'pending';

-- 3. Data-integrity CHECK constraints
ALTER TABLE users
    DROP CONSTRAINT IF EXISTS ck_users_points_nonneg,
    ADD CONSTRAINT ck_users_points_nonneg CHECK (points >= 0),
    DROP CONSTRAINT IF EXISTS ck_users_total_score_nonneg,
    ADD CONSTRAINT ck_users_total_score_nonneg CHECK (total_score >= 0),
    DROP CONSTRAINT IF EXISTS ck_users_monthly_goal_pos,
    ADD CONSTRAINT ck_users_monthly_goal_pos CHECK (monthly_goal > 0);

ALTER TABLE qcm_attempts
    DROP CONSTRAINT IF EXISTS ck_qcm_attempts_nonneg,
    ADD CONSTRAINT ck_qcm_attempts_nonneg
        CHECK (score >= 0 AND total_questions >= 0 AND time_taken >= 0);

ALTER TABLE medswap_items
    DROP CONSTRAINT IF EXISTS ck_medswap_price_nonneg,
    ADD CONSTRAINT ck_medswap_price_nonneg CHECK (price IS NULL OR price >= 0);

ALTER TABLE sources
    DROP CONSTRAINT IF EXISTS ck_sources_duration_pos,
    ADD CONSTRAINT ck_sources_duration_pos CHECK (duration_minutes IS NULL OR duration_minutes > 0);

ALTER TABLE course_materials
    DROP CONSTRAINT IF EXISTS ck_materials_size_pos,
    ADD CONSTRAINT ck_materials_size_pos CHECK (file_size_bytes IS NULL OR file_size_bytes > 0);

-- 4. Enable Row Level Security (RLS) on every public table
-- With RLS enabled and no anon/public policies, the Supabase Data API blocks
-- all unauthenticated external access while Express (postgres role) works normally.
DO $$
DECLARE
    tbl RECORD;
BEGIN
    FOR tbl IN
        SELECT tablename
        FROM pg_tables
        WHERE schemaname = 'public'
    LOOP
        EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY;', tbl.tablename);
    END LOOP;
END $$;