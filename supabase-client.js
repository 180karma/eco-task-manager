/**
 * supabase-client.js
 * Eco Beach Organiser — Supabase backend layer.
 *
 * This file replaces all Google Apps Script (google.script.run) calls with
 * equivalent async functions backed by Supabase (PostgreSQL + Auth + Storage).
 *
 * SETUP:
 *   1. Create a Supabase project at https://supabase.com
 *   2. Run schema.sql in the Supabase SQL Editor
 *   3. Create a public Storage bucket named "task-photos"
 *      (Storage > New bucket > Name: task-photos > Public: ON)
 *   4. Replace the two placeholder values below with your project credentials
 *      (Settings > API > Project URL and anon/public key)
 *   5. In Authentication > Settings, disable "Enable email confirmations" so
 *      first-login signUp works without email verification for internal users
 */

const SUPABASE_URL = 'https://hjdgbtgyzlwpoittskjh.supabase.co';
const SUPABASE_ANON_KEY = 'sb_publishable_m-tg3v9KQ3O3uGzIctOy8A_hu4Sg8hY';

const _supabase = supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);

// ---------------------------------------------------------------------------
// AUTH
// ---------------------------------------------------------------------------

/**
 * Returns the list of profiles from the database (no auth required).
 * Mirrors GAS getUserList().
 * @returns {Promise<Array<{username, hasPassword, role, isAdmin, isSupervisor}>>}
 */
/**
 * Returns the list of profiles from the database (no auth required).
 * Mirrors GAS getUserList().
 * @returns {Promise<Array<{username, hasPassword, role, isAdmin, isSupervisor, email}>>}
 */
async function getUserList() {
  const { data, error } = await _supabase
    .from('profiles')
    .select('username, has_set_password, role, is_admin, is_supervisor, email')
    .order('username');

  if (error) throw error;

  return (data || []).map(u => ({
    username: u.username,
    hasPassword: u.has_set_password,
    role: u.role,
    isAdmin: u.is_admin,
    isSupervisor: u.is_supervisor,
    email: u.email
  }));
}

/**
 * Authenticates a user. On first login (has_set_password=false) it creates
 * a Supabase Auth account and sets the password. Mirrors GAS authenticate().
 *
 * @param {string} username - Selected username
 * @param {string} password - Input password
 * @param {string} [firstTimeEmail] - Provided email on first login
 * @returns {Promise<{success, username?, role?, isAdmin?, isSupervisor?, isNew?, message?}>}
 */
async function authenticate(username, password, firstTimeEmail) {
  const trimmedUser = (username || '').trim();

  // Fetch the profile row (readable without auth via RLS policy)
  const { data: profile, error: profileError } = await _supabase
    .from('profiles')
    .select('*')
    .eq('username', trimmedUser)
    .maybeSingle();

  if (profileError) {
    console.error('Profile fetch error:', profileError);
    return { success: false, message: 'Error loading user data. Try again.' };
  }

  if (!profile) {
    return { success: false, message: 'User not found in the list' };
  }

  if (!profile.has_set_password) {
    if (!firstTimeEmail || !firstTimeEmail.trim()) {
      return { success: false, isFirstLoginMissingEmail: true, message: 'Email address is required for first-time password setup.' };
    }
    const email = firstTimeEmail.trim();

    // First login: create a Supabase Auth account with the chosen email & password
    const { error: signUpError } = await _supabase.auth.signUp({ email, password });
    if (signUpError) {
      return { success: false, message: signUpError.message };
    }

    // Sign in immediately after sign-up
    const { error: signInError } = await _supabase.auth.signInWithPassword({ email, password });
    if (signInError) {
      return { success: false, message: signInError.message };
    }

    // Mark password as set, store the email, and record last login
    await _supabase
      .from('profiles')
      .update({ 
        has_set_password: true, 
        email: email,
        last_login: new Date().toISOString() 
      })
      .eq('username', trimmedUser);

    return {
      success: true,
      username: profile.username,
      role: profile.role,
      isAdmin: profile.is_admin,
      isSupervisor: profile.is_supervisor,
      isNew: true
    };
  }

  // Regular login - use the stored email address
  if (!profile.email) {
    return { success: false, message: 'User profile is misconfigured (missing email).' };
  }

  const { error: signInError } = await _supabase.auth.signInWithPassword({ 
    email: profile.email, 
    password 
  });
  if (signInError) {
    return { success: false, message: 'Incorrect password' };
  }

  await _supabase
    .from('profiles')
    .update({ last_login: new Date().toISOString() })
    .eq('username', trimmedUser);

  return {
    success: true,
    username: profile.username,
    role: profile.role,
    isAdmin: profile.is_admin,
    isSupervisor: profile.is_supervisor,
    isNew: false
  };
}

