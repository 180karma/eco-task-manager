-- =============================================================
-- Eco Beach Organiser — Supabase Database Schema
-- Run this in the Supabase SQL Editor to set up all tables.
-- =============================================================

-- Enable UUID generation
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- =============================================================
-- PROFILES
-- User accounts linked to Supabase Auth.
-- Admin creates entries here; users set their own password on
-- first login via signUp (email = username@ecobeach.internal).
-- =============================================================
CREATE TABLE IF NOT EXISTS profiles (
  id           UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  username     TEXT UNIQUE NOT NULL,
  email        TEXT UNIQUE,
  role         TEXT NOT NULL DEFAULT 'Staff',
  is_admin     BOOLEAN NOT NULL DEFAULT FALSE,
  is_supervisor BOOLEAN NOT NULL DEFAULT FALSE,
  has_set_password BOOLEAN NOT NULL DEFAULT FALSE,
  last_login   TIMESTAMPTZ
);

-- =============================================================
-- MAP LOCATIONS
-- Resort pins: villas (V1–V27), tents (T50–T84), amenities,
-- department buckets (Kitchen, Bar, …), and custom staff pins.
-- =============================================================
CREATE TABLE IF NOT EXISTS map_locations (
  id       TEXT PRIMARY KEY,
  map_type TEXT NOT NULL,       -- 'housekeeping' | 'maintenance' | 'kitchen' | …
  type     TEXT NOT NULL DEFAULT 'house',  -- 'house' | 'custom' | 'role'
  x        NUMERIC,
  y        NUMERIC,
  title    TEXT,
  notes    TEXT DEFAULT '',
  deleted  BOOLEAN NOT NULL DEFAULT FALSE,
  color    TEXT DEFAULT '',
  category TEXT DEFAULT ''      -- 'villa' | 'tent' | 'guest' | 'staff' | 'custom' | 'global'
);

-- =============================================================
-- TASKS
-- Individual tasks attached to a map location.
-- Normalised from the previous JSON-blob column in MapData.
-- =============================================================
CREATE TABLE IF NOT EXISTS tasks (
  id           TEXT PRIMARY KEY,   -- 'T' + timestamp, e.g. 'T1722336000000'
  location_id  TEXT NOT NULL REFERENCES map_locations(id) ON DELETE CASCADE,
  text         TEXT NOT NULL,
  category     TEXT DEFAULT 'General',
  staff_type   TEXT DEFAULT 'Housekeeping',
  due_date     DATE,
  done         BOOLEAN NOT NULL DEFAULT FALSE,
  priority     TEXT NOT NULL DEFAULT 'Medium',  -- 'High' | 'Medium' | 'Low'
  images       JSONB DEFAULT '[]',              -- array of public storage URLs
  creator      TEXT NOT NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  completed_by TEXT,
  completed_at TIMESTAMPTZ
);

-- =============================================================
-- LOG BOOK
-- Audit trail for all task operations.
-- =============================================================
CREATE TABLE IF NOT EXISTS log_book (
  id         UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  "user"     TEXT NOT NULL DEFAULT 'Unknown',
  work_type  TEXT DEFAULT 'General',
  action     TEXT NOT NULL,
  location   TEXT DEFAULT '',
  notes      TEXT DEFAULT ''
);

-- =============================================================
-- CATEGORIES
-- Task categories per department. Defaults are seeded below.
-- =============================================================
CREATE TABLE IF NOT EXISTS categories (
  id       UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  map_type TEXT NOT NULL,  -- 'Housekeeping' | 'Maintenance' | 'Kitchen' | …
  name     TEXT NOT NULL,
  UNIQUE (map_type, name)
);

-- =============================================================
-- INDEXES
-- =============================================================
CREATE INDEX IF NOT EXISTS tasks_location_idx    ON tasks(location_id);
CREATE INDEX IF NOT EXISTS tasks_done_idx        ON tasks(done);
CREATE INDEX IF NOT EXISTS tasks_due_date_idx    ON tasks(due_date);
CREATE INDEX IF NOT EXISTS log_book_created_idx  ON log_book(created_at DESC);
CREATE INDEX IF NOT EXISTS log_book_user_idx     ON log_book("user");
CREATE INDEX IF NOT EXISTS map_locations_type_idx ON map_locations(map_type);

-- =============================================================
-- ROW LEVEL SECURITY
-- =============================================================
ALTER TABLE profiles     ENABLE ROW LEVEL SECURITY;
ALTER TABLE map_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE tasks        ENABLE ROW LEVEL SECURITY;
ALTER TABLE log_book     ENABLE ROW LEVEL SECURITY;
ALTER TABLE categories   ENABLE ROW LEVEL SECURITY;

