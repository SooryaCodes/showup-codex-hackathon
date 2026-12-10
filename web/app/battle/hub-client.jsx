'use client';

import { useEffect, useState } from 'react';
import { createSupabaseBrowserClient } from '../../lib/supabase/client';
import { useRouter } from 'next/navigation';
import { ArrowRight, Clock3, QrCode, Trophy, Users } from 'lucide-react';
import styles from './battle.module.css';
import {
  createBattleSupabaseClient,
  createGuestToken,
  errorMessage,
  storeBattleToken,
  unwrapRpcRow,
} from '../../lib/battle/client';

const EXERCISES = ['Squats', 'Push-ups', 'Jumping jacks'];

export default function BattleHubClient() {
  const router = useRouter();
  const [name, setName] = useState('');
  const [exercise, setExercise] = useState(EXERCISES[0]);
  const [code, setCode] = useState('');
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [isError, setIsError] = useState(false);

  // Fill in the signed-in person's name so they don't have to type it.
  useEffect(() => {
    const supabase = createSupabaseBrowserClient();
    if (!supabase) return;
    let cancelled = false;
    supabase.auth.getUser().then(async ({ data }) => {
      const user = data?.user;
      if (!user || cancelled) return;
      const { data: profile } = await supabase.from('profiles').select('display_name').eq('id', user.id).maybeSingle();
      const fallback = user.email ? user.email.split('@')[0] : '';
      if (!cancelled) setName((current) => current || profile?.display_name || fallback);
    }).catch(() => {});
    return () => { cancelled = true; };
  }, []);

  async function createBattle(event) {
    event.preventDefault();
    setBusy(true);
    setMessage('');
    setIsError(false);
    try {
      const supabase = createBattleSupabaseClient();
      const guestToken = createGuestToken();
      const { data, error } = await supabase.rpc('create_royale_guest_battle', {
        p_exercise: exercise,
        p_display_name: name.trim() || 'Showup athlete',
        p_duration_seconds: 60,
        p_guest_token: guestToken,
      });
      if (error) throw error;
      const created = unwrapRpcRow(data);
      if (!created?.join_code) throw new Error('Battle was created, but its join code was missing.');
      storeBattleToken(created.join_code, guestToken);
      router.push('/battle/' + created.join_code);
    } catch (error) {
      setIsError(true);
      setMessage(errorMessage(error));
      setBusy(false);
    }
  }

  function joinWithCode(event) {
    event.preventDefault();
    const normalized = code.trim().toUpperCase();
    if (!/^[A-HJ-NP-Z]{4}$/.test(normalized)) {
      setIsError(true);
      setMessage('Enter the four-letter code from the host.');
      return;
    }
    router.push('/join/' + normalized);
  }

  return (
    <main className="device">
      <div className="page screen-view view-hub">
        <header className="top">
          <div className="top-copy">
            <span className="overline">Camera-counted reps only</span>
            <h1>Rep Royale</h1>
          </div>
          <span className="round-icon" aria-hidden="true"><Trophy size={19} /></span>
        </header>

        <section className="hero" aria-labelledby="hero-title">
          <Trophy className="hero-trophy" aria-hidden="true" />
          <div className="hero-copy">
            <span className="meta">Live · up to 8 players</span>
            <h2 id="hero-title" className="hero-title">Battle your crew live</h2>
            <p className="hero-desc">Everyone props a phone up. The camera counts every rep.</p>
          </div>
          <form className={styles.hubForm} onSubmit={createBattle}>
            <label className={styles.fieldLabel}>
              Your name
              <input
                className={styles.fieldControl}
                value={name}
                onChange={(event) => setName(event.target.value)}
                maxLength={32}
                placeholder="Your name"
                autoComplete="nickname"
              />
            </label>
            <label className={styles.fieldLabel}>
              Exercise
              <select className={styles.fieldControl} value={exercise} onChange={(event) => setExercise(event.target.value)}>
                {EXERCISES.map((item) => <option key={item}>{item}</option>)}
              </select>
            </label>
            <button className="button light full" type="submit" disabled={busy}>
              <span className="dot" />{busy ? 'Creating battle…' : 'Start battle'}
            </button>
          </form>
        </section>

        {(() => {
          // A different exercise each day, the same for everyone.
          const day = Math.floor((Date.now() + 5.5 * 3600e3) / 86400e3);
          const pick = EXERCISES[day % EXERCISES.length];
          return (
            <button type="button" className="box" aria-label={`Today's challenge: 60 seconds of ${pick}. Tap to pick it.`} onClick={() => setExercise(pick)} style={{ textAlign: 'left', background: '#fff', width: '100%' }}>
              <div className="box-copy">
                <span className="hint">Today's challenge</span>
                <strong>60 seconds of {pick.toLowerCase()}</strong>
                <span className="small">{exercise === pick ? 'Selected above · most reps wins' : 'Tap to use it for your battle'}</span>
              </div>
              <Clock3 aria-hidden="true" size={22} />
            </button>
          );
        })()}

        <section className="section-heading">
          <h2>Join a battle</h2>
          <span className="small">No install needed</span>
        </section>
        <form className={styles.joinBlock} onSubmit={joinWithCode}>
          <label className={styles.srOnly} htmlFor="battle-code">Four-letter battle code</label>
          <input
            id="battle-code"
            className={styles.joinCode}
            value={code}
            onChange={(event) => setCode(event.target.value.toUpperCase().replace(/[^A-Z]/g, '').slice(0, 4))}
            placeholder="CODE"
            maxLength={4}
            autoCapitalize="characters"
            autoComplete="off"
          />
          <button className="button" type="submit"><QrCode size={17} /> Enter code</button>
        </form>
        {message && <p className={styles.message + (isError ? ' ' + styles.messageError : '')} role="status">{message}</p>}

        <div className="recent">
          <div className="recent-card">
            <span className="small"><Users size={12} /> Up to 8 players</span>
            <span className="recent-place">60 sec</span>
            <span className="small">Synchronized timer</span>
          </div>
          <div className="recent-card">
            <span className="small">Live rankings</span>
            <span className="recent-place"><ArrowRight size={18} /></span>
            <span className="small">Watch on a big screen</span>
          </div>
        </div>
      </div>
    </main>
  );
}
