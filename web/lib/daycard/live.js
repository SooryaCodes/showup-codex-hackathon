'use client';

import { useEffect, useState } from 'react';
import { createSupabaseBrowserClient } from '../supabase/client';
import { generateBuddyCaptions } from '../buddy';
import { DAYCARD_CAPTIONS, DAYCARD_STATS } from './config';
import { signPaths } from '../social/data';

/** Real Day Card stats + latest check-in photo for the signed-in user. Falls back to the sample card. */
export function useDayCardData() {
  const [state, setState] = useState({ stats: DAYCARD_STATS, captions: DAYCARD_CAPTIONS, photo: null, day: 1, live: false });
  useEffect(() => {
    let active = true;
    const supabase = createSupabaseBrowserClient();
    if (!supabase) return undefined;
    (async () => {
      const { data: auth } = await supabase.auth.getUser();
      const user = auth?.user; if (!user) return;
      const today = new Date(); today.setHours(0, 0, 0, 0);
      const [statsRes, lastRes, sessionRes, mealsRes, crewRes, profileRes, battleRes] = await Promise.all([
        supabase.rpc('my_stats'),
        supabase.from('check_ins').select('check_in_date,photo_path,caption').eq('user_id', user.id).not('photo_path', 'is', null).order('check_in_date', { ascending: false }).limit(1).maybeSingle(),
        supabase.from('workout_sessions').select('id,activity,duration_seconds,claimed_reps,started_at,session_entries(exercise,reps,weight_kg)').eq('user_id', user.id).order('started_at', { ascending: false }).limit(1).maybeSingle(),
        supabase.from('meals').select('meal_items(protein_g)').eq('user_id', user.id).gte('eaten_at', today.toISOString()),
        supabase.from('crew_members').select('crews(name)').eq('user_id', user.id).limit(1).maybeSingle(),
        supabase.from('profiles').select('protein_target_g').eq('id', user.id).maybeSingle(),
        supabase.from('battle_participants').select('placement,reps,completed_at').eq('user_id', user.id).not('completed_at', 'is', null).order('completed_at', { ascending: false }).limit(1).maybeSingle(),
      ]);
      const s = statsRes.data?.[0] || {};
      // Reps the camera just counted in today's check-in (set by the check-in flow).
      let justCounted = null;
      try { const v = window.sessionStorage.getItem('showup:lastReps'); if (v != null && lastRes.data?.check_in_date === new Date().toLocaleDateString('en-CA')) justCounted = Number(v) || 0; } catch { /* optional */ }
      const session = sessionRes.data;
      const top = (session?.session_entries || []).filter((e) => Number(e.weight_kg) > 0).sort((a, b) => Number(b.weight_kg) - Number(a.weight_kg))[0];
      const protein = Math.round((mealsRes.data || []).flatMap((m) => m.meal_items || []).reduce((t, i) => t + Number(i.protein_g || 0), 0));
      const battle = battleRes.data;
      const place = battle ? ['1st', '2nd', '3rd'][battle.placement - 1] || `${battle.placement}th` : null;
      const value = {
        workout: session?.activity?.replace(/ day$/i, '') || 'Workout',
        time: session?.duration_seconds ? `${Math.round(session.duration_seconds / 60)} min` : '—',
        lift: top ? `${top.exercise} ${Number(top.weight_kg)} kg` : '—',
        reps: String(justCounted ?? session?.claimed_reps ?? 0),
        streak: `${s.streak ?? 0} ${(s.streak ?? 0) === 1 ? 'day' : 'days'}`,
        crew: crewRes.data?.crews?.name || 'Solo',
        protein: `${protein} / ${profileRes.data?.protein_target_g || 120} g`,
        date: new Date().toLocaleDateString([], { day: 'numeric', month: 'short' }),
        battle: battle ? `${place} · ${battle.reps} reps` : '—',
      };
      const stats = DAYCARD_STATS.map((item) => ({ ...item, value: value[item.id] ?? item.value }));
      let photo = lastRes.data?.photo_path || null;
      if (photo) { const signed = await signPaths(supabase, [photo]); photo = signed[photo] || (photo.startsWith('/') || photo.startsWith('http') ? photo : null); }
      if (!active) return;
      setState((prev) => ({ ...prev, stats, photo, day: (s.streak ?? 0) || 1, live: true }));
      try {
        const res = await generateBuddyCaptions(Object.fromEntries(stats.map((x) => [x.label, x.value])));
        const c = res?.captions;
        if (active && c?.hype) setState((prev) => ({ ...prev, captions: { Hype: c.hype, Funny: c.funny, Savage: c.savage } }));
      } catch {
        if (active) setState((prev) => ({ ...prev, captions: {
          Hype: Number(value.reps) > 0 ? `Day ${value.streak.split(' ')[0]}. ${value.workout} done, ${value.reps} reps verified.` : `Day ${value.streak.split(' ')[0]}. ${value.workout} done.`,
          Funny: `Day ${value.streak.split(' ')[0]} of choosing the gym over my bed. Bed is furious.`,
          Savage: `${value.streak} straight. ${value.crew}, your move.`,
        } }));
      }
    })().catch(() => {});
    return () => { active = false; };
  }, []);
  return state;
}
