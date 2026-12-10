'use client';

import { useCallback, useEffect, useState } from 'react';
import { createSupabaseBrowserClient } from '../supabase/client';

const STORAGE_BUCKET = 'progress';

/** Resolve a stored photo path: full URL, a /demo/... public path, or a Storage object key. */
export function photoUrl(path) {
  if (!path) return null;
  if (/^https?:\/\//.test(path) || path.startsWith('/') || path.startsWith('data:')) return path;
  return null; // unsigned private key: callers sign via signPaths() first
}

const isStorageKey = (path) => !!path && !/^https?:\/\//.test(path) && !path.startsWith('/') && !path.startsWith('data:');

/** Replace private Storage keys with short-lived signed URLs (bucket "progress" is private). */
export async function signPaths(supabase, paths) {
  const keys = [...new Set(paths.filter(isStorageKey))];
  if (!keys.length || !supabase) return {};
  const { data } = await supabase.storage.from(STORAGE_BUCKET).createSignedUrls(keys, 60 * 60 * 6);
  return Object.fromEntries((data || []).filter((d) => d.signedUrl).map((d) => [d.path, d.signedUrl]));
}

export function initials(name = '') {
  return (name.trim()[0] || 'S').toUpperCase();
}

export function timeAgo(iso) {
  if (!iso) return '';
  const mins = Math.round((Date.now() - new Date(iso).getTime()) / 60000);
  if (mins < 1) return 'just now';
  if (mins < 60) return `${mins}m ago`;
  const hrs = Math.round(mins / 60);
  if (hrs < 24) return `${hrs}h ago`;
  const days = Math.round(hrs / 24);
  return days === 1 ? 'yesterday' : `${days}d ago`;
}

export function clockTime(iso) {
  return iso ? new Date(iso).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }) : '';
}

export function dateTile(iso) {
  const d = new Date(iso);
  return { dow: d.toLocaleDateString([], { weekday: 'short' }).toUpperCase(), day: String(d.getDate()) };
}

async function rpc(supabase, fn, args) {
  const { data, error } = await supabase.rpc(fn, args);
  if (error) throw error;
  return data ?? [];
}

export async function fetchPrimaryCrew(supabase, userId) {
  const { data: membership, error } = await supabase.from('crew_members')
    .select('crew_id,role').eq('user_id', userId).order('joined_at', { ascending: true }).limit(1).maybeSingle();
  if (error) throw error;
  if (!membership) return null;
  const { data: crew, error: crewError } = await supabase.from('crews')
    .select('id,name,slug,description,avatar_url').eq('id', membership.crew_id).single();
  if (crewError) throw crewError;
  return { ...crew, role: membership.role };
}

export async function loadCrewBundle(supabase, userId) {
  const crew = await fetchPrimaryCrew(supabase, userId);
  if (!crew) return { crew: null, members: [], feed: [], messages: [], plan: null };
  const [members, feed, messagesRes, planRes] = await Promise.all([
    rpc(supabase, 'crew_overview', { p_crew_id: crew.id }),
    rpc(supabase, 'crew_feed', { p_crew_id: crew.id, p_limit: 30 }),
    supabase.from('crew_messages').select('id,user_id,kind,body,created_at')
      .eq('crew_id', crew.id).order('created_at', { ascending: true }).limit(100),
    supabase.from('activities').select('id,title,starts_at,location_name,category,spots,activity_participants(user_id)')
      .eq('crew_id', crew.id).gte('starts_at', new Date(Date.now() - 3 * 3600e3).toISOString())
      .order('starts_at', { ascending: true }).limit(1).maybeSingle(),
  ]);
  const signed = await signPaths(supabase, [...feed.map((f) => f.photo_path), ...members.map((m) => m.latest_photo), ...members.map((m) => m.avatar_url)].filter(Boolean));
  const sign = (p) => (p && signed[p]) || p;
  return {
    crew,
    members: members.map((m) => ({
      ...m,
      // The server's "today" is UTC; judge "checked in today" in the viewer's own timezone, like the feed does.
      checked_in_today: Boolean(m.last_check_in && new Date(m.last_check_in).toDateString() === new Date().toDateString()) || (m.checked_in_today && !m.last_check_in),
      latest_photo: sign(m.latest_photo), avatar_url: sign(m.avatar_url), isMe: m.user_id === userId,
    })),
    feed: feed.map((f) => ({ ...f, photo_path: sign(f.photo_path) })),
    messages: messagesRes.data ?? [],
    plan: planRes.data ?? null,
  };
}

export async function loadMyStats(supabase) {
  const rows = await rpc(supabase, 'my_stats');
  return rows[0] ?? null;
}

export async function loadMyProfile(supabase, userId) {
  const { data, error } = await supabase.from('profiles')
    .select('id,display_name,handle,avatar_url,bio,goal,split,days_per_week,protein_target_g,start_weight_kg,target_weight_kg,is_demo')
    .eq('id', userId).maybeSingle();
  if (error) throw error;
  return data;
}

