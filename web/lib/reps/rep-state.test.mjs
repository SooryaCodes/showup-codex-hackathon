import test from 'node:test';
import assert from 'node:assert/strict';
import { createRepStateMachine, REP_THRESHOLDS } from './rep-state.mjs';

function landmarksWithAngle(exercise, degrees, visibility = 1) {
  const points = Array.from({ length: 33 }, () => ({ x: 0.5, y: 0.5, visibility: 1 }));
  const triples = exercise === 'pushup'
    ? [[11, 13, 15], [12, 14, 16]]
    : [[23, 25, 27], [24, 26, 28]];
  const radians = degrees * Math.PI / 180;
  for (const [first, joint, last] of triples) {
    points[first] = { x: 0.25, y: 0.5, visibility };
    points[joint] = { x: 0.5, y: 0.5, visibility };
    points[last] = { x: 0.5 - (0.25 * Math.cos(radians)), y: 0.5 + (0.25 * Math.sin(radians)), visibility };
  }
  return points;
}

function jumpingJackLandmarks(open) {
  const points = Array.from({ length: 33 }, () => ({ x: 0.5, y: 0.5, visibility: 1 }));
  points[11] = { x: 0.4, y: 0.35, visibility: 1 };
  points[12] = { x: 0.6, y: 0.35, visibility: 1 };
  points[15] = { x: 0.3, y: open ? 0.1 : 0.7, visibility: 1 };
  points[16] = { x: 0.7, y: open ? 0.1 : 0.7, visibility: 1 };
  points[23] = { x: 0.44, y: 0.55, visibility: 1 };
  points[24] = { x: 0.56, y: 0.55, visibility: 1 };
  points[27] = { x: open ? 0.15 : 0.47, y: 0.95, visibility: 1 };
  points[28] = { x: open ? 0.85 : 0.53, y: 0.95, visibility: 1 };
  return points;
}

function feed(machine, points, from, frames = 6, interval = 16) {
  let result;
  for (let index = 0; index < frames; index += 1) result = machine.update(points, from + (index * interval));
  return result;
}

test('squat counts a full down to up rep and rejects a shallow return', () => {
  const machine = createRepStateMachine('squats');
  feed(machine, landmarksWithAngle('squat', 170), 0);
  feed(machine, landmarksWithAngle('squat', 95), 100);
  const rep = feed(machine, landmarksWithAngle('squat', 170), 200);
  assert.equal(rep.count, 1);
  assert.equal(rep.feedback, 'Squat ✓');

  feed(machine, landmarksWithAngle('squat', 135), 800);
  const shallow = feed(machine, landmarksWithAngle('squat', 170), 900);
  assert.equal(shallow.count, 1);
  assert.equal(shallow.feedback, 'No rep — go lower');
});

test('squat angles use a three-frame moving average and reps debounce for 350 ms', () => {
  const machine = createRepStateMachine('squat');
  feed(machine, landmarksWithAngle('squat', 170), 0);
  const firstLow = machine.update(landmarksWithAngle('squat', 95), 100);
  assert.ok(firstLow.angle > 120, 'one low frame is smoothed with the preceding upright frame');

  feed(machine, landmarksWithAngle('squat', 95), 116, 4, 16);
  assert.equal(machine.update(landmarksWithAngle('squat', 95), 180).phase, 'down');
  feed(machine, landmarksWithAngle('squat', 170), 196, 6, 16);
  assert.equal(machine.update(landmarksWithAngle('squat', 170), 276).count, 1);
  feed(machine, landmarksWithAngle('squat', 95), 280, 6, 16);
  const quickSecondRep = feed(machine, landmarksWithAngle('squat', 170), 376, 6, 16);
  assert.equal(quickSecondRep.count, 1, 'a second rep inside the debounce window is discarded');
  assert.equal(quickSecondRep.feedback, 'Slow down');
  assert.equal(REP_THRESHOLDS.debounceMs, 350);
});

test('push-up counts only after elbow angle goes below 105 degrees and returns above 150', () => {
  const machine = createRepStateMachine('push-ups');
  feed(machine, landmarksWithAngle('pushup', 170), 0);
  feed(machine, landmarksWithAngle('pushup', 85), 100);
  const rep = feed(machine, landmarksWithAngle('pushup', 170), 200);
  assert.equal(rep.count, 1);
  assert.equal(rep.feedback, 'Push-up ✓');
});

test('jumping jack counts closed to open to closed, once per cycle', () => {
  const machine = createRepStateMachine('jumping jacks');
  assert.equal(feed(machine, jumpingJackLandmarks(false), 0).phase, 'closed');
  const partialOpen = jumpingJackLandmarks(true);
  partialOpen[16] = { x: 0.7, y: 0.7, visibility: 1 };
  assert.equal(machine.update(partialOpen, 90).count, 0, 'both wrists must rise above their shoulders');
  assert.equal(feed(machine, jumpingJackLandmarks(true), 100).phase, 'open');
  const rep = feed(machine, jumpingJackLandmarks(false), 200);
  assert.equal(rep.count, 1);
  assert.equal(rep.feedback, 'Jumping jack ✓');
  assert.equal(feed(machine, jumpingJackLandmarks(false), 300).count, 1);
});

test('low visibility blocks a squat rep and asks for the full body', () => {
  const machine = createRepStateMachine('squat');
  const lowVisibility = landmarksWithAngle('squat', 95, 0.2);
  const result = machine.update(lowVisibility, 0);
  assert.equal(result.valid, false);
  assert.equal(result.feedback, 'Step back so your legs are in frame');
  assert.equal(result.count, 0);
});

test('squat counts with only one leg visible (side-on camera)', () => {
  const machine = createRepStateMachine('squat');
  const sideOn = (deg) => { const p = landmarksWithAngle('squat', deg); for (const i of [24, 26, 28]) p[i].visibility = 0.1; return p; };
  feed(machine, sideOn(170), 0);
  feed(machine, sideOn(110), 100);
  assert.equal(feed(machine, sideOn(170), 600).count, 1);
});

test('jumping jack counts from the arms when feet are out of frame', () => {
  const machine = createRepStateMachine('jumping jacks');
  const noFeet = (open) => { const p = jumpingJackLandmarks(open); p[27].visibility = 0; p[28].visibility = 0; return p; };
  feed(machine, noFeet(false), 0);
  feed(machine, noFeet(true), 100);
  assert.equal(feed(machine, noFeet(false), 600).count, 1);
});