/**
 * Creates a completely new user account.
 * Inserts a row into the profiles table and signs the user up in Supabase Auth.
 * 
 * @returns {Promise<{success: boolean, username?: string, role?: string, isAdmin?: boolean, isSupervisor?: boolean, message?: string}>}
 */
async function registerUser(username, email, role, password) {
  const trimmedUser = (username || '').trim();
  const trimmedEmail = (email || '').trim();

  // 1. Check if username already exists in profiles
  const { data: existingProfile, error: checkError } = await _supabase
    .from('profiles')
    .select('username')
    .eq('username', trimmedUser)
    .maybeSingle();

  if (checkError) {
    console.error('Check username error:', checkError);
    return { success: false, message: 'Database error. Please try again.' };
  }

  if (existingProfile) {
    return { success: false, message: 'Username is already taken' };
  }

  // Check if email already exists
  const { data: existingEmail, error: checkEmailError } = await _supabase
    .from('profiles')
    .select('email')
    .eq('email', trimmedEmail)
    .maybeSingle();

  if (checkEmailError) {
    console.error('Check email error:', checkEmailError);
    return { success: false, message: 'Database error. Please try again.' };
  }

  if (existingEmail) {
    return { success: false, message: 'Email is already taken by another account' };
  }

  // 2. Sign up in Supabase Auth
  const { data: authData, error: signUpError } = await _supabase.auth.signUp({
    email: trimmedEmail,
    password
  });

  if (signUpError) {
    return { success: false, message: signUpError.message };
  }

  if (!authData || !authData.user) {
    return { success: false, message: 'Signup failed. Please try again.' };
  }

  // 3. Insert into profiles table
  const isSupervisor = role.includes('Supervisor') || role === 'Admin';
  const isAdmin = role === 'Admin';

  const { error: insertError } = await _supabase
    .from('profiles')
    .insert({
      id: authData.user.id,
      username: trimmedUser,
      email: trimmedEmail,
      role: role,
      is_admin: isAdmin,
      is_supervisor: isSupervisor,
      has_set_password: true,
      last_login: new Date().toISOString()
    });

  if (insertError) {
    console.error('Insert profile error:', insertError);
    return { success: false, message: 'Error creating user profile: ' + insertError.message };
  }

  // 4. Log in immediately
  const { error: signInError } = await _supabase.auth.signInWithPassword({
    email: trimmedEmail,
    password
  });

  if (signInError) {
    return { success: false, message: 'Account created, but automatic sign-in failed. Please log in manually.' };
  }

  return {
    success: true,
    username: trimmedUser,
    role: role,
    isAdmin: isAdmin,
    isSupervisor: isSupervisor
  };
}

// ---------------------------------------------------------------------------
// MAP DATA
// ---------------------------------------------------------------------------

/**
 * Fetches all non-deleted map locations with their tasks.
 * Returns { housekeeping: [], maintenance: [], others?: {} }.
 * Mirrors GAS getMapData().
 */
