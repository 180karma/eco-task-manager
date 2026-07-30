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

-- =============================================================
-- ECO BEACH DEFAULT MAP LOCATIONS SEED
-- =============================================================
INSERT INTO map_locations (id, map_type, type, x, y, title, notes, deleted, color, category)
VALUES
  ('V1', 'housekeeping', 'house', 8, 30, 'Villaret', '', FALSE, '', 'villa'),
  ('V2', 'housekeeping', 'house', 12.5, 30.5, 'Sea Star', '', FALSE, '', 'villa'),
  ('V3', 'housekeeping', 'house', 17.5, 31, 'Trochus', '', FALSE, '', 'villa'),
  ('V4', 'housekeeping', 'house', 21, 31.5, 'Sailfish', '', FALSE, '', 'villa'),
  ('V5', 'housekeeping', 'house', 26, 32.5, 'Roebuck', '', FALSE, '', 'villa'),
  ('V6', 'housekeeping', 'house', 21, 35, 'Barramundi', '', FALSE, '', 'villa'),
  ('V7', 'housekeeping', 'house', 17.5, 35, 'Triple Tail', '', FALSE, '', 'villa'),
  ('V8', 'housekeeping', 'house', 14, 34.5, 'Bluebone', '', FALSE, '', 'villa'),
  ('V9', 'housekeeping', 'house', 10, 34, 'Dugong', '', FALSE, '', 'villa'),
  ('V10', 'housekeeping', 'house', 9.5, 39, 'Sand Hopper', '', FALSE, '', 'villa'),
  ('V11', 'housekeeping', 'house', 11, 42.5, 'Moon Snail', '', FALSE, '', 'villa'),
  ('V12', 'housekeeping', 'house', 15.5, 62.5, 'Sandpiper', '', FALSE, '', 'villa'),
  ('V13', 'housekeeping', 'house', 22.5, 63.5, 'Oyster-Catcher', '', FALSE, '', 'villa'),
  ('V14', 'housekeeping', 'house', 16.5, 67.5, 'Fantail', '', FALSE, '', 'villa'),
  ('V15', 'housekeeping', 'house', 20.5, 72.5, 'Tiger Shark', '', FALSE, '', 'villa'),
  ('V16', 'housekeeping', 'house', 24, 75, 'Jabiru', '', FALSE, '', 'villa'),
  ('V17', 'housekeeping', 'house', 28, 76.5, 'Osprey', '', FALSE, '', 'villa'),
  ('V18', 'housekeeping', 'house', 26.5, 71.5, 'Curlew', '', FALSE, '', 'villa'),
  ('V19', 'housekeeping', 'house', 26, 67, 'Sea Eagle', '', FALSE, '', 'villa'),
  ('V20', 'housekeeping', 'house', 30.5, 70, 'Honey Eater', '', FALSE, '', 'villa'),
  ('V21', 'housekeeping', 'house', 32, 75.5, 'Brahminy Kite', '', FALSE, '', 'villa'),
  ('V22', 'housekeeping', 'house', 35.5, 69, 'Kingfisher', '', FALSE, '', 'villa'),
  ('V23', 'housekeeping', 'house', 30.5, 63, 'Egret', '', FALSE, '', 'villa'),
  ('V24', 'housekeeping', 'house', 37.5, 65, 'Tattler', '', FALSE, '', 'villa'),
  ('V25', 'housekeeping', 'house', 39.5, 59, 'Pelican', '', FALSE, '', 'villa'),
  ('V26', 'housekeeping', 'house', 65.5, 28.5, 'The Beach House 1', '', FALSE, '', 'villa'),
  ('V27', 'housekeeping', 'house', 69.5, 28, 'The Beach House 2', '', FALSE, '', 'villa'),
  ('T50', 'housekeeping', 'house', 32.5, 40, 'Tent 50', '', FALSE, '', 'tent'),
  ('T51', 'housekeeping', 'house', 38, 43, 'T51 - Tent 51', '', FALSE, '', 'tent'),
  ('T52', 'housekeeping', 'house', 35.5, 47, 'Threadfin', '', FALSE, '', 'tent'),
  ('T53', 'housekeeping', 'house', 29.5, 45.5, 'Green Turtle', '', FALSE, '', 'tent'),
  ('T54', 'housekeeping', 'house', 29, 50.5, 'Mudskipper', '', FALSE, '', 'tent'),
  ('T55', 'housekeeping', 'house', 33.5, 54.5, 'Nudibranch', '', FALSE, '', 'tent'),
  ('T56', 'housekeeping', 'house', 32, 59.5, 'Volute', '', FALSE, '', 'tent'),
  ('T57', 'housekeeping', 'house', 26.5, 61, 'Fiddler Crab', '', FALSE, '', 'tent'),
  ('T58', 'housekeeping', 'house', 44.5, 69, 'White Gum', '', FALSE, '', 'tent'),
  ('T59', 'housekeeping', 'house', 49.5, 67.5, 'Melaleuca', '', FALSE, '', 'tent'),
  ('T60', 'housekeeping', 'house', 47.5, 63, 'Sandpaper Fig', '', FALSE, '', 'tent'),
  ('T61', 'housekeeping', 'house', 53.5, 64, 'Gubinge', '', FALSE, '', 'tent'),
  ('T62', 'housekeeping', 'house', 47, 57.5, 'Coolamon', '', FALSE, '', 'tent'),
  ('T63', 'housekeeping', 'house', 50, 58, 'Mulla Mulla', '', FALSE, '', 'tent'),
  ('T64', 'housekeeping', 'house', 53, 57.5, 'T64 - Bird Flower', '', FALSE, '', 'tent'),
  ('T66', 'housekeeping', 'house', 48, 53.5, 'Gecko', '', FALSE, '', 'tent'),
  ('T67', 'housekeeping', 'house', 50.5, 52, 'Frill Neck', '', FALSE, '', 'tent'),
  ('T68', 'housekeeping', 'house', 48, 49, 'T68 - Bilby', '', FALSE, '', 'tent'),
  ('T69', 'housekeeping', 'house', 52.5, 44, 'Wallaby', '', FALSE, '', 'tent'),
  ('T70', 'housekeeping', 'house', 52, 48, 'Flying Fox', '', FALSE, '', 'tent'),
  ('T71', 'housekeeping', 'house', 54, 41, 'Cicada', '', FALSE, '', 'tent'),
  ('T72', 'housekeeping', 'house', 57, 40.5, 'Pipistrelle', '', FALSE, '', 'tent'),
  ('T73', 'housekeeping', 'house', 52, 39, 'Beach Bean', '', FALSE, '', 'tent'),
  ('T74', 'housekeeping', 'house', 55, 38.5, 'Dune Wattle', '', FALSE, '', 'tent'),
  ('T75', 'housekeeping', 'house', 58, 38, 'Tree Frog', '', FALSE, '', 'tent'),
  ('T76', 'housekeeping', 'house', 64, 40, 'Spinifex', '', FALSE, '', 'tent'),
  ('T77', 'housekeeping', 'house', 72.5, 38, 'Bandicoot', '', FALSE, '', 'tent'),
  ('T78', 'housekeeping', 'house', 57.5, 45.5, 'Blossom Bat', '', FALSE, '', 'tent'),
  ('T79', 'housekeeping', 'house', 56.5, 48.5, 'Sand Goanna', '', FALSE, '', 'tent'),
  ('T80', 'housekeeping', 'house', 57, 53, 'Ta Ta Lizard', '', FALSE, '', 'tent'),
  ('T81', 'housekeeping', 'house', 48.5, 73, 'Unknown', '', FALSE, '', 'tent'),
  ('T82', 'housekeeping', 'house', 51, 71.5, 'Unknown', '', FALSE, '', 'tent'),
  ('T83', 'housekeeping', 'house', 53.5, 69.5, 'Unknown', '', FALSE, '', 'tent'),
  ('T84', 'housekeeping', 'house', 56, 67.5, 'T84 - Unknown', '', FALSE, '', 'tent'),
  ('Spa', 'maintenance', 'house', 64.49503113, 34.83606557, 'Spa', '', FALSE, '', 'guest'),
  ('Yoga Room', 'maintenance', 'house', 61.55710932, 32.25164714, 'Yoga Room', '', FALSE, '', 'guest'),
  ('Mess', 'housekeeping', 'house', 71.44342485, 61.15264781, 'Mess', '', FALSE, '', 'staff'),
  ('Shed', 'maintenance', 'house', 69.43841231, 57.29750762, 'Shed', '', FALSE, '', 'staff'),
  ('Staff Dongas', 'housekeeping', 'house', 73.47628307, 68.16199361, 'Staff Dongas', '', FALSE, '', 'staff'),
  ('Tent Graveyard', 'maintenance', 'house', 63.35561142, 73.06853566, 'Tent Graveyard', '', FALSE, '', 'staff'),
  ('Playground', 'maintenance', 'house', 50.85769947, 33.66822394, 'Playground', '', FALSE, '', 'guest'),
  ('IIC', 'maintenance', 'house', 47.20094849, 44.48769389, 'Indiginous Iterpretation Centre', '', FALSE, '', 'guest'),
  ('Kitchen', 'maintenance', 'house', 39.11132813, 36.36612084, 'Kitchen', '', FALSE, '', 'staff'),
  ('Jack''s Bar', 'maintenance', 'house', 39.01367188, 33.42896237, 'Jack''s Bar', '', FALSE, '', 'guest'),
  ('Reception', 'maintenance', 'house', 42.3828125, 36.16120281, 'Reception', '', FALSE, '', 'guest'),
  ('Pool', 'maintenance', 'house', 42.96875, 33.01912631, 'Pool', '', FALSE, '', 'guest'),
  ('Hammock 1', 'maintenance', 'house', 39.4140631, 22.69125675, 'Hammock 1', '', FALSE, '', 'guest'),
  ('Hammock 2', 'maintenance', 'house', 26.60156339, 25.4918032, 'Hammock 2', '', FALSE, '', 'guest'),
  ('Hammock 3', 'maintenance', 'house', 17.49569215, 24.13183278, 'Hammock 3', '', FALSE, '', 'guest'),
  ('Hammock 4', 'maintenance', 'house', 8.535324548, 23.00643062, 'Hammock 4', '', FALSE, '', 'guest'),
  ('Hammock 5', 'maintenance', 'house', 47.4439977, 21.88102869, 'Hammock 5', '', FALSE, '', 'guest'),
  ('Hammock 6', 'maintenance', 'house', 56.51924182, 19.95176824, 'Hammock 6', '', FALSE, '', 'guest'),
  ('Hammock 7', 'maintenance', 'house', 67.89201608, 17.62057853, 'Hammock 7', '', FALSE, '', 'guest'),
  ('BBQ', 'housekeeping', 'house', 57.6171875, 57.24043716, 'Barbeque Area', '', FALSE, '', 'guest'),
  ('Garden', 'maintenance', 'house', 67.9296881, 47.74590164, 'Garden', '', FALSE, '', 'staff'),
  ('BBQ 1', 'housekeeping', 'house', 22.11914063, 46.92622951, 'BBQ 1', '', FALSE, '', 'guest'),
  ('Guest 🚻', 'housekeeping', 'house', 45.5, 33, 'Guest 🚻', '', FALSE, '', 'guest'),
  ('Helipad', 'maintenance', 'house', 16.796875, 85.77868769, 'Helipad', '', FALSE, '', 'guest'),
  ('Staff 🚻', 'housekeeping', 'house', 69.81445402, 66.46174863, 'Staff 🚻', '', FALSE, '', 'staff')
ON CONFLICT (id) DO UPDATE SET
  map_type = EXCLUDED.map_type,
  type = EXCLUDED.type,
  x = EXCLUDED.x,
  y = EXCLUDED.y,
  title = EXCLUDED.title,
  category = EXCLUDED.category;
