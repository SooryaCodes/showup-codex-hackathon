'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { createRepStateMachine, normalizeExercise } from './rep-state.mjs';

const MODEL_URL = 'https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_lite/float16/1/pose_landmarker_lite.task';
const WASM_URL = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision/wasm';
async function createLandmarker(PoseLandmarker, visionFiles) {
  const optionsFor = (delegate) => ({
    baseOptions: { modelAssetPath: MODEL_URL, delegate },
    runningMode: 'VIDEO',
    numPoses: 1,
    minPoseDetectionConfidence: 0.55,
    minPosePresenceConfidence: 0.5,
    minTrackingConfidence: 0.5,
  });

  try {
    return await PoseLandmarker.createFromOptions(visionFiles, optionsFor('GPU'));
  } catch (gpuError) {
    try {
      return await PoseLandmarker.createFromOptions(visionFiles, optionsFor('CPU'));
    } catch (cpuError) {
      cpuError.cause ||= gpuError;
      throw cpuError;
    }
  }
}

export function useRepCounter({ exercise, onRep } = {}) {
  const videoRef = useRef(null);
  const landmarksRef = useRef(null);
  const onRepRef = useRef(onRep);
  const [retryVersion, setRetryVersion] = useState(0);
  const [snapshot, setSnapshot] = useState({
    reps: 0,
    phase: 'unknown',
    valid: false,
    feedback: 'Starting camera…',
    angle: null,
    status: 'requesting-camera',
    error: '',
  });

  onRepRef.current = onRep;

  useEffect(() => {
    let disposed = false;
    let stream;
    let landmarker;
    let frameId = 0;
    let cameraTimeout;
    let lastVideoTime = -1;
    let lastUiUpdate = 0;
    let machine;

    try {
      machine = createRepStateMachine(exercise);
    } catch (cause) {
      setSnapshot((previous) => ({ ...previous, status: 'error', error: cause.message, feedback: 'Choose an available exercise.' }));
      return undefined;
    }

    const setError = (cause) => {
      if (disposed) return;
      const unavailable = cause?.name === 'NotAllowedError' || cause?.name === 'PermissionDeniedError';
      setSnapshot((previous) => ({
        ...previous,
        status: 'error',
        error: unavailable ? 'Allow camera access to count your reps.' : (cause?.message || 'Camera or pose tracking could not start.'),
        feedback: unavailable ? 'Camera access is off' : 'Pose tracking could not start',
      }));
    };

    const start = async () => {
      setSnapshot((previous) => ({ ...previous, status: 'requesting-camera', error: '', feedback: 'Allow camera access to count reps' }));
      try {
        if (!navigator.mediaDevices?.getUserMedia) throw new Error('This browser does not support camera access.');
        cameraTimeout = window.setTimeout(() => {
          if (!disposed) {
            setSnapshot((previous) => ({
              ...previous,
              status: 'error',
              error: 'Camera permission is still waiting. Allow access in your browser, then retry.',
              feedback: 'Camera permission is waiting',
            }));
          }
        }, 15000);
        stream = await navigator.mediaDevices.getUserMedia({
          audio: false,
          video: { facingMode: 'user', width: { ideal: 720 }, height: { ideal: 960 } },
        });
        window.clearTimeout(cameraTimeout);
        if (disposed) {
          stream.getTracks().forEach((track) => track.stop());
          return;
        }

        const video = videoRef.current;
        if (!video) throw new Error('The camera view is not ready.');
        video.srcObject = stream;
        await video.play();
        if (disposed) return;
        setSnapshot((previous) => ({ ...previous, status: 'loading-model', feedback: 'Loading pose tracking…' }));

        const vision = await import(/* webpackIgnore: true */ 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision/vision_bundle.mjs');
        if (disposed) return;
        const visionFiles = await vision.FilesetResolver.forVisionTasks(WASM_URL);
        landmarker = await createLandmarker(vision.PoseLandmarker, visionFiles);
        if (disposed) {
          landmarker.close?.();
          return;
        }

        setSnapshot((previous) => ({ ...previous, status: 'ready', error: '', feedback: 'Move through one full rep' }));
        const detect = () => {
          if (disposed) return;
          const currentVideo = videoRef.current;
          if (currentVideo?.readyState >= 2 && currentVideo.videoWidth && currentVideo.currentTime !== lastVideoTime) {
            lastVideoTime = currentVideo.currentTime;
            const timestamp = Math.round(performance.now());
            const result = landmarker.detectForVideo(currentVideo, timestamp);
            const landmarks = result?.landmarks?.[0] || null;
            landmarksRef.current = landmarks;
            const state = machine.update(landmarks, timestamp);
            if (state.counted) {
              onRepRef.current?.({ exercise: normalizeExercise(exercise), count: state.count, timestamp });
            }
            if (timestamp - lastUiUpdate >= 80 || state.counted || !state.valid) {
              lastUiUpdate = timestamp;
              setSnapshot({
                reps: state.count,
                phase: state.phase,
                valid: state.valid,
                feedback: state.feedback || (state.valid ? 'Move through one full rep' : 'Full body in frame'),
                angle: state.angle,
                status: 'ready',
                error: '',
              });
            }
          }
          frameId = requestAnimationFrame(detect);
        };
        frameId = requestAnimationFrame(detect);
      } catch (cause) {
        window.clearTimeout(cameraTimeout);
        setError(cause);
      }
    };

    start();
    return () => {
      disposed = true;
      window.clearTimeout(cameraTimeout);
      cancelAnimationFrame(frameId);
      landmarker?.close?.();
      stream?.getTracks().forEach((track) => track.stop());
      if (videoRef.current) videoRef.current.srcObject = null;
      landmarksRef.current = null;
    };
  }, [exercise, retryVersion]);

  const retry = useCallback(() => setRetryVersion((version) => version + 1), []);
  return { ...snapshot, videoRef, landmarksRef, retry };
}
