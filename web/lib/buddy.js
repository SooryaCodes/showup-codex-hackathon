import { createSupabaseBrowserClient } from './supabase/client';

async function invokeBuddy(action, payload = {}) {
  const supabase = createSupabaseBrowserClient();
  if (!supabase) throw new Error('Buddy is not connected yet.');

  const { data: { session } = {}, error: sessionError } = await supabase.auth.getSession();
  if (sessionError) throw sessionError;
  if (!session?.access_token) throw new Error('Sign in to use Buddy.');

  const { data, error } = await supabase.functions.invoke('buddy', {
    body: { action, ...payload },
  });
  if (error) {
    let serverMessage = '';
    try { serverMessage = (await error.context?.json())?.error || ''; } catch { /* body was not JSON */ }
    if (/OPENAI_API_KEY/.test(serverMessage)) throw new Error('AI features are not switched on yet. Add the OpenAI key in Supabase.');
    throw new Error(serverMessage || 'Buddy could not answer. Check your connection and try again.');
  }
  if (!data || data.error) throw new Error(data?.error || 'Buddy could not answer. Try again.');
  return data;
}

export function chatWithBuddy({ message, history = [], profile = null }) {
  // The function reads check-ins and meals itself; the plan targets come along as a short opening exchange.
  const facts = profile ? [
    profile.goal && `goal: ${String(profile.goal).replace(/_/g, ' ')}`,
    profile.proteinTarget && `daily protein target: ${profile.proteinTarget} g`,
    profile.proteinToday != null && `protein so far today: ${profile.proteinToday} g`,
    profile.daysPerWeek && `trains ${profile.daysPerWeek} days a week`,
    profile.split && `plan: ${profile.split}`,
  ].filter(Boolean) : [];
  const context = facts.length ? [
    { role: 'user', content: `About me: ${facts.join('; ')}.` },
    { role: 'assistant', content: 'Got it, I will keep that in mind.' },
  ] : [];
  return invokeBuddy('chat', { message, history: [...context, ...history.slice(-6)] });
}

export function estimateMealPhoto({ image, description }) {
  return invokeBuddy('meal_photo', { image, description });
}

export function generateBuddyCaptions(stats) {
  return invokeBuddy('caption', { stats });
}

export function generateBuddyImage({ prompt, size = '1024x1536' }) {
  return invokeBuddy('image', { prompt, size });
}

export function mealImageToDataUrl(file) {
  if (!file?.type?.startsWith('image/')) {
    return Promise.reject(new Error('Choose an image of your meal.'));
  }
  if (file.size > 15 * 1024 * 1024) {
    return Promise.reject(new Error('That photo is too large. Choose one under 15 MB.'));
  }

  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error('Could not read that photo.'));
    reader.onload = () => {
      const image = new Image();
      image.onerror = () => reject(new Error('Could not open that photo.'));
      image.onload = () => {
        const scale = Math.min(1, 1440 / Math.max(image.width, image.height));
        const canvas = document.createElement('canvas');
        canvas.width = Math.max(1, Math.round(image.width * scale));
        canvas.height = Math.max(1, Math.round(image.height * scale));
        const context = canvas.getContext('2d');
        if (!context) return reject(new Error('Photo processing is unavailable.'));
        context.drawImage(image, 0, 0, canvas.width, canvas.height);
        try {
          resolve(canvas.toDataURL('image/jpeg', 0.82));
        } catch {
          reject(new Error('Could not process that photo.'));
        }
      };
      image.src = String(reader.result);
    };
    reader.readAsDataURL(file);
  });
}
