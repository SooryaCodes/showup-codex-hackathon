import { createSupabaseBrowserClient } from './supabase/client';

export function dayOfYear(date = new Date()) {
  const start = Date.UTC(date.getFullYear(), 0, 1);
  const current = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate());
  return Math.floor((current - start) / 86_400_000) + 1;
}

export async function getDailyQuote(date = new Date()) {
  const supabase = createSupabaseBrowserClient();
  if (!supabase) return null;

  const { data, error } = await supabase
    .from('daily_quotes')
    .select('quote, author')
    .eq('day_of_year', dayOfYear(date))
    .maybeSingle();

  if (error) throw error;
  return data ?? null;
}
