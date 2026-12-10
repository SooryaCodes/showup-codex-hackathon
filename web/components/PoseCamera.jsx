'use client';

import { useEffect, useRef } from 'react';
import { Check, CircleX, RotateCw, ScanLine } from 'lucide-react';
import { useRepCounter } from '../lib/reps/use-rep-counter';

const BONES = [
  [11, 12], [11, 13], [13, 15], [15, 17], [15, 19], [15, 21],
  [12, 14], [14, 16], [16, 18], [16, 20], [16, 22],
  [11, 23], [12, 24], [23, 24], [23, 25], [25, 27], [27, 29], [27, 31],
  [24, 26], [26, 28], [28, 30], [28, 32],
];

const KEY_JOINTS = [0, 11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28];

function drawSkeleton(canvas, video, landmarks) {
  const context = canvas.getContext('2d');
  if (!context) return;

  const rect = canvas.getBoundingClientRect();
  const pixelRatio = window.devicePixelRatio || 1;
  const width = Math.round(rect.width * pixelRatio);
  const height = Math.round(rect.height * pixelRatio);
  if (canvas.width !== width || canvas.height !== height) {
    canvas.width = width;
    canvas.height = height;
  }
  context.setTransform(pixelRatio, 0, 0, pixelRatio, 0, 0);
  context.clearRect(0, 0, rect.width, rect.height);
  if (!landmarks || !video.videoWidth || !video.videoHeight) return;

  const scale = Math.max(rect.width / video.videoWidth, rect.height / video.videoHeight);
  const renderedWidth = video.videoWidth * scale;
  const renderedHeight = video.videoHeight * scale;
  const offsetX = (rect.width - renderedWidth) / 2;
  const offsetY = (rect.height - renderedHeight) / 2;
  const xy = (point) => ({
    x: offsetX + ((1 - point.x) * renderedWidth),
    y: offsetY + (point.y * renderedHeight),
  });

  context.lineCap = 'round';
  context.lineJoin = 'round';
  context.lineWidth = 3;
  context.strokeStyle = 'rgba(255,255,255,0.96)';
  for (const [start, end] of BONES) {
    const a = landmarks[start];
    const b = landmarks[end];
    if (!a || !b || Number(a.visibility ?? 1) < 0.25 || Number(b.visibility ?? 1) < 0.25) continue;
    const p1 = xy(a);
    const p2 = xy(b);
    context.beginPath();
    context.moveTo(p1.x, p1.y);
    context.lineTo(p2.x, p2.y);
    context.stroke();
  }

  for (const index of KEY_JOINTS) {
    const point = landmarks[index];
    if (!point || Number(point.visibility ?? 1) < 0.25) continue;
    const position = xy(point);
    context.beginPath();
    context.arc(position.x, position.y, index === 23 || index === 24 || index === 27 || index === 28 ? 6.5 : 5.5, 0, Math.PI * 2);
    context.fillStyle = '#5B3BFF';
    context.fill();
    context.lineWidth = 2.5;
    context.strokeStyle = '#FFFFFF';
    context.stroke();
  }
}

const PHASE_LABELS = {
  squat: { unknown: 'Stand tall', moving: 'Move through range', up: 'Stand tall', down: 'Down · go lower' },
  pushup: { unknown: 'Top position', moving: 'Move through range', up: 'Top position', down: 'Down · lower chest' },
  jumpingJack: { unknown: 'Ready', moving: 'Move through range', closed: 'Closed', open: 'Open' },
};

