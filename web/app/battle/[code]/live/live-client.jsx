'use client';

import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { Check } from 'lucide-react';
import styles from '../../battle.module.css';
import StageIllustration from '../stage-illustration';
import { useRepCounter } from '../../../../lib/reps/use-rep-counter';
import {
  broadcastBattleEvent,
  createBattleChannel,
  createBattleSupabaseClient,
  errorMessage,
  getBattleToken,
  getBattleRoom,
  unwrapRpcRow,
} from '../../../../lib/battle/client';

function makeEventId() {
  if (globalThis.crypto?.randomUUID) return globalThis.crypto.randomUUID();
  return Date.now().toString(36) + '-' + Math.random().toString(36).slice(2);
}

function CameraCounterLayer({ exercise, onRep, onSnapshot }) {
  const counter = useRepCounter({ exercise, onRep });
  const canvasRef = useRef(null);

  useEffect(() => {
    onSnapshot({
      feedback: counter.feedback,
      status: counter.status,
      error: counter.error,
      retry: counter.retry,
    });
  }, [counter.error, counter.feedback, counter.retry, counter.status, onSnapshot]);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return undefined;
    let frame = 0;
    let width = 0;
    let height = 0;
    const connections = [
      [11, 12], [11, 13], [13, 15], [12, 14], [14, 16],
      [11, 23], [12, 24], [23, 24], [23, 25], [25, 27],
      [24, 26], [26, 28],
    ];
    const resize = () => {
      const rect = canvas.getBoundingClientRect();
      const ratio = window.devicePixelRatio || 1;
      width = rect.width;
      height = rect.height;
      canvas.width = Math.round(rect.width * ratio);
      canvas.height = Math.round(rect.height * ratio);
    };
    resize();
    const observer = new ResizeObserver(resize);
    observer.observe(canvas);
    const draw = () => {
      const context = canvas.getContext('2d');
      if (context) {
        const ratio = window.devicePixelRatio || 1;
        context.setTransform(ratio, 0, 0, ratio, 0, 0);
        context.clearRect(0, 0, width, height);
        const points = counter.landmarksRef.current;
        if (points?.length) {
          context.save();
          context.translate(width, 0);
          context.scale(-1, 1);
          context.lineWidth = Math.max(2, Math.min(width, height) * .006);
          context.lineCap = 'round';
          context.strokeStyle = 'rgba(255,255,255,.92)';
          connections.forEach(([a, b]) => {
            const first = points[a];
            const second = points[b];
            if (!first || !second || (first.visibility ?? 1) < .5 || (second.visibility ?? 1) < .5) return;
            context.beginPath();
            context.moveTo(first.x * width, first.y * height);
            context.lineTo(second.x * width, second.y * height);
            context.stroke();
          });
          points.forEach((point, index) => {
            if (![11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28].includes(index) || (point.visibility ?? 1) < .5) return;
            context.beginPath();
            context.arc(point.x * width, point.y * height, index === 23 || index === 24 ? 6 : 5, 0, Math.PI * 2);
            context.fillStyle = '#5b3bff';
            context.fill();
            context.lineWidth = 2;
            context.strokeStyle = 'white';
            context.stroke();
          });
          context.restore();
        }
      }
      frame = requestAnimationFrame(draw);
    };
    draw();
    return () => {
      cancelAnimationFrame(frame);
      observer.disconnect();
    };
  }, [counter.landmarksRef]);

  return (
    <>
      <video ref={counter.videoRef} playsInline muted autoPlay className={styles.cameraVideo} aria-label="Live camera view" />
      <canvas ref={canvasRef} className={styles.poseCanvas} aria-hidden="true" />
      {counter.status === 'error' && <StageIllustration />}
      {counter.error && (
        <button className="stage-title" type="button" onClick={counter.retry} style={{ position: 'absolute', zIndex: 4, top: '48%', left: '50%', transform: 'translateX(-50%)', maxWidth: '85%' }}>
          {counter.error} · Retry
        </button>
      )}
    </>
  );
}

