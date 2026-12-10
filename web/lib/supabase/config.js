const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL?.trim();
const SUPABASE_PUBLISHABLE_KEY = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY?.trim();

function hasPrivilegedKeyMarker(key) {
  if (key.startsWith('sb_secret_') || key.startsWith('sb_service_role_')) return true;

  // Reject legacy service_role JWTs too, without logging or returning the key.
  const payload = key.split('.')[1];
  if (!payload || typeof globalThis.atob !== 'function') return false;
  try {
    const base64 = payload.replace(/-/g, '+').replace(/_/g, '/');
    const padded = base64.padEnd(Math.ceil(base64.length / 4) * 4, '=');
    return JSON.parse(globalThis.atob(padded)).role === 'service_role';
  } catch {
    return false;
  }
}

export function getSupabasePublicConfig() {
  if (!SUPABASE_URL || !SUPABASE_PUBLISHABLE_KEY) return null;
  if (hasPrivilegedKeyMarker(SUPABASE_PUBLISHABLE_KEY)) return null;
  if (SUPABASE_PUBLISHABLE_KEY.startsWith('sb_') && !SUPABASE_PUBLISHABLE_KEY.startsWith('sb_publishable_')) return null;

  try {
    const url = new URL(SUPABASE_URL);
    const isLocalHttp = url.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(url.hostname);
    if ((url.protocol !== 'https:' && !isLocalHttp) || url.pathname !== '/' || url.search || url.hash) return null;
    return { url: url.origin, publishableKey: SUPABASE_PUBLISHABLE_KEY };
  } catch {
    return null;
  }
}

export function isSupabaseConfigured() {
  return getSupabasePublicConfig() !== null;
}
