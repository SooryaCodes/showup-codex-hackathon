'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { Check, X } from 'lucide-react';
import StageIllustration from '../stage-illustration';
import {
  createBattleChannel,
  createBattleSupabaseClient,
  errorMessage,
  getBattleToken,
  getBattleRoom,
} from '../../../../lib/battle/client';

export default function CountdownClient({ code }) {
  const router = useRouter();
  const normalizedCode = String(code || '').toUpperCase();
  const [room, setRoom] = useState(null);
  const [serverOffset, setServerOffset] = useState(0);
  const [remaining, setRemaining] = useState(3);
  const [message, setMessage] = useState('');
  const [readyPlayers, setReadyPlayers] = useState(0);
  const intervalRef = useRef(null);
  const guestTokenRef = useRef(null);

  const refresh = useCallback(async (supabase) => {
    const result = await getBattleRoom(supabase, normalizedCode, guestTokenRef.current);
    setRoom(result.room);
    setServerOffset(result.serverOffset);
    if (result.room.status === 'completed') {
      router.replace('/battle/' + normalizedCode + '/results');
    } else if (result.room.status === 'live') {
      router.replace('/battle/' + normalizedCode + '/live');
    } else if (result.room.status === 'lobby') {
      router.replace('/battle/' + normalizedCode);
    }
    return result;
  }, [normalizedCode, router]);

  useEffect(() => {
    let active = true;
    let channel;
    let supabase;
    async function connect() {
      try {
        supabase = createBattleSupabaseClient();
        const guestToken = getBattleToken(normalizedCode);
        if (!guestToken) {
          router.replace('/join/' + normalizedCode);
          return;
        }
        guestTokenRef.current = guestToken;
        const initial = await refresh(supabase);
        const initialRoom = initial.room;
        if (!active) return;
        const myPlayer = initialRoom.players?.find((player) => player.id === initialRoom.viewer_player_id);
        if (!myPlayer) {
          router.replace('/join/' + normalizedCode);
          return;
        }
        channel = createBattleChannel(supabase, initialRoom.id, myPlayer.id);
        channel
          .on('presence', { event: 'sync' }, () => {
            if (!active) return;
            const state = channel.presenceState();
            const entries = Object.values(state).flat();
            setReadyPlayers(entries.filter((person) => person.role === 'player' && person.ready).length);
          })
          .subscribe(async (status) => {
            if (status === 'SUBSCRIBED') {
              await channel.track({
                player_id: myPlayer.id,
                display_name: myPlayer.display_name,
                role: 'player',
                ready: true,
              });
            } else if (status === 'CHANNEL_ERROR' && active) {
              setMessage('Realtime is reconnecting. The server timer stays in sync.');
            }
          });
        if (initialRoom.status === 'countdown' && Date.parse(initialRoom.starts_at) <= Date.now() + initial.serverOffset) {
          await supabase.rpc('activate_battle', {
            p_battle_id: initialRoom.id,
            p_guest_token: guestToken,
          });
        }
      } catch (error) {
        if (active) setMessage(errorMessage(error, 'Could not load the countdown.'));
      }
    }
    connect();
    return () => {
      active = false;
      if (intervalRef.current) window.clearInterval(intervalRef.current);
      if (channel) {
        channel.untrack();
        channel.unsubscribe();
      }
    };
  }, [normalizedCode, refresh, router]);

  useEffect(() => {
    if (!room?.starts_at) return;
    function tick() {
      const startsAt = Date.parse(room.starts_at);
      const now = Date.now() + serverOffset;
      const seconds = Math.max(0, Math.ceil((startsAt - now) / 1000));
      setRemaining(seconds);
      if (seconds <= 0) router.replace('/battle/' + normalizedCode + '/live');
    }
    tick();
    intervalRef.current = window.setInterval(tick, 100);
    return () => window.clearInterval(intervalRef.current);
  }, [normalizedCode, room?.starts_at, router, serverOffset]);

  return (
    <main className="stage-view">
      <div className="stage">
        <div className="stage-scrim" />
        <StageIllustration />
        <header className="stage-top">
          <Link className="round-icon" href={'/battle/' + normalizedCode} aria-label="Return to lobby"><X size={18} /></Link>
          <span className="stage-title">{room?.exercise || 'Battle'} · {room?.duration_seconds || 60} s</span>
          <span className="stage-title">{Math.min(readyPlayers || room?.players?.length || 0, room?.players?.length || 1)}/{room?.players?.length || 1} ready</span>
        </header>

        <div className="countdown">
          <small>Battle starts in</small>
          <strong key={remaining}>{Math.max(1, remaining)}</strong>
        </div>

        <div className="stage-bottom">
          <div className="stage-title">
            <Check size={17} color="#5b3bff" />
            All players are in
          </div>
          {message
            ? <span className="stageHint" role="status">{message}</span>
            : <span className="stageHint">The timer is synced for everyone.</span>}
        </div>
      </div>
    </main>
  );
}
