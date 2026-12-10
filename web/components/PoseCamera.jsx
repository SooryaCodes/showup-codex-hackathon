'use client';

import { useEffect, useRef } from 'react';
import { Check, RotateCw, ScanLine } from 'lucide-react';
import { useRepCounter } from '../lib/reps/use-rep-counter';
import styles from './PoseCamera.module.css';

const BONES = [
  [11, 12], [11, 13], [13, 15], [15, 17], [15, 19], [15, 21],
  [12, 14], [14, 16], [16, 18], [16, 20], [16, 22],
  [11, 23], [12, 24], [23, 24], [23, 25], [25, 27], [27, 29], [27, 31],
  [24, 26], [26, 28], [28, 30], [28, 32],
];

const KEY_JOINTS = [11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28];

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

export default function PoseCamera({ exercise = 'squat', reps = 0, target = 10, demo = false, onRep, onDemoRep }) {
  const canvasRef = useRef(null);
  const counter = useRepCounter({ exercise, onRep });
  const kind = String(exercise).toLowerCase().replace(/s$/, '').replaceAll('-', '').replaceAll(' ', '');
  const phaseKey = kind.includes('jumping') ? 'jumpingJack' : kind.includes('push') ? 'pushup' : 'squat';
  const phaseLabel = PHASE_LABELS[phaseKey]?.[counter.phase] || 'Find your position';
  const done = reps >= target;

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
  const hasFeedback = Boolean(feedback && feedback !== 'Move through one full rep');

  return <div className={styles.poseCamera} role="group" aria-label="Live rep counter camera">
    <video ref={counter.videoRef} className={styles.poseVideo} autoPlay muted playsInline aria-label="Mirrored front camera view" />
    {counter.status !== 'ready' && <img className={styles.cameraPlaceholder} src="/assets/athlete_cutout.png" alt="" aria-hidden="true" />}
    <canvas ref={canvasRef} className={styles.poseCanvas} aria-hidden="true" />

    <span className={styles.phasePill}><i className={counter.status === 'ready' ? '' : styles.pulse} />{phaseLabel}</span>
    <span className={styles.repRing} style={{ '--progress': `${Math.min(reps, target) * (360 / target)}deg` }} aria-label={`${reps} of ${target} reps`}>
      <b>{reps}</b><small>of {target}</small>
    </span>

    <div className={[styles.feedbackPill, hasFeedback ? styles.feedbackActive : ''].filter(Boolean).join(' ')} role="status" aria-live="polite">
      {hasFeedback ? <Check size={16} strokeWidth={2.5} aria-hidden="true" /> : <ScanLine size={16} aria-hidden="true" />}
      <span>{counter.status === 'error' ? counter.error : feedback}</span>
    </div>

    {counter.status === 'error' && <button type="button" className={styles.retryButton} onClick={counter.retry}><RotateCw size={15} /> Try camera again</button>}
    {demo && !done && <button type="button" className={styles.demoButton} onClick={onDemoRep}>Tap to add demo rep</button>}
  </div>;
}
