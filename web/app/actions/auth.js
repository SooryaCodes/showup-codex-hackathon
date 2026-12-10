'use server';

import { createSupabaseServerClient } from '../../lib/supabase/server';

const missingConfig = {
  ok: false,
  code: 'supabase_not_configured',
  message: 'Supabase is not configured. Set the project URL and publishable key in the local environment.',
};

function readString(formData, name) {
  const value = formData?.get?.(name);
  return typeof value === 'string' ? value.trim() : '';
}

function authError(error) {
  return { ok: false, code: 'auth_error', message: error?.message || 'Authentication failed.' };
}

export async function signUp(formData) {
  const email = readString(formData, 'email').toLowerCase();
  const password = typeof formData?.get?.('password') === 'string' ? formData.get('password') : '';
  const displayName = readString(formData, 'display_name');
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return { ok: false, code: 'invalid_email', message: 'Enter a valid email address.' };
  }
  if (password.length < 8) {
    return { ok: false, code: 'weak_password', message: 'Password must be at least 8 characters.' };
  }

  const supabase = await createSupabaseServerClient();
  if (!supabase) return missingConfig;

  const { data, error } = await supabase.auth.signUp({
    email,
    password,
    options: { data: displayName ? { display_name: displayName.slice(0, 80) } : {} },
  });
  if (error) return authError(error);

  if (!data.session) {
    return { ok: true, requiresEmailConfirmation: true, message: 'Check your email to confirm your account.' };
  }

  const { data: verified, error: verifyError } = await supabase.auth.getUser();
  if (verifyError || !verified.user) return authError(verifyError);
  return {
    ok: true,
    requiresEmailConfirmation: false,
    user: { id: verified.user.id, email: verified.user.email ?? null },
  };
}

export async function signIn(formData) {
  const email = readString(formData, 'email').toLowerCase();
  const password = typeof formData?.get?.('password') === 'string' ? formData.get('password') : '';
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !password) {
    return { ok: false, code: 'invalid_credentials', message: 'Enter your email and password.' };
  }

  const supabase = await createSupabaseServerClient();
  if (!supabase) return missingConfig;

  const { error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) return authError(error);

  const { data, error: verifyError } = await supabase.auth.getUser();
  if (verifyError || !data.user) return authError(verifyError);
  return { ok: true, user: { id: data.user.id, email: data.user.email ?? null } };
}

export async function signOut() {
  const supabase = await createSupabaseServerClient();
  if (!supabase) return missingConfig;

  const { error } = await supabase.auth.signOut();
  if (error) return authError(error);
  return { ok: true };
}
