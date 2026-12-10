'use client';

import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { Check, Copy, Link2, MonitorUp, X } from 'lucide-react';
import styles from '../battle.module.css';
import {
  battleInviteLink,
  copyText,
  createBattleChannel,
  createBattleSupabaseClient,
  errorMessage,
  getBattleToken,
  getBattleRoom,
} from '../../../lib/battle/client';
import { dicebear } from '../../../lib/avatar';

const EXERCISES = [
  { value: 'Squats', label: 'Squats' },
  { value: 'Push-ups', label: 'Push-ups' },
  { value: 'Jumping jacks', label: 'Jacks' },
];

export default function BattleLobbyClient({ code }) {
  const router = useRouter();
  const normalizedCode = String(code || '').trim().toUpperCase();
  const [room, setRoom] = useState(null);
  const [presence, setPresence] = useState({});
  const [ready, setReady] = useState(false);
  const [connected, setConnected] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [shareUrl, setShareUrl] = useState('');
  const [copied, setCopied] = useState(false);
  const [qrFailed, setQrFailed] = useState(false);
  const channelRef = useRef(null);
  const supabaseRef = useRef(null);
  const guestTokenRef = useRef(null);

  const refresh = useCallback(async () => {
    if (!supabaseRef.current) return;
    const { room: nextRoom } = await getBattleRoom(supabaseRef.current, normalizedCode, guestTokenRef.current);
    setRoom(nextRoom);
    if (nextRoom.status === 'countdown') {
      router.replace('/battle/' + normalizedCode + '/countdown');
    } else if (nextRoom.status === 'live') {
      router.replace('/battle/' + normalizedCode + '/live');
    } else if (nextRoom.status === 'completed') {
      router.replace('/battle/' + normalizedCode + '/results');
    }
  }, [normalizedCode, router]);

  useEffect(() => {
    let active = true;
    let channel;
    let polling;
    async function connect() {
      try {
        const supabase = createBattleSupabaseClient();
        const guestToken = getBattleToken(normalizedCode);
        if (!guestToken) {
          router.replace('/join/' + normalizedCode);
          return;
        }
        if (!active) return;
        supabaseRef.current = supabase;
        guestTokenRef.current = guestToken;
        const { room: initialRoom } = await getBattleRoom(supabase, normalizedCode, guestToken);
        if (!active) return;
        setRoom(initialRoom);
        const participant = initialRoom.players?.find((player) => player.id === initialRoom.viewer_player_id);
        if (!participant) {
          router.replace('/join/' + normalizedCode);
          return;
        }

        channel = createBattleChannel(supabase, initialRoom.id, participant.id);
        channelRef.current = channel;
        channel
          .on('presence', { event: 'sync' }, () => {
            if (active) setPresence(channel.presenceState());
          })
          .subscribe(async (status) => {
            if (!active) return;
            setConnected(status === 'SUBSCRIBED');
            if (status === 'SUBSCRIBED') {
              await channel.track({
                player_id: participant.id,
                display_name: participant.display_name,
                ready: false,
                role: 'player',
              });
              if (active) setPresence(channel.presenceState());
            }
          });
        polling = window.setInterval(() => refresh().catch((err) => setMessage(errorMessage(err))), 1400);
      } catch (error) {
        if (active) setMessage(errorMessage(error, 'Could not load this lobby.'));
      }
    }
    connect();
    setShareUrl(battleInviteLink(normalizedCode));
    return () => {
      active = false;
      if (polling) window.clearInterval(polling);
      if (channel) {
        channel.untrack();
        channel.unsubscribe();
      }
      channelRef.current = null;
    };
  }, [normalizedCode, refresh, router]);

  const presenceByPlayer = useMemo(() => {
    const map = new Map();
    Object.values(presence || {}).flat().forEach((item) => {
      if (item.player_id) map.set(item.player_id, item);
    });
    return map;
  }, [presence]);

  const myPlayer = room?.players?.find((player) => player.id === room?.viewer_player_id);
  const isHost = room?.owner_player_id === room?.viewer_player_id;
  const onlineCount = room?.players?.filter((player) => presenceByPlayer.has(player.id)).length || 0;
  const readyCount = room?.players?.filter((player) => presenceByPlayer.get(player.id)?.ready).length || 0;
  const joinUrl = shareUrl || '/join/' + normalizedCode;

  async function changeExercise(exercise) {
    if (!isHost || !room || exercise === room.exercise) return;
    setBusy(true);
    setMessage('');
    try {
      const { error } = await supabaseRef.current.rpc('set_battle_exercise', {
        p_battle_id: room.id,
        p_exercise: exercise,
        p_guest_token: guestTokenRef.current,
      });
      if (error) throw error;
      await refresh();
    } catch (error) {
      setMessage(errorMessage(error));
    } finally {
      setBusy(false);
    }
  }

  async function toggleReady() {
    const nextReady = !ready;
    setReady(nextReady);
    if (!channelRef.current || !myPlayer) return;
    const status = await channelRef.current.track({
      player_id: myPlayer.id,
      display_name: myPlayer.display_name,
      ready: nextReady,
      role: 'player',
    });
    if (status !== 'ok') setMessage('Could not update your ready status.');
  }

  async function startBattle() {
    if (!room || !isHost) return;
    setBusy(true);
    setMessage('');
    try {
      const { error } = await supabaseRef.current.rpc('start_battle', {
        p_battle_id: room.id,
        p_guest_token: guestTokenRef.current,
      });
      if (error) throw error;
      router.push('/battle/' + normalizedCode + '/countdown');
    } catch (error) {
      setMessage(errorMessage(error));
      setBusy(false);
    }
  }

  async function shareInvite() {
    try {
      if (navigator.share) {
        await navigator.share({ title: 'Join my Rep Royale battle', url: joinUrl });
      } else {
        await copyText(joinUrl);
        setCopied(true);
        window.setTimeout(() => setCopied(false), 1800);
      }
    } catch {
      // The share sheet can be dismissed without copying.
    }
  }

  if (!room && !message) {
    return <main className="device"><div className="page screen-view"><p className="small">Opening lobby…</p></div></main>;
  }

  return (
    <main className="device">
      <div className="page screen-view view-lobby">
        <header className="top">
          <Link className="round-icon" href="/battle" aria-label="Leave lobby"><X size={18} /></Link>
          <span className="lobby-open"><i className="dot" />{connected ? 'Lobby open' : 'Connecting…'}</span>
          <button className="round-icon" type="button" aria-label="Share invite" onClick={shareInvite}>
            {copied ? <Check size={18} /> : <Copy size={18} />}
          </button>
        </header>

        <div className="modes" role="group" aria-label="Battle exercise">
          {EXERCISES.map((item) => (
            <button
              key={item.value}
              className={'mode' + (room.exercise === item.value ? ' selected' : '')}
              type="button"
              aria-pressed={room.exercise === item.value}
              disabled={!isHost || busy}
              onClick={() => changeExercise(item.value)}
            >
              {item.label}
            </button>
          ))}
        </div>

        <section className="qr-card">
          <span className="hint" style={{ color: '#9a9a9a' }}>
            {room.exercise} · {room.duration_seconds} seconds · most reps wins
          </span>
          <div className="qr" role="img" aria-label={'QR code to join battle ' + normalizedCode}>
            {!qrFailed ? (
              <img
                src={'https://api.qrserver.com/v1/create-qr-code/?size=224x224&margin=0&data=' + encodeURIComponent(joinUrl)}
                alt=""
                width="110"
                height="110"
                onError={() => setQrFailed(true)}
              />
            ) : <span className={styles.message}>Scan not available</span>}
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 3 }}>
            <span className="hint" style={{ color: '#9a9a9a' }}>Scan, or enter code</span>
            <span className="code" aria-label={'Join code ' + normalizedCode}>{normalizedCode}</span>
          </div>
          <button className={styles.shareInvite} type="button" onClick={shareInvite}>
            <Link2 size={13} style={{ verticalAlign: '-2px', marginRight: 5 }} />{copied ? 'Invite link copied' : 'Share invite link'}
          </button>
        </section>

        <div className="section-heading">
          <h2>Players</h2>
          <span className="small">{room.players?.length || 0} joined · {readyCount} ready</span>
        </div>
        <div className="players">
          {(room.players || []).map((player, index) => {
            const state = presenceByPlayer.get(player.id);
            const isYou = player.id === room.viewer_player_id;
            return (
              <div className="player" key={player.id}>
                <img className={'avatar' + (isYou ? ' you' : '')} src={dicebear(player.user_id || player.id)} alt="" width={30} height={30} />
                <span className="spacer">{isYou ? 'You' : player.display_name}{player.is_host ? ' · Host' : ''}</span>
                <span className="camera-status small">{state ? 'Online' : 'Offline'}</span>
                <span className={'pill' + (state?.ready ? '' : ' wait')}>
                  {state?.ready ? 'Ready' : state ? 'Joining' : 'Away'}
                </span>
              </div>
            );
          })}
          {!room.players?.length && <p className="small">No players yet.</p>}
        </div>

        {message && <p className={styles.message + ' ' + styles.messageError} role="alert">{message}</p>}
        <div className="bottom-action">
          <span className="hint" style={{ textAlign: 'center' }}>
            Prop your phone 2 m away so your whole body is in frame
          </span>
          <div className="button-row">
            {!isHost && (
              <button className="button secondary flex" type="button" onClick={toggleReady}>
                {ready ? 'Ready ✓' : 'I’m ready'}
              </button>
            )}
            <button className="button full flex" type="button" onClick={isHost ? startBattle : shareInvite} disabled={busy || (isHost && onlineCount < 1)}>
              {isHost ? <><span className="dot" />{busy ? 'Starting…' : 'Start battle'}</> : 'Waiting for host'}
            </button>
          </div>
          <Link className="small" href={'/battle/' + normalizedCode + '/screen'} style={{ textAlign: 'center', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6 }}>
            <MonitorUp size={14} /> Open big-screen judge view
          </Link>
          {!isHost && <span className="small" style={{ textAlign: 'center' }}>The host will start the 3-2-1 countdown.</span>}
        </div>
      </div>
    </main>
  );
}