export async function loadActivities(supabase, userId) {
  const { data, error } = await supabase.from('activities')
    .select('id,host_id,host_label,title,category,starts_at,location_name,area,distance_km,spots,fee_inr,visibility,cover_path,description,featured,latitude,longitude,activity_participants(user_id,status)')
    .gte('starts_at', new Date(Date.now() - 3600e3).toISOString())
    .order('starts_at', { ascending: true }).limit(50);
  if (error) throw error;
  return (data ?? []).map((a) => {
    const going = a.activity_participants?.filter((p) => p.status === 'going') ?? [];
    return { ...a, going: going.length, joined: going.some((p) => p.user_id === userId), left: Math.max(0, a.spots - going.length) };
  });
}

export async function joinActivity(supabase, activityId, userId) {
  const { error } = await supabase.from('activity_participants').insert({ activity_id: activityId, user_id: userId });
  if (error && error.code !== '23505') throw error;
}

export async function leaveActivity(supabase, activityId, userId) {
  const { error } = await supabase.from('activity_participants').delete().eq('activity_id', activityId).eq('user_id', userId);
  if (error) throw error;
}

/** The phone's position if the person allows it; null otherwise (never blocks hosting). */
function currentPosition() {
  if (typeof navigator === 'undefined' || !navigator.geolocation) return Promise.resolve(null);
  return new Promise((resolve) => {
    navigator.geolocation.getCurrentPosition(
      (pos) => resolve({ latitude: pos.coords.latitude, longitude: pos.coords.longitude }),
      () => resolve(null),
      { timeout: 6000, maximumAge: 300000 },
    );
  });
}

export async function hostActivity(supabase, userId, input) {
  const position = input.latitude != null ? null : await currentPosition();
  const { data, error } = await supabase.from('activities').insert({ host_id: userId, ...input, ...(position || {}) }).select('id').single();
  if (error) throw error;
  await joinActivity(supabase, data.id, userId);
  return data.id;
}

export async function sendCrewMessage(supabase, crewId, userId, body) {
  const { data, error } = await supabase.from('crew_messages')
    .insert({ crew_id: crewId, user_id: userId, body, kind: 'text' }).select('id,user_id,kind,body,created_at').single();
  if (error) throw error;
  return data;
}

export async function loadHeadToHead(supabase, otherId) {
  const rows = await rpc(supabase, 'head_to_head', { p_other: otherId });
  return rows[0] ?? null;
}

export async function loadMemberCards(supabase, crewFeed, memberId) {
  return crewFeed.filter((f) => f.kind === 'checkin' && f.user_id === memberId && f.photo_path).slice(0, 6);
}

/**
 * One hook for every social screen. Returns { status, data, reload, supabase }.
 * status: 'signed-out' | 'loading' | 'ready' | 'error'
 */
// Stale-while-revalidate cache so moving between social screens is instant.
let cache = { userId: null, data: null };

export function useSocialData(user) {
  const cached = user?.id && cache.userId === user.id ? cache.data : null;
  const [state, setState] = useState(cached ? { status: 'ready', data: cached, error: null } : { status: user?.id ? 'loading' : 'signed-out', data: null, error: null });
  const supabase = createSupabaseBrowserClient();

  const reload = useCallback(async () => {
    if (!user?.id || !supabase) { setState({ status: 'signed-out', data: null, error: null }); return; }
    setState((s) => ({ ...s, status: s.data ? 'ready' : 'loading' }));
    try {
      const [bundle, stats, profile, activities] = await Promise.all([
        loadCrewBundle(supabase, user.id), loadMyStats(supabase), loadMyProfile(supabase, user.id), loadActivities(supabase, user.id),
      ]);
      const data = { ...bundle, stats, profile, activities };
      cache = { userId: user.id, data };
      setState({ status: 'ready', data, error: null });
    } catch (error) {
      setState((s) => (s.data ? s : { status: 'error', data: null, error }));
    }
  }, [user?.id, supabase]);

  useEffect(() => { reload(); }, [reload]);

  // live crew chat
  const crewId = state.data?.crew?.id;
  useEffect(() => {
    if (!supabase || !crewId) return undefined;
    const channel = supabase.channel(`crew-chat:${crewId}`)
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'crew_messages', filter: `crew_id=eq.${crewId}` }, ({ new: msg }) => {
        setState((s) => (s.data && !s.data.messages.some((m) => m.id === msg.id)
          ? { ...s, data: { ...s.data, messages: [...s.data.messages, msg] } } : s));
      })
      .subscribe();
    return () => { supabase.removeChannel(channel); };
  }, [supabase, crewId]);

  const patch = useCallback((fn) => setState((s) => { if (!s.data) return s; const data = fn(s.data); cache = { userId: cache.userId, data }; return { ...s, data }; }), []);
  return { ...state, reload, patch, supabase };
}
