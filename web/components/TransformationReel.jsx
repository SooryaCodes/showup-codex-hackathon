'use client';

import { useEffect, useRef, useState } from 'react';
import { Download, Pause, Play, Share2, X } from 'lucide-react';

const W = 1080;
const H = 1920;
const BPM = 120;
const BEAT = 60 / BPM; // one photo per beat
const INTRO = 4 * BEAT;
const OUTRO = 8 * BEAT;
const MAX_PHOTOS = 36;
const VIOLET = '#5B3BFF';

function pick(days) {
  if (days.length <= MAX_PHOTOS) return days;
  // Keep the first and last day, sample evenly in between.
  const out = [];
  for (let i = 0; i < MAX_PHOTOS; i += 1) out.push(days[Math.round((i * (days.length - 1)) / (MAX_PHOTOS - 1))]);
  return out;
}

function loadImage(src) {
  return new Promise((resolve) => {
    const img = new Image();
    if (/^https?:/.test(src) && !src.startsWith(window.location.origin)) img.crossOrigin = 'anonymous';
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = src;
  });
}

function cover(ctx, img, x, y, w, h, zoom = 1) {
  const r = Math.max(w / img.width, h / img.height) * zoom;
  const iw = img.width * r;
  const ih = img.height * r;
  ctx.drawImage(img, x + (w - iw) / 2, y + (h - ih) / 2, iw, ih);
}

const ease = (t) => 1 - Math.pow(1 - Math.min(Math.max(t, 0), 1), 3);
const font = (weight, size) => `${weight} ${size}px Geist, "Geist Sans", Inter, system-ui, sans-serif`;

/** Simple original beat made in the browser: kick, hats, bass and a pad. No licensed audio needed. */
function createMusic(ctx, destination, duration) {
  const master = ctx.createGain();
  master.gain.value = 0.55;
  master.connect(destination);
  const start = ctx.currentTime + 0.05;
  const bars = Math.ceil(duration / (BEAT * 4));
  const roots = [55, 43.65, 48.99, 41.2]; // A1, F1, G1, E1
  for (let bar = 0; bar < bars; bar += 1) {
    const root = roots[bar % roots.length];
    for (let beat = 0; beat < 4; beat += 1) {
      const t = start + (bar * 4 + beat) * BEAT;
      if (t > start + duration) break;
      // Kick
      const k = ctx.createOscillator(); const kg = ctx.createGain();
      k.frequency.setValueAtTime(140, t); k.frequency.exponentialRampToValueAtTime(42, t + 0.12);
      kg.gain.setValueAtTime(0.9, t); kg.gain.exponentialRampToValueAtTime(0.001, t + 0.28);
      k.connect(kg).connect(master); k.start(t); k.stop(t + 0.3);
      // Off-beat hat
      const len = 0.05; const buf = ctx.createBuffer(1, ctx.sampleRate * len, ctx.sampleRate);
      const data = buf.getChannelData(0); for (let i = 0; i < data.length; i += 1) data[i] = (Math.random() * 2 - 1) * (1 - i / data.length);
      const hat = ctx.createBufferSource(); hat.buffer = buf;
      const hp = ctx.createBiquadFilter(); hp.type = 'highpass'; hp.frequency.value = 7000;
      const hg = ctx.createGain(); hg.gain.value = 0.18;
      hat.connect(hp).connect(hg).connect(master); hat.start(t + BEAT / 2);
      // Bass
      const b = ctx.createOscillator(); const bg = ctx.createGain(); const lp = ctx.createBiquadFilter();
      b.type = 'sawtooth'; b.frequency.value = root * (beat === 3 ? 1.5 : 1);
      lp.type = 'lowpass'; lp.frequency.value = 420;
      bg.gain.setValueAtTime(0.0001, t); bg.gain.exponentialRampToValueAtTime(0.22, t + 0.02); bg.gain.exponentialRampToValueAtTime(0.0001, t + BEAT * 0.9);
      b.connect(lp).connect(bg).connect(master); b.start(t); b.stop(t + BEAT);
    }
    // Pad chord for the bar
    const t0 = start + bar * 4 * BEAT;
    [4, 5, 6].forEach((mult, i) => {
      const o = ctx.createOscillator(); const g = ctx.createGain();
      o.type = 'triangle'; o.frequency.value = root * mult * (i === 1 ? 1.2 : 1);
      g.gain.setValueAtTime(0.0001, t0); g.gain.linearRampToValueAtTime(0.035, t0 + 0.4); g.gain.linearRampToValueAtTime(0.0001, t0 + BEAT * 4);
      o.connect(g).connect(master); o.start(t0); o.stop(t0 + BEAT * 4 + 0.05);
    });
  }
}