async function getMapData() {
  const { data: locations, error } = await _supabase
    .from('map_locations')
    .select('*, tasks(*)')
    .eq('deleted', false);

  if (error) throw error;

  const result = { housekeeping: [], maintenance: [] };

  (locations || []).forEach(loc => {
    const pin = {
      id: loc.id,
      mapType: loc.map_type,
      type: loc.type,
      x: loc.x,
      y: loc.y,
      title: loc.title,
      notes: loc.notes || '',
      deleted: loc.deleted,
      color: loc.color || '',
      category: loc.category || '',
      tasks: (loc.tasks || []).map(t => ({
        id: t.id,
        text: t.text,
        category: t.category,
        staffType: t.staff_type,
        dueDate: t.due_date,
        done: t.done,
        priority: t.priority,
        images: t.images || [],
        creator: t.creator,
        created: t.created_at,
        completedBy: t.completed_by,
        completedAt: t.completed_at
      }))
    };

    const mType = (loc.map_type || '').toLowerCase();
    if (mType === 'housekeeping') {
      result.housekeeping.push(pin);
    } else if (mType === 'maintenance') {
      result.maintenance.push(pin);
    } else {
      if (!result.others) result.others = {};
      if (!result.others[mType]) result.others[mType] = [];
      result.others[mType].push(pin);
    }
  });

  return result;
}

/**
 * Upserts all map location metadata (notes, color, x/y, deleted, etc.).
 * Tasks are NOT saved here — they are managed through addTaskToLocation,
 * deleteTask, toggleTaskStatus, etc.
 * Mirrors GAS saveMapData().
 */
async function saveMapData(dataObj) {
  const rows = [];

  const collectPins = (mapType, pins) => {
    (pins || []).forEach(p => {
      rows.push({
        id: p.id,
        map_type: mapType,
        type: p.type || 'house',
        x: (p.x !== null && p.x !== undefined) ? p.x : null,
        y: (p.y !== null && p.y !== undefined) ? p.y : null,
        title: p.title || '',
        notes: p.notes || '',
        deleted: p.deleted || false,
        color: p.color || '',
        category: p.category || ''
      });
    });
  };

  Object.keys(dataObj).forEach(key => {
    if (key === 'others') {
      Object.keys(dataObj.others || {}).forEach(subType => {
        collectPins(subType, dataObj.others[subType]);
      });
    } else {
      collectPins(key, dataObj[key]);
    }
  });

  if (rows.length === 0) return true;

  const { error } = await _supabase
    .from('map_locations')
    .upsert(rows, { onConflict: 'id' });

  if (error) throw error;
  return true;
}

// ---------------------------------------------------------------------------
// TASKS
// ---------------------------------------------------------------------------

/**
 * Adds one or more tasks to a location. Creates the location row if missing.
 * Mirrors GAS addTaskToLocation().
 */
async function addTaskToLocation(data) {
  const locId = (data.locationId || '').toString();

  // Ensure location exists (case-insensitive match)
  const { data: existingLocs } = await _supabase
    .from('map_locations')
    .select('id, deleted')
    .ilike('id', locId);

  if (!existingLocs || existingLocs.length === 0) {
    // Create a new department-level "role" row
    await _supabase.from('map_locations').insert({
      id: locId,
      map_type: data.mapType || 'housekeeping',
      type: 'role',
      title: locId,
      notes: '',
      deleted: false,
      color: '',
      category: 'global'
    });
  } else if (existingLocs[0].deleted) {
    // Undelete if it was soft-deleted
    await _supabase
      .from('map_locations')
      .update({ deleted: false })
      .eq('id', existingLocs[0].id);
  }

  const resolvedLocId = existingLocs && existingLocs.length > 0
    ? existingLocs[0].id
    : locId;

  const tasksToAdd = Array.isArray(data.tasks)
    ? data.tasks
    : [{ text: data.text, category: data.category || 'General', dueDate: data.dueDate || null }];

  const now = Date.now();
  const taskRows = tasksToAdd.map((t, i) => ({
    id: 'T' + (now + i),
    location_id: resolvedLocId,
    text: t.text,
    category: t.category || 'General',
    staff_type: t.staffType || data.mapType || 'Housekeeping',
    due_date: t.dueDate || null,
    done: false,
    priority: t.priority || 'Medium',
    images: t.images || [],
    creator: data.user || 'Unknown',
    created_at: new Date().toISOString()
  }));

  const { error } = await _supabase.from('tasks').insert(taskRows);
  if (error) throw error;

  const logNotes = tasksToAdd.length === 1
    ? `[T${now}] ${tasksToAdd[0].text}`
    : tasksToAdd.map(t => t.text).join(', ');

  await appendLogEntry({
    user: data.user,
    workType: data.workType,
    action: 'TASK ADDED',
    location: resolvedLocId,
    notes: logNotes
  });

  return true;
}

