'use client';

import { useEffect, useState } from 'react';
import { createSupabaseBrowserClient } from '../supabase/client';
import { dicebear } from '../avatar';

const SPLITS = {
  PPL: ['Push', 'Pull', 'Legs', 'Push', 'Pull', 'Legs', 'Rest'],
  'Upper/Lower': ['Upper', 'Lower', 'Rest', 'Upper', 'Lower', 'Cardio', 'Rest'],
  'Full body': ['Full body', 'Rest', 'Full body', 'Rest', 'Full body', 'Cardio', 'Rest'],
};

const iso = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
function weekStart(now = new Date()) {
  const d = new Date(now); d.setHours(0, 0, 0, 0);
  d.setDate(d.getDate() - ((d.getDay() + 6) % 7)); // Monday
  return d;
}
function greeting(h) { return h < 5 ? 'Late night' : h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening'; }

/** Everything the Today screen shows, from Supabase. null fields mean "not available yet". */
export function useTodayData() {
  const [data, setData] = useState(null);
  useEffect(() => {
    let active = true;
    const supabase = createSupabaseBrowserClient();
    if (!supabase) return undefined;
    (async () => {
      const { data: auth } = await supabase.auth.getUser();
      const user = auth?.user;
      if (!user) { if (active) setData({ signedIn: false }); return; }
      const now = new Date();
      const start = weekStart(now);
      const today0 = new Date(now); today0.setHours(0, 0, 0, 0);
      const tz = Intl.DateTimeFormat().resolvedOptions().timeZone || 'Asia/Kolkata';
      const [profileRes, statsRes, weekRes, mealsRes, sessionsRes, crewRes, progressRes] = await Promise.all([
        supabase.from('profiles').select('display_name,avatar_url,split,days_per_week,protein_target_g').eq('id', user.id).maybeSingle(),
        supabase.rpc('my_stats'),
        supabase.from('check_ins').select('check_in_date').eq('user_id', user.id).gte('check_in_date', iso(start)),
        supabase.from('meals').select('meal_items(protein_g)').eq('user_id', user.id).gte('eaten_at', today0.toISOString()),
        supabase.from('workout_sessions').select('id').eq('user_id', user.id).gte('started_at', start.toISOString()),
        supabase.from('crew_members').select('crew_id,crews(name)').eq('user_id', user.id).order('joined_at', { ascending: true }).limit(1).maybeSingle(),
        supabase.rpc('my_progress', { p_tz: tz }),
      ]);
      // Latest photo check-in, for the camera thumbnail, Day Card and Posted screens.
      const lastPhotoRes = await supabase.from('check_ins').select('check_in_date,photo_path').eq('user_id', user.id)
        .not('photo_path', 'is', null).order('check_in_date', { ascending: false }).limit(1).maybeSingle();
      let lastPhotoUrl = null; let lastPhotoDate = null;
      const lastPath = lastPhotoRes.data?.photo_path;
      if (lastPath) {
        lastPhotoDate = lastPhotoRes.data.check_in_date;
        if (/^https?:|^\//.test(lastPath)) lastPhotoUrl = lastPath;
        else {
          const { data: signed } = await supabase.storage.from('progress').createSignedUrl(lastPath, 3600);
          lastPhotoUrl = signed?.signedUrl || null;
        }
      }
      const profile = profileRes.data || {};
      const stats = statsRes.data?.[0] || {};
      const doneDays = new Set((weekRes.data || []).map((r) => r.check_in_date));
      const week = Array.from({ length: 7 }, (_, i) => { const d = new Date(start); d.setDate(start.getDate() + i); return { key: iso(d), done: doneDays.has(iso(d)), today: iso(d) === iso(now), future: d > now }; });
      const protein = Math.round((mealsRes.data || []).flatMap((m) => m.meal_items || []).reduce((s, i) => s + Number(i.protein_g || 0), 0));
      const proteinTarget = profile.protein_target_g || 120;
      const split = SPLITS[profile.split] || SPLITS.PPL;
      const todaySplit = split[(now.getDay() + 6) % 7];

      let challenge = null; let plan = null; let crewName = null; let crewOthers = [];
      const crewId = crewRes.data?.crew_id;
      if (crewId) {
        crewName = crewRes.data?.crews?.name || null;
        const [chRes, planRes, overviewRes] = await Promise.all([
          supabase.from('challenges').select('id,title,ends_at,metric,challenge_participants(user_id,progress_value)')
            .eq('crew_id', crewId).eq('status', 'active').eq('challenge_type', 'reps').gt('ends_at', now.toISOString()).order('ends_at').limit(1).maybeSingle(),
          supabase.from('activities').select('id,title,starts_at,activity_participants(user_id)').eq('crew_id', crewId)
            .gte('starts_at', new Date(now.getTime() - 2 * 3600e3).toISOString()).order('starts_at').limit(1).maybeSingle(),
          supabase.rpc('crew_overview', { p_crew_id: crewId }),
        ]);
        const names = Object.fromEntries((overviewRes.data || []).map((m) => [m.user_id, m.display_name]));
        crewOthers = (overviewRes.data || []).filter((m) => m.user_id !== user.id).map((m) => m.display_name).filter(Boolean);
        if (chRes.data) {
          const parts = chRes.data.challenge_participants || [];
          const best = parts.reduce((b, p) => (Number(p.progress_value) > Number(b?.progress_value || -1) ? p : b), null);
          const mine = parts.find((p) => p.user_id === user.id);
          const hoursLeft = Math.max(0, Math.round((new Date(chRes.data.ends_at) - now) / 3600e3));
          challenge = { title: chRes.data.title, hoursLeft, best: best ? Number(best.progress_value) : null, bestName: best ? (best.user_id === user.id ? 'you' : names[best.user_id]) : null, mine: mine ? Number(mine.progress_value) : null };
        }
        if (planRes.data) {
          const goingIds = (planRes.data.activity_participants || []).map((p) => p.user_id);
          const others = goingIds.filter((id) => id !== user.id).map((id) => names[id]).filter(Boolean);
          plan = { title: planRes.data.title, time: new Date(planRes.data.starts_at).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }), going: goingIds.length, others };
        }
      }
      if (!active) return;
      setData({
        signedIn: true,
        name: (profile.display_name || user.email?.split('@')[0] || 'there').split(' ')[0],
        initial: (profile.display_name || user.email || 'S')[0].toUpperCase(),
        avatar: profile.avatar_url || dicebear(user.id),
        dateLabel: now.toLocaleDateString([], { weekday: 'long', day: 'numeric', month: 'short' }),
        greeting: greeting(now.getHours()),
        streak: stats.streak ?? 0,
        checkedInToday: doneDays.has(iso(now)),
        week, todaySplit,
        protein, proteinTarget, proteinLeft: Math.max(0, proteinTarget - protein),
        sessions: Math.max(sessionsRes.data?.length ?? 0, doneDays.size), sessionGoal: profile.days_per_week || 5,
        crewName, crewId: crewId || null, crewOthers, challenge, plan,
        lastPhotoUrl, lastPhotoDate, todayPhotoUrl: lastPhotoDate === iso(now) ? lastPhotoUrl : null,
        timeLabel: now.toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit', hour12: true }),
        nextDay: doneDays.has(iso(now)) ? (stats.streak ?? 0) : (stats.streak ?? 0) + 1,
        progress: progressRes.data?.[0] || null,
      });
    })().catch(() => { if (active) setData({ signedIn: true, error: true }); });
    return () => { active = false; };
  }, []);
  return data;
}
