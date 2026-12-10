export const REP_THRESHOLDS = Object.freeze({
  visibility: 0.35,
  smoothingFrames: 3,
  debounceMs: 350,
  // A phone camera sees the knee from the front, which hides some of the bend: 120 degrees on screen is a real parallel-ish squat.
  squat: Object.freeze({ down: 120, up: 155 }),
  pushup: Object.freeze({ down: 105, up: 150 }),
  jumpingJack: Object.freeze({ ankleSpreadRatio: 1.25 }),
});

const LANDMARKS = Object.freeze({
  leftShoulder: 11,
  rightShoulder: 12,
  leftElbow: 13,
  rightElbow: 14,
  leftWrist: 15,
  rightWrist: 16,
  leftHip: 23,
  rightHip: 24,
  leftKnee: 25,
  rightKnee: 26,
  leftAnkle: 27,
  rightAnkle: 28,
});

const EXERCISE_ALIASES = Object.freeze({
  squat: 'squat',
  squats: 'squat',
  pushup: 'pushup',
  'push-up': 'pushup',
  'push-ups': 'pushup',
  pushups: 'pushup',
  jumpingjack: 'jumpingJack',
  jumpingjacks: 'jumpingJack',
  'jumping-jack': 'jumpingJack',
  'jumping-jacks': 'jumpingJack',
  'jumping jacks': 'jumpingJack',
});

export function normalizeExercise(exercise) {
  const key = String(exercise || '').trim().toLowerCase().replace(/\s+/g, ' ');
  const normalized = EXERCISE_ALIASES[key.replaceAll(' ', '')] || EXERCISE_ALIASES[key];
  if (!normalized) throw new RangeError(`Unsupported rep exercise: ${exercise}`);
  return normalized;
}

export function angleBetween(a, b, c) {
  if (!a || !b || !c) return null;
  const ax = a.x - b.x;
  const ay = a.y - b.y;
  const cx = c.x - b.x;
  const cy = c.y - b.y;
  const denominator = Math.hypot(ax, ay) * Math.hypot(cx, cy);
  if (!denominator) return null;
  const cosine = Math.max(-1, Math.min(1, (ax * cx + ay * cy) / denominator));
  return Math.acos(cosine) * (180 / Math.PI);
}

function pointAt(landmarks, index) {
  const point = landmarks?.[index];
  if (!point || !Number.isFinite(point.x) || !Number.isFinite(point.y)) return null;
  return point;
}

function pointsAreVisible(landmarks, indices) {
  return indices.every((index) => {
    const point = pointAt(landmarks, index);
    return point && Number(point.visibility ?? 1) > REP_THRESHOLDS.visibility;
  });
}

function average(values) {
  return values.length ? values.reduce((total, value) => total + value, 0) / values.length : null;
}

function visibilityOf(point) {
  return Number(point?.visibility ?? 1);
}

/** Joint angle from the side the camera sees best, or the average when both sides are clear. */
function bestSideAngle(landmarks, sides) {
  const candidates = sides.map((indices) => {
    const [a, b, c] = indices.map((index) => pointAt(landmarks, index));
    if (!a || !b || !c) return null;
    const vis = Math.min(visibilityOf(a), visibilityOf(b), visibilityOf(c));
    if (vis < REP_THRESHOLDS.visibility) return null;
    const angle = angleBetween(a, b, c);
    return angle === null ? null : { angle, vis };
  }).filter(Boolean);
  if (!candidates.length) return null;
  if (candidates.length === 2 && Math.abs(candidates[0].vis - candidates[1].vis) < 0.15) return (candidates[0].angle + candidates[1].angle) / 2;
  return candidates.sort((x, y) => y.vis - x.vis)[0].angle;
}

function distance(a, b) {
  return Math.hypot(a.x - b.x, a.y - b.y);
}