export default function LiveBattleClient({ code }) {
  const router = useRouter();
  const normalizedCode = String(code || '').toUpperCase();
  const [room, setRoom] = useState(null);
  const [serverOffset, setServerOffset] = useState(0);
  const [secondsLeft, setSecondsLeft] = useState(60);
  const [elapsed, setElapsed] = useState(0);
  const [demo, setDemo] = useState(null);
  const [message, setMessage] = useState('');
  const [liveFeedback, setLiveFeedback] = useState('');
  const [cameraState, setCameraState] = useState({ feedback: 'Starting camera…', status: 'requesting-camera', error: '', retry: null });
  const channelRef = useRef(null);
  const supabaseRef = useRef(null);
  const guestTokenRef = useRef(null);
  const finishLock = useRef(false);
  const activationLock = useRef(false);
  const [refreshTick, setRefreshTick] = useState(0);

  const refresh = useCallback(async () => {
    if (!supabaseRef.current) return null;
    const result = await getBattleRoom(supabaseRef.current, normalizedCode, guestTokenRef.current);
    setRoom(result.room);
    setServerOffset(result.serverOffset);
    return result.room;
  }, [normalizedCode]);

  useEffect(() => {
    setDemo(new URLSearchParams(window.location.search).get('demo') === '1');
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
        const initial = await getBattleRoom(supabase, normalizedCode, guestToken);
        if (!active) return;
        setRoom(initial.room);
        setServerOffset(initial.serverOffset);
        const participant = initial.room.players?.find((player) => player.id === initial.room.viewer_player_id);
        if (!participant) {
          router.replace('/join/' + normalizedCode);
          return;
        }
        if (initial.room.status === 'completed') {
          router.replace('/battle/' + normalizedCode + '/results');
          return;
        }
        if (initial.room.status === 'lobby') {
          router.replace('/battle/' + normalizedCode);
          return;
        }
        channel = createBattleChannel(supabase, initial.room.id, participant.id);
        channelRef.current = channel;
        channel
          .on('broadcast', { event: 'rep' }, ({ payload }) => {
            if (!active || !payload?.player_id) return;
            setRoom((current) => {
              if (!current) return current;
              return {
                ...current,
                players: current.players.map((player) => (
                  player.id === payload.player_id
                    ? { ...player, reps: Math.max(player.reps || 0, payload.reps || 0) }
                    : player
                )).sort((a, b) => (b.reps || 0) - (a.reps || 0)),
              };
            });
          })
          .subscribe(async (status) => {
            if (status === 'SUBSCRIBED') {
              await channel.track({
                player_id: participant.id,
                display_name: participant.display_name,
                role: 'player',
                ready: true,
              });
            }
          });
        polling = window.setInterval(() => {
          refresh().catch(() => {});
        }, 3500);
        if (initial.room.status === 'countdown') {
          const untilStart = Date.parse(initial.room.starts_at) - (Date.now() + initial.serverOffset);
          if (untilStart <= 0) {
            await supabase.rpc('activate_battle', {
              p_battle_id: initial.room.id,
              p_guest_token: guestToken,
            });
          }
        }
      } catch (error) {
        if (active) setMessage(errorMessage(error, 'Could not join the live battle.'));
      }
    }
    connect();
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

  useEffect(() => {
    if (!room?.starts_at || !room?.ends_at) return;
    function tick() {
      const now = Date.now() + serverOffset;
      const startsAt = Date.parse(room.starts_at);
      const endsAt = Date.parse(room.ends_at);
      const remaining = Math.max(0, Math.ceil((endsAt - now) / 1000));
      const secondsElapsed = Math.max(0, Math.floor((now - startsAt) / 1000));
      setSecondsLeft(remaining);
      setElapsed(secondsElapsed);
      if (now >= startsAt && now < endsAt && room.status === 'countdown' && !activationLock.current) {
        activationLock.current = true;
        supabaseRef.current?.rpc('activate_battle', {
          p_battle_id: room.id,
          p_guest_token: guestTokenRef.current,
        }).then(({ error }) => {
          if (!error) setRoom((current) => current ? { ...current, status: 'live' } : current);
          else activationLock.current = false;
        });
      }
      if (remaining === 0 && !finishLock.current && supabaseRef.current) {
        finishLock.current = true;
        supabaseRef.current.rpc('finish_battle', {
          p_battle_id: room.id,
          p_guest_token: guestTokenRef.current,
        }).then(({ data, error }) => {
          if (error) {
            finishLock.current = false;
            if (/timer has not ended/i.test(error.message || '')) {
              window.setTimeout(() => setRefreshTick((value) => value + 1), 700);
            } else setMessage(errorMessage(error, 'Could not finish the battle.'));
            return;
          }
          setRoom(data);
          router.replace('/battle/' + normalizedCode + '/results');
        });
      }
    }
    tick();
    const timer = window.setInterval(tick, 200);
    return () => window.clearInterval(timer);
  }, [normalizedCode, refreshTick, room, router, serverOffset]);

  const handleRep = useCallback(async () => {
    if (!room || !room.viewer_player_id || !supabaseRef.current) return;
    const eventId = makeEventId();
    try {
      const { data, error } = await supabaseRef.current.rpc('record_battle_rep', {
        p_battle_id: room.id,
        p_event_id: eventId,
        p_guest_token: guestTokenRef.current,
      });
      if (error) throw error;
      const result = unwrapRpcRow(data);
      const player = room.players?.find((item) => item.id === room.viewer_player_id);
      const payload = {
        player_id: room.viewer_player_id,
        event_id: eventId,
        user: player?.display_name || 'Player',
        reps: result?.reps ?? (player?.reps || 0) + 1,
        ts: result?.recorded_at || new Date().toISOString(),
      };
      setLiveFeedback('Deep ' + room.exercise.toLowerCase().replace(/s$/, '') + ' ✓');
      if (channelRef.current) await broadcastBattleEvent(channelRef.current, 'rep', payload);
      setRoom((current) => current ? {
        ...current,
        players: current.players.map((item) => item.id === room.viewer_player_id
          ? { ...item, reps: payload.reps, form_score: 100 }
          : item).sort((a, b) => (b.reps || 0) - (a.reps || 0)),
      } : current);
      setRefreshTick((value) => value + 1);
    } catch (error) {
      setLiveFeedback(errorMessage(error, 'Rep did not count.'));
    }
  }, [room]);

  const updateCameraState = useCallback((state) => setCameraState(state), []);

  const players = room?.players || [];
  const myPlayer = players.find((player) => player.id === room?.viewer_player_id);
  const sortedPlayers = useMemo(
    () => [...players].sort((a, b) => (b.reps || 0) - (a.reps || 0)),
    [players],
  );
  const myRank = Math.max(1, sortedPlayers.findIndex((player) => player.id === room?.viewer_player_id) + 1);
  const ringLength = 226;
  const progress = room?.duration_seconds ? secondsLeft / room.duration_seconds : 1;
  const paceFor = (player) => elapsed > 0 ? Math.round((player.reps || 0) * 10 / elapsed) : 0;

  if (!room) {
    return <main className="stage-view"><div className="stage-bottom"><span className="stage-title">{message || 'Loading battle…'}</span></div></main>;
  }

  return (
    <main className="stage-view">
      <div className="stage">
        {demo === false && room && <CameraCounterLayer exercise={room.exercise} onRep={handleRep} onSnapshot={updateCameraState} />}
        <div className="stage-scrim" />
        {demo === true && <StageIllustration />}
        <div className="stage-top">
          <div className="live-stats">
            <span className="live-label"><i className="live-dot" /> LIVE · {room.exercise.toUpperCase()}</span>
            <div className="live-count">{myPlayer?.reps || 0}</div>
            <span className="pace">reps · {myRank}{myRank === 1 ? 'st' : myRank === 2 ? 'nd' : myRank === 3 ? 'rd' : 'th'} place</span>
          </div>
          <div className="timer" role="img" aria-label={secondsLeft + ' seconds left'} style={{ width: 84, height: 84, border: 0, background: 'transparent', right: 20, top: 56 }}>
            <svg width="84" height="84" viewBox="0 0 84 84" aria-hidden="true" style={{ position: 'absolute', inset: 0 }}>
              <circle cx="42" cy="42" r="36" fill="#0a0a0a" stroke="#333" strokeWidth="6" />
              <circle cx="42" cy="42" r="36" fill="none" stroke="white" strokeWidth="6" strokeLinecap="round"
                strokeDasharray={ringLength}
                strokeDashoffset={ringLength * (1 - Math.max(0, progress))}
                transform="rotate(-90 42 42)"
              />
            </svg>
            <span style={{ position: 'relative', font: '600 20px InterTight, Inter, sans-serif' }}>
              {Math.floor(secondsLeft / 60)}:{String(secondsLeft % 60).padStart(2, '0')}
            </span>
          </div>
        </div>

        <div style={{ position: 'absolute', right: 20, top: 220, zIndex: 2, display: 'grid', justifyItems: 'end', gap: 6 }}>
          <span className="stage-title" style={{ display: 'flex', alignItems: 'center', gap: 6 }}><Check size={15} color="#5b3bff" />{liveFeedback || (demo ? 'Demo mode · tap to count reps' : cameraState.feedback || 'Get full body in frame')}</span>
          {message && <span className="stage-title" role="alert">{message}</span>}
          {demo === true && <button className={styles.demoTap} type="button" onClick={handleRep}>Demo tap · count rep</button>}
          {demo === true && <span className={styles.stageHint}>Demo mode · tap to test live scoring</span>}
          {demo === false && cameraState.status === 'loading-model' && <span className={styles.stageHint}>Loading pose tracking…</span>}
        </div>

        <section className="leaderboard">
          <div style={{ display: 'flex', justifyContent: 'space-between', padding: '0 8px 3px', fontSize: 11, color: '#8a8a8a', fontWeight: 600, letterSpacing: '.06em' }}>
            <span>LEADERBOARD</span><span>PACE / 10 S</span>
          </div>
          {sortedPlayers.slice(0, 5).map((player, index) => (
            <div className={'rank' + (player.id === room.viewer_player_id ? ' you' : '')} key={player.id}>
              <span style={{ width: 14, color: index === 0 ? '#9a8bff' : '#aaa' }}>{index + 1}</span>
              <span className="spacer">{player.id === room.viewer_player_id ? 'You' : player.display_name}</span>
              <span style={{ width: 32, textAlign: 'right', color: '#8a8a8a' }}>{paceFor(player)}</span>
              <strong className="num">{player.reps || 0}</strong>
            </div>
          ))}
          <Link href={'/battle/' + normalizedCode + '/results'} style={{ display: 'block', textAlign: 'center', color: '#8a8a8a', fontSize: 12, paddingTop: 5 }}>
            Results appear when the timer ends
          </Link>
        </section>
      </div>
    </main>
  );
}
