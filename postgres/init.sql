-- Meal Assistant Database Schema

CREATE TABLE IF NOT EXISTS weekly_menus (
    id          SERIAL PRIMARY KEY,
    week_start  DATE NOT NULL UNIQUE,  -- Monday of the target week
    status      VARCHAR(20) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'confirmed', 'overwritten')),
    raw_json    JSONB NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS meals (
    id              SERIAL PRIMARY KEY,
    weekly_menu_id  INTEGER NOT NULL REFERENCES weekly_menus(id) ON DELETE CASCADE,
    day_of_week     VARCHAR(20) NOT NULL,  -- 'monday' … 'sunday'
    meal_type       VARCHAR(20) NOT NULL CHECK (meal_type IN ('breakfast', 'lunch', 'snack', 'dinner')),
    name            VARCHAR(255) NOT NULL,
    description     TEXT,
    ingredients     JSONB,
    prep_time_min   INTEGER,
    instructions    JSONB,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS shopping_lists (
    id              SERIAL PRIMARY KEY,
    weekly_menu_id  INTEGER NOT NULL REFERENCES weekly_menus(id) ON DELETE CASCADE,
    raw_json        JSONB NOT NULL,
    formatted_text  TEXT NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS prep_summaries (
    id              SERIAL PRIMARY KEY,
    weekly_menu_id  INTEGER NOT NULL REFERENCES weekly_menus(id) ON DELETE CASCADE,
    formatted_text  TEXT NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Auto-update updated_at on weekly_menus
CREATE OR REPLACE FUNCTION touch_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER weekly_menus_updated_at
    BEFORE UPDATE ON weekly_menus
    FOR EACH ROW EXECUTE FUNCTION touch_updated_at();

CREATE TRIGGER meals_updated_at
    BEFORE UPDATE ON meals
    FOR EACH ROW EXECUTE FUNCTION touch_updated_at();

-- Index for common queries
CREATE INDEX IF NOT EXISTS idx_weekly_menus_week_start  ON weekly_menus(week_start DESC);
CREATE INDEX IF NOT EXISTS idx_weekly_menus_status      ON weekly_menus(status);
CREATE INDEX IF NOT EXISTS idx_meals_menu_id            ON meals(weekly_menu_id);
CREATE INDEX IF NOT EXISTS idx_meals_day_type           ON meals(weekly_menu_id, day_of_week, meal_type);