/**
 * Deletes a task after verifying permissions.
 * Mirrors GAS deleteTask().
 */
async function deleteTask(locationId, taskId, userName) {
  const session = _getLocalSession();

  const { data: task, error: fetchError } = await _supabase
    .from('tasks')
    .select('*')
    .eq('id', taskId)
    .maybeSingle();

  if (fetchError) throw fetchError;
  if (!task) return { success: false, message: 'Task not found' };

  const isAdmin = session.isAdmin === true;
  const isSupervisor = session.isSupervisor === true;
  const userRole = session.role || '';

  const canDelete =
    isAdmin ||
    isSupervisor ||
    task.creator === userName ||
    (userRole === 'Housekeeping_Supervisor' && task.staff_type === 'Housekeeping') ||
    (userRole === 'Maintenance_Supervisor' && task.staff_type === 'Maintenance');

  if (!canDelete) {
    throw new Error('Permission Denied: You can only delete tasks you created, or you must be an Admin/Supervisor.');
  }

  const { error } = await _supabase.from('tasks').delete().eq('id', taskId);
  if (error) throw error;

  await appendLogEntry({
    user: userName,
    workType: userRole,
    action: 'TASK REMOVED',
    location: locationId,
    notes: task.text
  });

  return { success: true };
}

/**
 * Marks a task as done or not done.
 * Mirrors GAS toggleTaskStatus().
 */
async function toggleTaskStatus(locationId, taskId, isDone, userName, userRole) {
  const { data: task, error: fetchError } = await _supabase
    .from('tasks')
    .select('text')
    .eq('id', taskId)
    .maybeSingle();

  if (fetchError) throw fetchError;
  if (!task) return { success: false, message: 'Task not found' };

  const { error } = await _supabase
    .from('tasks')
    .update({
      done: isDone,
      completed_by: isDone ? userName : null,
      completed_at: isDone ? new Date().toISOString() : null
    })
    .eq('id', taskId);

  if (error) throw error;

  await appendLogEntry({
    user: userName,
    workType: userRole,
    action: isDone ? 'MARKED COMPLETE' : 'MARKED INCOMPLETE',
    location: locationId,
    notes: `[${taskId}] ${task.text}`
  });

  return { success: true };
}

/**
 * Toggles a task's priority between High and Medium.
 * Mirrors GAS toggleTaskPriority().
 */
async function toggleTaskPriority(locationId, taskId, userName) {
  const session = _getLocalSession();
  const isAdmin = session.isAdmin === true;
  const isSupervisor = session.isSupervisor === true;

  const { data: task, error: fetchError } = await _supabase
    .from('tasks')
    .select('*')
    .eq('id', taskId)
    .maybeSingle();

  if (fetchError) throw fetchError;
  if (!task) return { success: false, message: 'Task not found' };

  if (!isAdmin && !isSupervisor && task.creator !== userName) {
    throw new Error('Permission Denied: You can only toggle priority for your own tasks, or you must be an Admin/Supervisor.');
  }

  const newPriority = task.priority === 'High' ? 'Medium' : 'High';

  const { error } = await _supabase
    .from('tasks')
    .update({ priority: newPriority })
    .eq('id', taskId);

  if (error) throw error;

  await appendLogEntry({
    user: userName,
    workType: session.role || '',
    action: 'PRIORITY UPDATED',
    location: locationId,
    notes: `[${taskId}] ${task.text} (${task.priority} -> ${newPriority})`
  });

  return { success: true, newPriority };
}

/**
 * Updates the images array on a task (after a photo upload).
 * No equivalent in GAS — replaces the saveState() call for photos.
 */
async function updateTaskImages(taskId, images) {
  const { error } = await _supabase
    .from('tasks')
    .update({ images })
    .eq('id', taskId);

  if (error) throw error;
  return true;
}

// ---------------------------------------------------------------------------
// LOG BOOK
// ---------------------------------------------------------------------------

/**
 * Appends a log entry. Mirrors GAS appendLogEntry().
 */
async function appendLogEntry(entry) {
  const { error } = await _supabase.from('log_book').insert({
    created_at: new Date().toISOString(),
    user: entry.user || 'Unknown',
    work_type: entry.workType || 'General',
    action: entry.action || '',
    location: entry.location || '',
    notes: entry.notes || ''
  });

  if (error) console.error('appendLogEntry error:', error);
  return true;
}

