import { createSupabaseBrowserClient } from './client';

async function getCurrentUser(client) {
  if (!client) return null;
  const { data, error } = await client.auth.getSession();
  if (error) throw error;
  return data.session?.user ?? null;
}

export function localDateString(date = new Date()) {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

export async function upsertDailyCheckin() {
  const client = createSupabaseBrowserClient();
  const user = await getCurrentUser(client);
  if (!user) return { persisted: false };

  const { error } = await client.rpc('upsert_daily_checkin', {
    p_check_in_date: localDateString(),
    p_check_in_type: 'workout',
    p_mood: null,
    p_energy: null,
    p_note: null,
  });

  if (error) throw error;
  return { persisted: true };
}

export function mealTypeFor(date = new Date()) {
  const hour = date.getHours();
  if (hour >= 5 && hour < 11) return 'breakfast';
  if (hour >= 11 && hour < 16) return 'lunch';
  if (hour >= 16 && hour < 18) return 'snack';
  if (hour >= 18 && hour < 23) return 'dinner';
  return 'snack';
}

async function uploadMealPhoto(client, userId, photoDataUrl, eatenAt) {
  if (!photoDataUrl || !photoDataUrl.startsWith('data:image/')) return null;
  try {
    const blob = await (await fetch(photoDataUrl)).blob();
    const ext = blob.type === 'image/png' ? 'png' : blob.type === 'image/webp' ? 'webp' : 'jpg';
    const path = `${userId}/meals/${localDateString(eatenAt)}/${crypto.randomUUID()}.${ext}`;
    const { error } = await client.storage.from('progress').upload(path, blob, { contentType: blob.type || 'image/jpeg', upsert: false });
    return error ? null : path;
  } catch {
    return null;
  }
}

export async function createMealLog({ notes, items, eatenAt = new Date(), photoDataUrl = null, fromPhoto = false }) {
  const client = createSupabaseBrowserClient();
  const user = await getCurrentUser(client);
  if (!user) return { persisted: false };

  const photoPath = await uploadMealPhoto(client, user.id, photoDataUrl, eatenAt);
  const { data: meal, error: mealError } = await client.from('meals').insert({
    user_id: user.id,
    meal_type: mealTypeFor(eatenAt),
    eaten_at: eatenAt.toISOString(),
    notes: notes?.trim() || null,
    photo_path: photoPath,
    source: fromPhoto ? 'photo' : 'manual',
  }).select('id').single();

  if (mealError) {
    if (photoPath) await client.storage.from('progress').remove([photoPath]).catch(() => {});
    throw mealError;
  }

  const { error: itemsError } = await client.from('meal_items').insert(
    items.map((item) => ({
      meal_id: meal.id,
      user_id: user.id,
      name: item.name,
      quantity: 1,
      unit: 'serving',
      calories: Number.isFinite(item.calories) && item.calories > 0 ? Math.round(item.calories) : null,
      protein_g: Math.max(0, Math.round(Number(item.protein) || 0)),
      carbs_g: null,
      fat_g: null,
      fiber_g: null,
    })),
  );

  if (itemsError) {
    // Avoid leaving an empty meal behind if its item insert fails.
    await client.from('meals').delete().eq('id', meal.id).eq('user_id', user.id);
    if (photoPath) await client.storage.from('progress').remove([photoPath]).catch(() => {});
    throw itemsError;
  }

  return { persisted: true, id: meal.id, mealType: meal_type_label(eatenAt) };
}

function meal_type_label(date) {
  const type = mealTypeFor(date);
  return type.charAt(0).toUpperCase() + type.slice(1);
}
