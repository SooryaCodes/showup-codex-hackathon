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

export async function createMealLog({ notes, items, eatenAt = new Date() }) {
  const client = createSupabaseBrowserClient();
  const user = await getCurrentUser(client);
  if (!user) return { persisted: false };

  const { data: meal, error: mealError } = await client.from('meals').insert({
    user_id: user.id,
    meal_type: 'lunch',
    eaten_at: eatenAt.toISOString(),
    notes: notes?.trim() || null,
    source: 'manual',
  }).select('id').single();

  if (mealError) throw mealError;

  const { error: itemsError } = await client.from('meal_items').insert(
    items.map((item) => ({
      meal_id: meal.id,
      user_id: user.id,
      name: item.name,
      quantity: 1,
      unit: 'serving',
      calories: null,
      protein_g: item.protein,
      carbs_g: null,
      fat_g: null,
      fiber_g: null,
    })),
  );

  if (itemsError) {
    // Avoid leaving an empty meal behind if its item insert fails.
    await client.from('meals').delete().eq('id', meal.id).eq('user_id', user.id);
    throw itemsError;
  }

  return { persisted: true, id: meal.id };
}