export default function PoseCamera({ exercise = 'squat', reps = 0, target = 10, demo = false, onRep, onDemoRep, onStatus }) {
  const canvasRef = useRef(null);
  const counter = useRepCounter({ exercise, onRep });
  const kind = String(exercise).toLowerCase().replace(/s$/, '').replaceAll('-', '').replaceAll(' ', '');
  const phaseKey = kind.includes('jumping') ? 'jumpingJack' : kind.includes('push') ? 'pushup' : 'squat';
  const phaseLabel = counter.status === 'ready'
    ? (counter.valid ? PHASE_LABELS[phaseKey]?.[counter.phase] || 'Find your position' : 'Get full body in frame')
    : counter.status === 'error'
      ? 'Camera unavailable'
      : counter.status === 'loading-model' ? 'Loading pose tracking' : 'Starting camera';
  const done = reps >= target;
  useEffect(() => { if (typeof onStatus === 'function') onStatus(counter.status); }, [counter.status]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    let animationFrame = 0;
    const canvas = canvasRef.current;
    const video = counter.videoRef.current;
    if (!canvas || !video) return undefined;

    const paint = () => {
      drawSkeleton(canvas, video, counter.landmarksRef.current);
      animationFrame = requestAnimationFrame(paint);
    };
    animationFrame = requestAnimationFrame(paint);
    const observer = new ResizeObserver(() => drawSkeleton(canvas, video, counter.landmarksRef.current));
    observer.observe(canvas);
    return () => {
      cancelAnimationFrame(animationFrame);
      observer.disconnect();
    };
  }, [counter.videoRef, counter.landmarksRef]);

  const feedback = counter.feedback || 'Move through one full rep';
  const isSuccess = feedback.includes('✓') || feedback === 'Full body in frame';
  const needsCorrection = counter.status === 'error' || /No rep|Slow down|Full body|Step back|Put the phone/.test(feedback);

  return <div className="poseCamera" role="group" aria-label="Live rep counter camera">
    <video ref={counter.videoRef} className="poseVideo" autoPlay muted playsInline aria-label="Mirrored front camera view" />
    {counter.status !== 'ready' && <img className="cameraPlaceholder" src="/assets/athlete_cutout.png" alt="" aria-hidden="true" />}
    <canvas ref={canvasRef} className="poseCanvas" aria-hidden="true" />

    <span className="phasePill"><i className={counter.status === 'ready' ? '' : 'pulse'} />{phaseLabel}</span>
    <span className="repRing" style={{ '--progress': `${Math.min(reps, target) * (360 / target)}deg` }} aria-label={`${reps} of ${target} reps`}>
      <b>{reps}</b><small>of {target}</small>
    </span>

    <div className={`feedbackPill ${isSuccess ? 'feedbackActive' : ''}`} role="status" aria-live="polite">
      {isSuccess ? <Check size={16} strokeWidth={2.5} aria-hidden="true" /> : needsCorrection ? <CircleX size={16} aria-hidden="true" /> : <ScanLine size={16} aria-hidden="true" />}
      <span>{counter.status === 'error' ? counter.error : feedback}</span>
    </div>

    {counter.status === 'error' && <button type="button" className={`retryButton ${demo ? 'retryButtonWithDemo' : ''}`} onClick={counter.retry}><RotateCw size={15} /> Try camera again</button>}
    {demo && !done && <button type="button" className={`demoButton ${counter.status === 'error' ? 'demoButtonWithRetry' : ''}`} onClick={onDemoRep}>Tap to add demo rep</button>}

    <style jsx>{`
      .poseCamera { position: relative; width: 100%; height: 100%; overflow: hidden; border-radius: inherit; background: #1a1a1a; color: #fff; isolation: isolate; }
      .poseVideo { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; transform: scaleX(-1); background: #1a1a1a; }
      .cameraPlaceholder { position: absolute; bottom: 0; left: 50%; width: min(300px, 78%); height: 90%; object-fit: contain; object-position: bottom; transform: translateX(-50%); opacity: .76; }
      .poseCanvas { position: absolute; inset: 0; width: 100%; height: 100%; pointer-events: none; }
      .phasePill { position: absolute; z-index: 1; top: 14px; left: 14px; display: inline-flex; align-items: center; gap: 7px; min-height: 30px; max-width: calc(100% - 150px); padding: 0 12px; overflow: hidden; border-radius: 18px; background: rgb(10 10 10 / 84%); color: #fff; font-size: 12px; font-weight: 600; text-overflow: ellipsis; white-space: nowrap; }
      .phasePill i { width: 8px; height: 8px; flex: 0 0 8px; border-radius: 50%; background: #5b3bff; }
      .phasePill .pulse { box-shadow: 0 0 0 4px rgb(91 59 255 / 20%); }
      .repRing { position: absolute; z-index: 1; top: 14px; right: 14px; display: flex; flex-direction: column; align-items: center; justify-content: center; width: 104px; height: 104px; border-radius: 24px; background: rgb(10 10 10 / 86%); color: #fff; }
      .repRing::before { position: absolute; inset: 8px; border: 6px solid #2e2e2e; border-radius: 50%; background: conic-gradient(#5b3bff var(--progress), transparent 0); content: ""; }
      .repRing::after { position: absolute; inset: 14px; border-radius: 50%; background: #141414; content: ""; }
      .repRing b, .repRing small { position: relative; z-index: 1; }
      .repRing b { font-family: "Inter Tight", var(--font-geist-sans, Geist, Inter, sans-serif); font-size: 30px; line-height: 1; }
      .repRing small { margin-top: 3px; color: #a9a3b5; font-size: 11px; }
      .feedbackPill { position: absolute; z-index: 1; right: 14px; bottom: 14px; left: 14px; display: flex; align-items: center; justify-content: center; gap: 8px; min-height: 42px; padding: 8px 12px; border: 1px solid rgb(255 255 255 / 18%); border-radius: 24px; background: rgb(10 10 10 / 86%); color: #fff; font-size: 13px; font-weight: 600; line-height: 1.25; text-align: center; backdrop-filter: blur(8px); }
      .feedbackPill > :global(svg) { flex: 0 0 auto; color: #b9a9ff; }
      .feedbackActive { border-color: transparent; background: #fff; color: #0a0a0a; }
      .feedbackActive > :global(svg) { color: #5b3bff; }
      .retryButton, .demoButton { position: absolute; z-index: 2; left: 50%; min-height: 38px; padding: 0 14px; border: 1px solid rgb(255 255 255 / 24%); border-radius: 22px; background: #0a0a0a; color: #fff; font-size: 12px; font-weight: 600; white-space: nowrap; transform: translateX(-50%); }
      .retryButton { bottom: 66px; display: inline-flex; align-items: center; gap: 7px; }
      .demoButton { bottom: 66px; border-color: transparent; background: #fff; color: #0a0a0a; }
      .retryButtonWithDemo { left: calc(50% - 6px); transform: translateX(-100%); }
      .demoButtonWithRetry { left: calc(50% + 6px); transform: none; }
      @media (prefers-reduced-motion: reduce) { .phasePill .pulse { box-shadow: none; } }
    `}</style>
  </div>;
}
