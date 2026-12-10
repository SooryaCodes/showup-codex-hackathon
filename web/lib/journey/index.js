import { createSupabaseBrowserClient } from '../supabase/client';

const goalValues = {
  Cut: 'lose_fat',
  Build: 'build_muscle',
  'Stay consistent': 'stay_consistent',
  'Fight fit': 'get_fit',
  'Lose fat': 'lose_fat',
  'Build muscle': 'build_muscle',
  'Get fitter': 'get_fit',
};

/** Plain-language weekly plan from how many days someone wants to train. */
export function planForDays(daysPerWeek) {
  if (daysPerWeek <= 3) return 'Full body';
  if (daysPerWeek === 4) return 'Upper/Lower';
  return 'PPL';
}

export function dateKey(value) {
  if (!value) return '';
  if (typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value)) return value;
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) return '';
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

export function dateFromKey(key) {
  return new Date(`${key}T12:00:00`);
}

function configuredWebBase() {
  const configured = process.env.NEXT_PUBLIC_WEB_BASE_URL || process.env.NEXT_PUBLIC_SITE_URL;
  if (configured?.trim()) return configured.trim().replace(/\/$/, '');
  return typeof window !== 'undefined' ? window.location.origin : '';
}

async function resolvePhotoUrl(supabase, path, bucket) {
  if (!path) return null;
  if (/^https?:\/\//i.test(path)) return path;
  if (path.startsWith('/demo/')) {
    const base = configuredWebBase();
    return base ? new URL(path, base).toString() : path;
  }

  const { data, error } = await supabase.storage.from(bucket).createSignedUrl(path, 60 * 60 * 12);
  return error ? null : data?.signedUrl ?? null;
}

export async function saveOnboardingProfile({ goal, plan, proteinTarget, daysPerWeek }) {
  const supabase = createSupabaseBrowserClient();
  if (!supabase) throw new Error('Connect Showup to Supabase before saving your plan.');

  const { data: authData, error: authError } = await supabase.auth.getUser();
  if (authError) throw authError;
  if (!authData.user) throw new Error('Sign in to save your training plan.');

  const activeDays = daysPerWeek || (plan || []).filter((activity) => activity !== 'Rest').length || 4;
  const split = planForDays(activeDays);
  const { data, error } = await supabase
    .from('profiles')
    .update({
      goal: goalValues[goal] || 'stay_consistent',
      split,
      days_per_week: activeDays,
      protein_target_g: proteinTarget,
      onboarded_at: new Date().toISOString(),
    })
    .eq('id', authData.user.id)
    .select('id')
    .maybeSingle();

  if (error) throw error;
  if (!data) throw new Error('Your profile is not ready yet. Sign in again, then save your plan.');
  return { user: authData.user, daysPerWeek: activeDays };
}

export async function saveDailyCheckin({ photoDataUrl = '', caption = '', weightKg = null } = {}) {
  const supabase = createSupabaseBrowserClient();
  if (!supabase) return { persisted: false, photoSaved: false };
  const { data: authData, error: authError } = await supabase.auth.getUser();
  if (authError) throw authError;
  if (!authData.user) return { persisted: false, photoSaved: false };

  const now = new Date();
  const checkinDate = dateKey(now);
  const { data: checkinId, error: checkinError } = await supabase.rpc('upsert_daily_checkin', {
    p_check_in_date: checkinDate,
    p_check_in_type: 'workout',
    p_mood: null,
    p_energy: null,
    p_note: caption.trim() || null,
  });
  if (checkinError) throw checkinError;

  const { error: onboardingError } = await supabase
    .from('profiles')
    .update({ onboarded_at: new Date().toISOString() })
    .eq('id', authData.user.id);
  if (onboardingError) throw onboardingError;

  if (!photoDataUrl) return { persisted: true, photoSaved: false };

  let storagePath = null;
  try {
    const response = await fetch(photoDataUrl);
    const image = await response.blob();
    const extension = image.type === 'image/png' ? 'png' : image.type === 'image/webp' ? 'webp' : 'jpg';
    storagePath = `${authData.user.id}/${checkinDate}/${crypto.randomUUID()}.${extension}`;
    const { error: uploadError } = await supabase.storage.from('progress').upload(storagePath, image, {
      contentType: image.type || 'image/jpeg',
      upsert: false,
    });
    if (uploadError) throw uploadError;

    const { error: updateError } = await supabase.from('check_ins').update({
      photo_path: storagePath,
      weight_kg: Number(weightKg) > 20 && Number(weightKg) < 400 ? Number(weightKg) : null,
      caption: caption.trim().slice(0, 280) || null,
    }).eq('id', checkinId).eq('user_id', authData.user.id);
    if (updateError) throw updateError;
    return { persisted: true, photoSaved: true };
  } catch (error) {
    if (storagePath) await supabase.storage.from('progress').remove([storagePath]).catch(() => {});
    return { persisted: true, photoSaved: false, photoError: error };
  }
}

function attachBy(rows, key) {
  const index = new Map();
  for (const row of rows) {
    const group = index.get(row[key]) ?? [];
    group.push(row);
    index.set(row[key], group);
  }
  return index;
}

export async function loadJourneyData() {
  const supabase = createSupabaseBrowserClient();
  if (!supabase) return { status: 'unavailable', days: [], profile: null };

  const { data: authData, error: authError } = await supabase.auth.getUser();
  if (authError && authError.name !== 'AuthSessionMissingError') throw authError;
  const user = authData?.user;
  if (!user) return { status: 'signed_out', days: [], profile: null };

  const [profileResult, checkinResult, sessionResult, entryResult, mealResult, itemResult] = await Promise.all([
    supabase.from('profiles').select('display_name, goal, split, days_per_week, protein_target_g, onboarded_at').eq('id', user.id).maybeSingle(),
    supabase.from('check_ins').select('id, check_in_date, check_in_type, note, photo_path, weight_kg, caption, created_at').eq('user_id', user.id).order('check_in_date', { ascending: true }),
    supabase.from('workout_sessions').select('id, activity, started_at, duration_seconds, claimed_reps, source, verification_status, notes').eq('user_id', user.id).order('started_at', { ascending: true }),
    supabase.from('session_entries').select('id, session_id, exercise, set_number, reps, duration_seconds, weight_kg').eq('user_id', user.id).order('created_at', { ascending: true }),
    supabase.from('meals').select('id, meal_type, eaten_at, photo_path, notes').eq('user_id', user.id).order('eaten_at', { ascending: true }),
    supabase.from('meal_items').select('id, meal_id, name, quantity, unit, calories, protein_g, carbs_g, fat_g, fiber_g').eq('user_id', user.id).order('created_at', { ascending: true }),
  ]);

  for (const result of [profileResult, checkinResult, sessionResult, entryResult, mealResult, itemResult]) {
    if (result.error) throw result.error;
  }

  const entriesBySession = attachBy(entryResult.data ?? [], 'session_id');
  const itemsByMeal = attachBy(itemResult.data ?? [], 'meal_id');
  const photoCache = new Map();
  const photoUrl = (path, bucket) => {
    if (!path) return Promise.resolve(null);
    const key = `${bucket}:${path}`;
    if (!photoCache.has(key)) photoCache.set(key, resolvePhotoUrl(supabase, path, bucket));
    return photoCache.get(key);
  };

  const daysByKey = new Map();
  const ensureDay = (key) => {
    if (!key) return null;
    if (!daysByKey.has(key)) daysByKey.set(key, { date: key, checkin: null, workouts: [], meals: [] });
    return daysByKey.get(key);
  };

  const checkins = await Promise.all((checkinResult.data ?? []).map(async (row) => {
    const key = dateKey(row.check_in_date);
    return { key, row: { ...row, photoUrl: await photoUrl(row.photo_path, 'progress') } };
  }));
  for (const { key, row } of checkins) ensureDay(key).checkin = row;

  for (const row of sessionResult.data ?? []) {
    const key = dateKey(row.started_at);
    const day = ensureDay(key);
    const entries = entriesBySession.get(row.id) ?? [];
    day.workouts.push({
      ...row,
      entries,
      reps: entries.reduce((sum, entry) => sum + (Number(entry.reps) || 0), 0) || Number(row.claimed_reps) || 0,
    });
  }

  const meals = await Promise.all((mealResult.data ?? []).map(async (row) => {
    const key = dateKey(row.eaten_at);
    return { key, row: { ...row, items: itemsByMeal.get(row.id) ?? [], photoUrl: await photoUrl(row.photo_path, 'progress') } };
  }));
  for (const { key, row } of meals) ensureDay(key).meals.push(row);

  const days = [...daysByKey.values()].sort((a, b) => a.date.localeCompare(b.date));
  days.forEach((day, index) => { day.number = index + 1; });
  return { status: 'ready', user, profile: profileResult.data ?? null, days };
}

export function getStreakLength(days, now = new Date()) {
  const checkins = new Set(days.filter((day) => day.checkin).map((day) => day.date));
  const today = dateKey(now);
  const yesterday = dateKey(new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1));
  let cursor = checkins.has(today) ? today : yesterday;
  if (!checkins.has(cursor)) return 0;

  let streak = 0;
  while (checkins.has(cursor)) {
    streak += 1;
    const previous = dateFromKey(cursor);
    previous.setDate(previous.getDate() - 1);
    cursor = dateKey(previous);
  }
  return streak;
}

export function summarizeMacros(meals = []) {
  const values = { calories: 0, protein_g: 0, carbs_g: 0, fat_g: 0 };
  for (const meal of meals) {
    for (const item of meal.items ?? []) {
      const quantity = Number(item.quantity) || 1;
      for (const key of Object.keys(values)) values[key] += (Number(item[key]) || 0) * quantity;
    }
  }
  return Object.fromEntries(Object.entries(values).map(([key, value]) => [key, Math.round(value)]));
}