/**
 * Fetches the 200 most recent log entries, sorted newest first.
 * Returns objects with capitalised keys to match existing UI code.
 * Mirrors GAS getLogEntries().
 */
async function getLogEntries() {
  const { data, error } = await _supabase
    .from('log_book')
    .select('*')
    .order('created_at', { ascending: false })
    .limit(200);

  if (error) throw error;

  return (data || []).map(row => {
    const dt = new Date(row.created_at);
    const datePart = row.created_at.split('T')[0];
    const timePart = row.created_at.split('T')[1]
      ? row.created_at.split('T')[1].substring(0, 5)
      : '';
    return {
      Timestamp: row.created_at,
      Date: datePart,
      Time24: timePart,
      User: row.user,
      WorkType: row.work_type,
      Action: row.action,
      Location: row.location,
      Notes: row.notes
    };
  });
}

// ---------------------------------------------------------------------------
// CATEGORIES
// ---------------------------------------------------------------------------

/**
 * Fetches task categories per department, falling back to hardcoded defaults.
 * Mirrors GAS getTaskCategories().
 */
async function getTaskCategories() {
  const defaultCats = {
    'Housekeeping': ['General Clean', 'Full Service', 'Linen Change', 'Restock Minibar', 'Window Cleaning', 'Deep Clean', 'Patio Sweep', 'Towel Refresh', 'Bathroom Scrub', 'Turn Down', 'Furniture'],
    'Maintenance':  ['Plumbing', 'Electrical', 'AC Service', 'Painting', 'Pool Care', 'Landscaping', 'Roof/Gutter', 'Repair', 'Clean', 'Removal'],
    'Kitchen':      ['Prep', 'Bread', 'Milk', 'Eggs', 'Inventory', 'Cleanup'],
    'Bar':          ['Stock', 'Cleaning', 'Lines', 'Ice', 'Inventory'],
    'Reception':    ['Guest Check', 'Keys', 'Paperwork', 'Phone', 'Desk Clean'],
    'Activities':   ['Tours', 'Equipment', 'Guest List', 'Pool Games', 'Other'],
    'Day Spa':      ['Treatment Room', 'Linen', 'Appointments', 'Cleanup']
  };

  const { data, error } = await _supabase.from('categories').select('*');

  if (error || !data || data.length === 0) return defaultCats;

  const cats = {};
  data.forEach(row => {
    if (!cats[row.map_type]) cats[row.map_type] = [];
    cats[row.map_type].push(row.name);
  });

  Object.keys(defaultCats).forEach(key => {
    if (!cats[key] || cats[key].length === 0) cats[key] = defaultCats[key];
  });

  return cats;
}

// ---------------------------------------------------------------------------
// MEDIA (Supabase Storage)
// ---------------------------------------------------------------------------

/**
 * Uploads a base64-encoded image to Supabase Storage and returns the public URL.
 * Mirrors GAS uploadTaskImage().
 */
async function uploadTaskImage(base64Data, fileName) {
  const [header, base64] = base64Data.split(',');
  const contentType = header.match(/:(.*?);/)[1];

  const byteChars = atob(base64);
  const byteArr = new Uint8Array(byteChars.length);
  for (let i = 0; i < byteChars.length; i++) {
    byteArr[i] = byteChars.charCodeAt(i);
  }
  const blob = new Blob([byteArr], { type: contentType });

  const path = `task-photos/${Date.now()}_${fileName}`;

  const { error } = await _supabase.storage
    .from('task-photos')
    .upload(path, blob, { contentType, upsert: false });

  if (error) throw error;

  const { data: urlData } = _supabase.storage
    .from('task-photos')
    .getPublicUrl(path);

  return urlData.publicUrl;
}

// ---------------------------------------------------------------------------
// SESSION HELPERS
// ---------------------------------------------------------------------------

/** Reads the current user session from localStorage. */
function _getLocalSession() {
  try {
    return JSON.parse(localStorage.getItem('eb_user') || '{}');
  } catch {
    return {};
  }
}