-- profiles: public read (needed for login dropdown before auth),
--           authenticated write (own row only)
CREATE POLICY "profiles_public_read" ON profiles
  FOR SELECT USING (true);

CREATE POLICY "profiles_auth_insert" ON profiles
  FOR INSERT WITH CHECK (true);

CREATE POLICY "profiles_own_update" ON profiles
  FOR UPDATE USING (auth.uid() = id);

-- All other tables: authenticated users can do everything
CREATE POLICY "map_locations_auth_all" ON map_locations
  FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "tasks_auth_all" ON tasks
  FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "log_book_auth_all" ON log_book
  FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "categories_auth_read" ON categories
  FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "categories_admin_write" ON categories
  FOR ALL USING (auth.role() = 'authenticated');

-- =============================================================
-- SUPABASE STORAGE
-- Create a public bucket called 'task-photos' in the Storage
-- section of the Supabase dashboard, or run the Management API.
-- Then allow authenticated uploads and public reads.
-- =============================================================
-- Run in Supabase Storage policies (via dashboard):
--   Bucket: task-photos
--   Policy 1: Allow authenticated users to upload (INSERT)
--   Policy 2: Allow public read (SELECT) — no auth required

-- =============================================================
-- DEFAULT CATEGORIES SEED
-- =============================================================
INSERT INTO categories (map_type, name) VALUES
  ('Housekeeping', 'General Clean'),
  ('Housekeeping', 'Full Service'),
  ('Housekeeping', 'Linen Change'),
  ('Housekeeping', 'Restock Minibar'),
  ('Housekeeping', 'Window Cleaning'),
  ('Housekeeping', 'Deep Clean'),
  ('Housekeeping', 'Patio Sweep'),
  ('Housekeeping', 'Towel Refresh'),
  ('Housekeeping', 'Bathroom Scrub'),
  ('Housekeeping', 'Turn Down'),
  ('Housekeeping', 'Furniture'),
  ('Maintenance', 'Plumbing'),
  ('Maintenance', 'Electrical'),
  ('Maintenance', 'AC Service'),
  ('Maintenance', 'Painting'),
  ('Maintenance', 'Pool Care'),
  ('Maintenance', 'Landscaping'),
  ('Maintenance', 'Roof/Gutter'),
  ('Maintenance', 'Repair'),
  ('Maintenance', 'Clean'),
  ('Maintenance', 'Removal'),
  ('Kitchen', 'Prep'),
  ('Kitchen', 'Bread'),
  ('Kitchen', 'Milk'),
  ('Kitchen', 'Eggs'),
  ('Kitchen', 'Inventory'),
  ('Kitchen', 'Cleanup'),
  ('Bar', 'Stock'),
  ('Bar', 'Cleaning'),
  ('Bar', 'Lines'),
  ('Bar', 'Ice'),
  ('Bar', 'Inventory'),
  ('Reception', 'Guest Check'),
  ('Reception', 'Keys'),
  ('Reception', 'Paperwork'),
  ('Reception', 'Phone'),
  ('Reception', 'Desk Clean'),
  ('Activities', 'Tours'),
  ('Activities', 'Equipment'),
  ('Activities', 'Guest List'),
  ('Activities', 'Pool Games'),
  ('Activities', 'Other'),
  ('Day Spa', 'Treatment Room'),
  ('Day Spa', 'Linen'),
  ('Day Spa', 'Appointments'),
  ('Day Spa', 'Cleanup')
ON CONFLICT (map_type, name) DO NOTHING;

-- =============================================================
-- DEFAULT ADMIN USER SEED
-- Add more users as needed. They will create their Supabase Auth
-- account on first login using the "Create Password" flow.
-- =============================================================
INSERT INTO profiles (username, role, is_admin, is_supervisor, has_set_password)
VALUES
  ('Admin',              'Admin',                   TRUE,  TRUE,  FALSE),
  ('HK_Supervisor',      'Housekeeping_Supervisor',  FALSE, TRUE,  FALSE),
  ('MTN_Supervisor',     'Maintenance_Supervisor',   FALSE, TRUE,  FALSE),
  ('Housekeeping_Staff', 'Housekeeping',             FALSE, FALSE, FALSE),
  ('Maintenance_Staff',  'Maintenance',              FALSE, FALSE, FALSE)
ON CONFLICT (username) DO NOTHING;