export function createRepStateMachine(exercise) {
  const kind = normalizeExercise(exercise);
  const state = {
    count: 0,
    phase: 'unknown',
    attempting: false,
    reachedDepth: false,
    lastRepAt: Number.NEGATIVE_INFINITY,
    angleSamples: [],
    lastFeedback: '',
    feedbackUntil: Number.NEGATIVE_INFINITY,
  };

  function snapshot({ valid = true, feedback = '', angle = null, counted = false, landmarks = null, now = 0 } = {}) {
    const activeFeedback = feedback || (state.feedbackUntil > now ? state.lastFeedback : '');
    return {
      exercise: kind,
      count: state.count,
      phase: state.phase,
      valid,
      counted,
      angle,
      feedback: activeFeedback,
      landmarks,
    };
  }

  function rememberFeedback(message, now) {
    state.lastFeedback = message;
    state.feedbackUntil = now + 1800;
  }

  function finishRep(now, goodFeedback) {
    if (now - state.lastRepAt < REP_THRESHOLDS.debounceMs) {
      rememberFeedback('Slow down', now);
      return false;
    }
    state.lastRepAt = now;
    state.count += 1;
    rememberFeedback(goodFeedback, now);
    return true;
  }

  function invalid(now, landmarks, message = 'Full body in frame') {
    // Keep the half-finished rep for a moment: one dropped frame should not cost a rep.
    state.angleSamples = [];
    rememberFeedback(message, now);
    return snapshot({ valid: false, feedback: message, landmarks, now });
  }

  function updateAngleMachine(angle, now, lower, upper, goodFeedback) {
    state.angleSamples.push(angle);
    if (state.angleSamples.length > REP_THRESHOLDS.smoothingFrames) state.angleSamples.shift();
    const smoothedAngle = average(state.angleSamples);
    const oldPhase = state.phase;
    let counted = false;
    let feedback = '';

    if (smoothedAngle < lower) {
      state.phase = 'down';
      state.attempting = true;
      state.reachedDepth = true;
    } else if (smoothedAngle > upper) {
      if (oldPhase === 'down' && state.reachedDepth) {
        counted = finishRep(now, goodFeedback);
        feedback = state.lastFeedback;
      } else if (state.attempting && !state.reachedDepth) {
        rememberFeedback('No rep — go lower', now);
        feedback = state.lastFeedback;
      }
      state.phase = 'up';
      state.attempting = false;
      state.reachedDepth = false;
    } else {
      if (state.phase === 'unknown') state.phase = 'moving';
      if (smoothedAngle < upper) state.attempting = true;
    }

    return snapshot({ angle: smoothedAngle, counted, feedback, now });
  }

  function updateJumpingJack(landmarks, now) {
    const leftShoulder = pointAt(landmarks, LANDMARKS.leftShoulder);
    const rightShoulder = pointAt(landmarks, LANDMARKS.rightShoulder);
    const leftWrist = pointAt(landmarks, LANDMARKS.leftWrist);
    const rightWrist = pointAt(landmarks, LANDMARKS.rightWrist);
    const leftHip = pointAt(landmarks, LANDMARKS.leftHip);
    const rightHip = pointAt(landmarks, LANDMARKS.rightHip);
    const leftAnkle = pointAt(landmarks, LANDMARKS.leftAnkle);
    const rightAnkle = pointAt(landmarks, LANDMARKS.rightAnkle);
    const legsVisible = pointsAreVisible(landmarks, [LANDMARKS.leftHip, LANDMARKS.rightHip, LANDMARKS.leftAnkle, LANDMARKS.rightAnkle]);
    const ankleSpreadIsWide = legsVisible
      ? distance(leftAnkle, rightAnkle) > distance(leftHip, rightHip) * REP_THRESHOLDS.jumpingJack.ankleSpreadRatio
      : null;
    const wristsAboveShoulders = leftWrist.y < leftShoulder.y && rightWrist.y < rightShoulder.y;
    const wristsBelowShoulders = leftWrist.y > leftShoulder.y && rightWrist.y > rightShoulder.y;
    // Arms decide; when the feet are in frame they have to agree.
    const open = wristsAboveShoulders && ankleSpreadIsWide !== false;
    const closed = wristsBelowShoulders && ankleSpreadIsWide !== true;
    let counted = false;
    let feedback = '';

    if (open) {
      state.phase = 'open';
    } else if (closed) {
      const wasOpen = state.phase === 'open';
      state.phase = 'closed';
      if (wasOpen) {
        counted = finishRep(now, 'Jumping jack ✓');
        feedback = state.lastFeedback;
      }
    }

    return snapshot({ counted, feedback, landmarks, now });
  }

  return {
    update(landmarks, now = Date.now()) {
      if (!Array.isArray(landmarks)) return invalid(now, null);

      if (kind === 'squat') {
        // Use whichever leg the camera sees best; side-on and front-on both work.
        const angle = bestSideAngle(landmarks, [
          [LANDMARKS.leftHip, LANDMARKS.leftKnee, LANDMARKS.leftAnkle],
          [LANDMARKS.rightHip, LANDMARKS.rightKnee, LANDMARKS.rightAnkle],
        ]);
        if (angle === null) return invalid(now, landmarks, 'Step back so your legs are in frame');
        return updateAngleMachine(angle, now, REP_THRESHOLDS.squat.down, REP_THRESHOLDS.squat.up, 'Squat ✓');
      }

      if (kind === 'pushup') {
        const angle = bestSideAngle(landmarks, [
          [LANDMARKS.leftShoulder, LANDMARKS.leftElbow, LANDMARKS.leftWrist],
          [LANDMARKS.rightShoulder, LANDMARKS.rightElbow, LANDMARKS.rightWrist],
        ]);
        if (angle === null) return invalid(now, landmarks, 'Put the phone side-on, arms in frame');
        return updateAngleMachine(angle, now, REP_THRESHOLDS.pushup.down, REP_THRESHOLDS.pushup.up, 'Push-up ✓');
      }

      const required = [LANDMARKS.leftShoulder, LANDMARKS.rightShoulder, LANDMARKS.leftWrist, LANDMARKS.rightWrist];
      if (!pointsAreVisible(landmarks, required)) return invalid(now, landmarks, 'Step back so your arms are in frame');
      return updateJumpingJack(landmarks, now);
    },
    reset() {
      state.count = 0;
      state.phase = 'unknown';
      state.attempting = false;
      state.reachedDepth = false;
      state.lastRepAt = Number.NEGATIVE_INFINITY;
      state.angleSamples = [];
      state.lastFeedback = '';
      state.feedbackUntil = Number.NEGATIVE_INFINITY;
      return snapshot();
    },
  };
}
