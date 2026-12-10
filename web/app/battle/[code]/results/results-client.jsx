'use client';

import { useCallback, useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import { ArrowRight, Crown, Share2 } from 'lucide-react';
import styles from '../../battle.module.css';
import {
  copyText,
  createBattleSupabaseClient,
  errorMessage,
  getBattleToken,
  getBattleRoom,
} from '../../../../lib/battle/client';

export default function ResultsClient({ code }) {
  const normalizedCode = String(code || '').toUpperCase();
  const [room, setRoom] = useState(null);
  const [message, setMessage] = useState('');

  const refresh = useCallback(async (supabase, guestToken) => {
    const result = await getBattleRoom(supabase, normalizedCode, guestToken);
    setRoom(result.room);
    return result;
  }, [normalizedCode]);

  useEffect(() => {
    let active = true;
    let interval;
    async function load() {
      try {
        const supabase = createBattleSupabaseClient();
        const guestToken = getBattleToken(normalizedCode);
        if (!active) return;
        async function sync() {
          const result = await getBattleRoom(supabase, normalizedCode, guestToken);
          if (!active) return 'completed';
          setRoom(result.room);
          if (result.room.status === 'completed') setMessage('');
          if (result.room.status !== 'completed' && result.room.ends_at && Date.parse(result.room.ends_at) <= Date.now() + result.serverOffset) {
            const { error } = await supabase.rpc('finish_battle', {
              p_battle_id: result.room.id,
              p_guest_token: guestToken,
            });
            if (error && !/timer has not ended/i.test(error.message || '')) throw error;
            const refreshed = await refresh(supabase, guestToken);
            return refreshed.room.status;
          } else if (result.room.status !== 'completed') {
            setMessage('The battle is still live. Results will appear as soon as the timer ends.');
          }
          return result.room.status;
        }
        const status = await sync();
        if (active && status !== 'completed') {
          interval = window.setInterval(async () => {
            try {
              const nextStatus = await sync();
              if (nextStatus === 'completed' && interval) {
                window.clearInterval(interval);
                interval = null;
              }
            } catch (error) {
              if (active) setMessage(errorMessage(error, 'Could not refresh battle results.'));
            }
          }, 1200);
        }
      } catch (error) {
        if (active) setMessage(errorMessage(error, 'Could not load battle results.'));
      }
    }
    load();
    return () => {
      active = false;
      if (interval) window.clearInterval(interval);
    };
  }, [normalizedCode, refresh]);

  const players = useMemo(
    () => [...(room?.players || [])].sort((a, b) => (b.reps || 0) - (a.reps || 0)),
    [room?.players],
  );
  const winner = players[0];
  const mine = players.find((player) => player.id === room?.viewer_player_id);
  const mineIndex = mine ? players.findIndex((player) => player.id === mine.id) : -1;
  const noReps = !winner || winner.reps <= 0;
  const solo = players.length <= 1;
  const isTie = !noReps && winner && players.filter((player) => player.reps === winner.reps).length > 1;
  const isWinner = !noReps && !solo && winner && mine && winner.id === mine.id && !isTie;
  const gap = winner && mine ? Math.max(0, winner.reps - mine.reps) : 0;
  const rankAt = (index) => {
    if (index < 0) return '—';
    let rank = 1;
    for (let current = 1; current <= index; current += 1) {
      if (players[current].reps !== players[current - 1].reps) rank += 1;
    }
    return rank;
  };

  async function shareResult() {
    const summary = winner && !noReps && !solo
      ? winner.display_name + ' won Rep Royale with ' + winner.reps + ' reps. Join the next battle: ' + window.location.origin + '/battle'
      : 'Join my next Rep Royale battle: ' + window.location.origin + '/battle';
    try {
      if (navigator.share) await navigator.share({ title: 'Rep Royale results', text: summary });
      else {
        await copyText(summary);
        setMessage('Battle result copied.');
      }
    } catch {
      // The share sheet was dismissed.
    }
  }

  if (!room) {
    return <main className="device"><div className="page screen-view"><p className="small">{message || 'Loading results…'}</p></div></main>;
  }

  if (room.status !== 'completed') {
    return (
      <main className="device">
        <div className="page screen-view">
          <header className="top"><span className="overline">Rep Royale</span><span className="pill wait">LIVE</span></header>
          <h1>Almost there</h1>
          <p className="small">{message || 'Results appear when the server timer ends.'}</p>
          <Link className="button full" href={'/battle/' + normalizedCode + '/live'}>Back to battle</Link>
        </div>
      </main>
    );
  }

  return (
    <main className="device">
      <div className="page screen-view view-results">
        <header className="top">
          <div className="top-copy"><span className="overline">Rep Royale · results</span><h1>Battle complete</h1></div>
          <Crown size={27} color="#5b3bff" aria-hidden="true" />
        </header>

        <section className="result-hero">
          <Crown className="crown" aria-hidden="true" />
          <span className="hint" style={{ color: '#9a9a9a' }}>{noReps ? 'Battle finished' : solo ? 'Solo battle' : isTie ? 'Tie game' : 'Winner'}</span>
          <div className="winner-line">
            <span className="winner">{noReps ? 'No reps counted' : solo ? `${mine?.reps ?? 0} ${room.exercise.toLowerCase()}` : isTie ? 'It’s a tie' : winner?.id === room.viewer_player_id ? 'You' : winner?.display_name || 'Battle winner'}</span>
            {noReps && <span className="small" style={{ color: '#9a9a9a' }}>Stand where the camera sees your whole body and try again.</span>}
            {!noReps && solo && <span className="small" style={{ color: '#9a9a9a' }}>Invite your crew next time to make it a race.</span>}
            {!noReps && !solo && mine && !isWinner && !isTie && <span className="small" style={{ color: '#9a9a9a' }}>beat you by {gap} {gap === 1 ? 'rep' : 'reps'}</span>}
            {isWinner && <span className="small" style={{ color: '#9a9a9a' }}>You took the top spot.</span>}
            {isTie && <span className="small" style={{ color: '#9a9a9a' }}>You tied for the top spot.</span>}
          </div>
          <div className="metrics">
            <div className="metric"><span className="hint">Your reps</span><b>{mine?.reps ?? 0}</b></div>
            <div className="metric"><span className="hint">Place</span><b>{rankAt(mineIndex)}</b></div>
            <div className="metric"><span className="hint">Form</span><b>{mine?.form_score ?? 0}<span className="unit">%</span></b></div>
          </div>
          <span className="hint" style={{ color: '#9a9a9a' }}>Counts were finalized by the battle server.</span>
        </section>

        <div className="board">
          {players.map((player, index) => (
            <div className="rank" key={player.id}>
              <span style={{ width: 18, color: index === 0 ? '#5b3bff' : '#6b6b6b' }}>{rankAt(index)}</span>
              <span className="spacer">{player.id === room.viewer_player_id ? 'You' : player.display_name}</span>
              <span className="hint">Form {player.form_score ?? 0}%</span>
              <strong className="num">{player.reps}</strong>
            </div>
          ))}
        </div>

        <Link className="daycard-link" href="/daycard">
          <span className="avatar you"><Crown size={18} /></span>
          <span className="box-copy" style={{ flex: 1 }}>
            <strong>Your Day Card is ready</strong>
            <span className="hint">Battle {isWinner ? 'win' : 'result'} · {mine?.reps ?? 0} {room.exercise.toLowerCase()}</span>
          </span>
          <ArrowRight size={18} />
        </Link>

        {message && <p className={styles.message} role="status">{message}</p>}
        <div className="result-actions">
          <Link className="button flex" href="/battle"><span className="dot" />Rematch</Link>
          <button className="button secondary" type="button" onClick={shareResult}><Share2 size={16} />Share</button>
        </div>
      </div>
    </main>
  );
}
