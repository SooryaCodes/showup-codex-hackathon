'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import { MonitorUp } from 'lucide-react';
import styles from '../../battle.module.css';
import { createBattleChannel, createBattleSupabaseClient, errorMessage, getBattleRoom } from '../../../../lib/battle/client';

export default function BattleScreenClient({ code }) {
  const normalizedCode = String(code || '').toUpperCase();
  const [room, setRoom] = useState(null);
  const [presence, setPresence] = useState({});
  const [message, setMessage] = useState('');

  const refresh = useCallback(async (supabase) => {
    const { room: next } = await getBattleRoom(supabase, normalizedCode);
    setRoom(next);
  }, [normalizedCode]);

  useEffect(() => {
    let active = true;
    let channel;
    let polling;
    async function connect() {
      try {
        const supabase = createBattleSupabaseClient();
        const { room: initial } = await getBattleRoom(supabase, normalizedCode);
        if (!active) return;
        setRoom(initial);
        channel = createBattleChannel(supabase, initial.id, null);
        channel
          .on('broadcast', { event: 'rep' }, () => {
            refresh(supabase).catch((error) => setMessage(errorMessage(error)));
          })
          .on('broadcast', { event: 'battle_state' }, () => {
            refresh(supabase).catch((error) => setMessage(errorMessage(error)));
          })
          .on('presence', { event: 'sync' }, () => {
            if (active) setPresence(channel.presenceState());
          })
          .subscribe((status) => {
            if (status === 'CHANNEL_ERROR' && active) {
              setMessage('Reconnecting to the live leaderboard…');
            }
          });
        polling = window.setInterval(() => refresh(supabase).catch(() => {}), 3000);
      } catch (error) {
        if (active) setMessage(errorMessage(error, 'Could not open the big-screen view.'));
      }
    }
    connect();
    return () => {
      active = false;
      if (polling) window.clearInterval(polling);
      if (channel) channel.unsubscribe();
    };
  }, [normalizedCode, refresh]);

  const players = useMemo(
    () => [...(room?.players || [])].sort((a, b) => (b.reps || 0) - (a.reps || 0)),
    [room?.players],
  );
  const onlineCount = Object.values(presence).flat().filter((item) => item.role === 'player').length;

  return (
    <main className={styles.screen}>
      <header className={styles.screenTop}>
        <div>
          <div className="live-label"><i className="live-dot" /> REP ROYALE · {room?.status?.toUpperCase() || 'LOADING'}</div>
          <h1 className={styles.screenTitle}>{room?.exercise || 'Battle leaderboard'}</h1>
        </div>
        <div style={{ textAlign: 'right' }}>
          <div className={styles.screenCode}>JOIN CODE · {normalizedCode}</div>
          <div className={styles.screenStatus}><MonitorUp size={15} style={{ verticalAlign: '-2px', marginRight: 6 }} />{onlineCount || room?.players?.length || 0} players connected</div>
        </div>
      </header>

      {message && <p className={styles.screenStatus} role="status">{message}</p>}
      <section className={styles.screenBoard} aria-label="Live leaderboard">
        {players.length ? players.slice(0, 8).map((player, index) => (
          <div className={styles.screenRow} key={player.id}>
            <span className={styles.screenRank}>{String(index + 1).padStart(2, '0')}</span>
            <span className={styles.screenName}>{player.display_name}</span>
            <span className={styles.screenReps}>{player.reps || 0}</span>
          </div>
        )) : (
          <p className={styles.screenEmpty}>Waiting for athletes to join the lobby…</p>
        )}
      </section>
      <p className={styles.screenStatus} style={{ textAlign: 'center', marginTop: '4vh' }}>
        {room?.status === 'completed' ? 'Final standings' : 'One rep at a time. Keep going.'}
      </p>
    </main>
  );
}
