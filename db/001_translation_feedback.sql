CREATE TABLE IF NOT EXISTS translation_feedback (
    id uuid PRIMARY KEY,
    fingerprint text NOT NULL UNIQUE,
    source_language text NOT NULL CHECK (source_language IN ('tr','en','ru','fa','kmr','ckb')),
    target_language text NOT NULL CHECK (target_language IN ('tr','en','ru','fa','kmr','ckb')),
    source text NOT NULL CHECK (char_length(source) BETWEEN 1 AND 2400),
    original text NOT NULL CHECK (char_length(original) BETWEEN 1 AND 2400),
    correction text NOT NULL CHECK (char_length(correction) BETWEEN 1 AND 2400),
    state text NOT NULL DEFAULT 'queued' CHECK (state IN ('queued','reviewing','reviewed','approved','rejected')),
    review jsonb,
    attempts smallint NOT NULL DEFAULT 0,
    retry_at timestamptz NOT NULL DEFAULT now(),
    lease uuid,
    created_at timestamptz NOT NULL DEFAULT now(),
    decided_at timestamptz,
    CHECK (source_language <> target_language)
);

CREATE INDEX IF NOT EXISTS translation_feedback_queue
    ON translation_feedback (retry_at, created_at) WHERE state IN ('queued', 'reviewing');

CREATE INDEX IF NOT EXISTS translation_feedback_approved
    ON translation_feedback (decided_at DESC) WHERE state = 'approved';