export default function TransformationReel({ photoDays, streak, name, onClose }) {
  const canvas = useRef(null);
  const [frames, setFrames] = useState(null);
  const [playing, setPlaying] = useState(false);
  const [recording, setRecording] = useState(false);
  const [progress, setProgress] = useState(0);
  const [file, setFile] = useState(null);
  const [error, setError] = useState('');
  const stopRef = useRef(null);
  const markRef = useRef(null);

  const days = pick(photoDays);
  const duration = INTRO + days.length * BEAT + OUTRO;

  useEffect(() => {
    let alive = true;
    loadImage('/brand/showup-mark.png').then((img) => { markRef.current = img; });
    Promise.all(days.map((d) => loadImage(d.checkin.photoUrl))).then((imgs) => {
      if (!alive) return;
      const ok = days.map((d, i) => ({ day: d, img: imgs[i] })).filter((f) => f.img);
      if (ok.length < 2) setError('You need at least two check-in photos to make a reel.');
      setFrames(ok);
    });
    return () => { alive = false; stopRef.current?.(); };
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => { if (frames?.length >= 2) draw(0); }, [frames]); // eslint-disable-line react-hooks/exhaustive-deps

  function draw(t) {
    const ctx = canvas.current?.getContext('2d');
    if (!ctx || !frames?.length) return;
    const first = frames[0];
    const last = frames[frames.length - 1];
    ctx.fillStyle = '#0a0a0a';
    ctx.fillRect(0, 0, W, H);

    if (t < INTRO) {
      const p = ease(t / INTRO);
      cover(ctx, first.img, 0, 0, W, H, 1.15 - 0.1 * p);
      ctx.fillStyle = `rgba(10,10,10,${0.55})`; ctx.fillRect(0, 0, W, H);
      ctx.fillStyle = '#fff'; ctx.textAlign = 'center';
      ctx.globalAlpha = p;
      ctx.font = font(300, 64); ctx.fillText(`${name ? `${name}'s` : 'My'} transformation`, W / 2, H / 2 - 60);
      ctx.font = font(300, 150); ctx.fillText(`Day 1 → ${last.day.number}`, W / 2, H / 2 + 110);
      ctx.globalAlpha = 1;
    } else if (t < INTRO + frames.length * BEAT) {
      const local = t - INTRO;
      const i = Math.min(frames.length - 1, Math.floor(local / BEAT));
      const within = (local - i * BEAT) / BEAT;
      const f = frames[i];
      cover(ctx, f.img, 0, 0, W, H, 1.04 + within * 0.05);
      if (i > 0 && within < 0.25) { // quick crossfade from the previous day
        ctx.globalAlpha = 1 - within / 0.25; cover(ctx, frames[i - 1].img, 0, 0, W, H, 1.09); ctx.globalAlpha = 1;
      }
      const grad = ctx.createLinearGradient(0, H * 0.62, 0, H);
      grad.addColorStop(0, 'rgba(10,10,10,0)'); grad.addColorStop(1, 'rgba(10,10,10,0.78)');
      ctx.fillStyle = grad; ctx.fillRect(0, H * 0.62, W, H * 0.38);
      ctx.textAlign = 'left'; ctx.fillStyle = '#fff';
      ctx.font = font(300, 44); ctx.fillText('DAY', 80, H - 300);
      ctx.font = font(300, 220); ctx.fillText(String(f.day.number), 70, H - 110);
      const kg = Number(f.day.checkin?.weight_kg);
      if (kg > 0) { ctx.textAlign = 'right'; ctx.font = font(400, 56); ctx.fillText(`${kg.toFixed(1)} kg`, W - 80, H - 130); }
      // progress bar
      ctx.fillStyle = 'rgba(255,255,255,0.25)'; ctx.fillRect(80, 90, W - 160, 8);
      ctx.fillStyle = VIOLET; ctx.fillRect(80, 90, (W - 160) * ((i + within) / frames.length), 8);
    } else {
      const p = ease((t - INTRO - frames.length * BEAT) / (BEAT * 2));
      ctx.fillStyle = '#0a0a0a'; ctx.fillRect(0, 0, W, H);
      const gap = 16; const half = (W - gap) / 2; const top = 300; const h = 1080;
      ctx.save(); ctx.beginPath(); ctx.roundRect(0, top, half, h, 0); ctx.clip(); cover(ctx, first.img, -40 * (1 - p), top, half, h, 1.02); ctx.restore();
      ctx.save(); ctx.beginPath(); ctx.roundRect(half + gap, top, half, h, 0); ctx.clip(); cover(ctx, last.img, half + gap + 40 * (1 - p), top, half, h, 1.02); ctx.restore();
      ctx.globalAlpha = p; ctx.fillStyle = '#fff'; ctx.textAlign = 'center';
      ctx.font = font(400, 44); ctx.fillText(`DAY ${first.day.number}`, half / 2, top - 40); ctx.fillText(`DAY ${last.day.number}`, half + gap + half / 2, top - 40);
      ctx.font = font(300, 104); ctx.fillText(`${streak > 1 ? `${streak}-day streak.` : `${frames.length} check-ins.`}`, W / 2, top + h + 170);
      ctx.font = font(300, 64); ctx.fillStyle = 'rgba(255,255,255,0.7)'; ctx.fillText('Just show up.', W / 2, top + h + 270);
      if (markRef.current) ctx.drawImage(markRef.current, W / 2 - 160, H - 205, 72, 72);
      ctx.fillStyle = '#fff'; ctx.textAlign = 'left'; ctx.font = font(600, 56); ctx.fillText('showup', W / 2 - 70, H - 150);
      ctx.globalAlpha = 1;
    }
  }

  function run({ record }) {
    if (!frames || frames.length < 2) return;
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    const audio = new AudioCtx();
    const dest = audio.createMediaStreamDestination();
    const out = audio.createGain();
    out.connect(dest);
    if (!record) out.connect(audio.destination);
    createMusic(audio, out, duration);

    let recorder = null;
    const chunks = [];
    if (record) {
      const stream = canvas.current.captureStream(30);
      dest.stream.getAudioTracks().forEach((track) => stream.addTrack(track));
      const type = ['video/mp4;codecs=avc1,mp4a.40.2', 'video/mp4', 'video/webm;codecs=vp9,opus', 'video/webm'].find((m) => window.MediaRecorder?.isTypeSupported?.(m));
      if (!type) { setError('Your browser cannot save video. Try Chrome or Safari.'); audio.close(); return; }
      recorder = new MediaRecorder(stream, { mimeType: type, videoBitsPerSecond: 8_000_000 });
      recorder.ondataavailable = (e) => { if (e.data.size) chunks.push(e.data); };
      recorder.onstop = () => {
        const ext = type.includes('mp4') ? 'mp4' : 'webm';
        setFile(new File(chunks, `showup-transformation.${ext}`, { type: type.split(';')[0] }));
        setRecording(false);
      };
      recorder.start(250);
      setRecording(true);
    }

    const t0 = performance.now();
    let raf = 0;
    const tick = () => {
      const t = (performance.now() - t0) / 1000;
      draw(Math.min(t, duration));
      setProgress(Math.min(1, t / duration));
      if (t < duration) raf = requestAnimationFrame(tick);
      else stop();
    };
    const stop = () => {
      cancelAnimationFrame(raf);
      if (recorder && recorder.state !== 'inactive') recorder.stop();
      audio.close().catch(() => {});
      setPlaying(false);
      stopRef.current = null;
    };
    stopRef.current = stop;
    setPlaying(true);
    setFile(null);
    raf = requestAnimationFrame(tick);
  }

  async function share() {
    if (!file) return;
    if (navigator.canShare?.({ files: [file] })) {
      try { await navigator.share({ files: [file], title: 'My Showup transformation' }); return; } catch { /* cancelled */ }
    }
    const url = URL.createObjectURL(file);
    const a = document.createElement('a'); a.href = url; a.download = file.name; a.click();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
  }

  return <div role="dialog" aria-modal="true" aria-label="Transformation reel" style={{ position: 'fixed', inset: 0, zIndex: 80, background: 'rgba(10,10,10,.92)', display: 'grid', placeItems: 'center', padding: 20 }}>
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14, width: 'min(100%, 420px)' }}>
      <div style={{ display: 'flex', width: '100%', justifyContent: 'space-between', alignItems: 'center', color: '#fff' }}>
        <div><div style={{ font: '600 17px Inter, system-ui' }}>Transformation reel</div><div style={{ font: '400 13px Inter, system-ui', opacity: 0.6 }}>{days.length} photos · {Math.round(duration)} seconds · with music</div></div>
        <button type="button" onClick={() => { stopRef.current?.(); onClose(); }} aria-label="Close reel" style={{ width: 44, height: 44, borderRadius: 22, border: 0, background: 'rgba(255,255,255,.12)', color: '#fff', display: 'grid', placeItems: 'center' }}><X size={20} /></button>
      </div>
      <canvas ref={canvas} width={W} height={H} style={{ width: '100%', maxHeight: '68dvh', aspectRatio: '9 / 16', borderRadius: 22, background: '#111', objectFit: 'contain' }} />
      <div style={{ width: '100%', height: 4, borderRadius: 2, background: 'rgba(255,255,255,.18)' }}><div style={{ width: `${progress * 100}%`, height: '100%', borderRadius: 2, background: VIOLET }} /></div>
      {error ? <p role="alert" style={{ color: '#ffb4b4', font: '400 14px Inter, system-ui', margin: 0 }}>{error}</p> : !frames ? <p style={{ color: '#fff', opacity: 0.7, margin: 0 }}>Loading your photos…</p> : null}
      <div style={{ display: 'flex', gap: 10, width: '100%' }}>
        <button type="button" disabled={!frames || frames.length < 2 || recording} onClick={() => (playing ? stopRef.current?.() : run({ record: false }))} style={btn(false)}>{playing && !recording ? <><Pause size={17} /> Stop</> : <><Play size={17} /> Preview</>}</button>
        {file
          ? <button type="button" onClick={share} style={btn(true)}>{navigator.canShare ? <><Share2 size={17} /> Share video</> : <><Download size={17} /> Save video</>}</button>
          : <button type="button" disabled={!frames || frames.length < 2 || playing} onClick={() => run({ record: true })} style={btn(true)}>{recording ? `Making video… ${Math.round(progress * 100)}%` : <><Download size={17} /> Make video</>}</button>}
      </div>
    </div>
  </div>;
}

function btn(primary) {
  return { flex: 1, minHeight: 50, borderRadius: 25, border: primary ? 0 : '1px solid rgba(255,255,255,.25)', background: primary ? '#fff' : 'transparent', color: primary ? '#0a0a0a' : '#fff', font: '600 15px Inter, system-ui', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8, cursor: 'pointer' };
}
