'use client';

import { useEffect, useRef, useState } from 'react';
import { LocateFixed } from 'lucide-react';

const LEAFLET_JS = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.js';
const LEAFLET_CSS = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.css';
const THRISSUR = [10.5276, 76.2144];
const CAT_COLOR = { Runs: '#5b3bff', Combat: '#0a0a0a', Turf: '#16a34a', Gym: '#ef4444', Yoga: '#f59e0b' };

let leafletPromise;
function loadLeaflet() {
  if (typeof window === 'undefined') return Promise.reject(new Error('No window'));
  if (window.L) return Promise.resolve(window.L);
  if (!leafletPromise) {
    leafletPromise = new Promise((resolve, reject) => {
      if (!document.querySelector(`link[href="${LEAFLET_CSS}"]`)) {
        const css = document.createElement('link');
        css.rel = 'stylesheet';
        css.href = LEAFLET_CSS;
        document.head.appendChild(css);
      }
      const script = document.createElement('script');
      script.src = LEAFLET_JS;
      script.async = true;
      script.onload = () => resolve(window.L);
      script.onerror = () => { leafletPromise = null; reject(new Error('Map could not load')); };
      document.head.appendChild(script);
    });
  }
  return leafletPromise;
}

/** Straight-line distance in km between two [lat, lng] points. */
export function distanceKm(a, b) {
  const rad = (d) => (d * Math.PI) / 180;
  const dLat = rad(b[0] - a[0]);
  const dLng = rad(b[1] - a[1]);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a[0])) * Math.cos(rad(b[0])) * Math.sin(dLng / 2) ** 2;
  return 6371 * 2 * Math.asin(Math.sqrt(h));
}

const escapeHtml = (value) => String(value ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

export default function EventsMap({ activities, onOpen, myLocation, onLocate, height = 320 }) {
  const box = useRef(null);
  const map = useRef(null);
  const layer = useRef(null);
  const me = useRef(null);
  const [status, setStatus] = useState('loading');
  const placed = activities.filter((a) => Number.isFinite(a.latitude) && Number.isFinite(a.longitude));

  useEffect(() => {
    let cancelled = false;
    loadLeaflet().then((L) => {
      if (cancelled || !box.current || map.current) return;
      map.current = L.map(box.current, { zoomControl: false, attributionControl: true }).setView(THRISSUR, 13);
      L.control.zoom({ position: 'bottomright' }).addTo(map.current);
      L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
        maxZoom: 19,
        attribution: '&copy; OpenStreetMap',
      }).addTo(map.current);
      layer.current = L.layerGroup().addTo(map.current);
      setStatus('ready');
    }).catch(() => !cancelled && setStatus('error'));
    return () => {
      cancelled = true;
      map.current?.remove();
      map.current = null;
    };
  }, []);

  useEffect(() => {
    const L = typeof window !== 'undefined' ? window.L : null;
    if (status !== 'ready' || !L || !layer.current) return;
    layer.current.clearLayers();
    const points = [];
    for (const a of placed) {
      const color = CAT_COLOR[a.category] || '#5b3bff';
      const icon = L.divIcon({
        className: '',
        html: `<span style="display:grid;place-items:center;width:34px;height:34px;border-radius:50%;background:${color};border:3px solid #fff;box-shadow:0 4px 12px rgba(0,0,0,.25);color:#fff;font:600 12px Inter,system-ui">${a.going}</span>`,
        iconSize: [34, 34],
        iconAnchor: [17, 17],
      });
      const marker = L.marker([a.latitude, a.longitude], { icon, title: a.title, keyboard: true }).addTo(layer.current);
      marker.bindTooltip(`<b>${escapeHtml(a.title)}</b><br>${escapeHtml(a.location_name || a.area || '')}`, { direction: 'top', offset: [0, -16] });
      marker.on('click', () => onOpen?.(a.id));
      points.push([a.latitude, a.longitude]);
    }
    if (myLocation) points.push(myLocation);
    if (points.length > 1) map.current.fitBounds(points, { padding: [36, 36], maxZoom: 14 });
    else if (points.length === 1) map.current.setView(points[0], 14);
  }, [status, activities, myLocation]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    const L = typeof window !== 'undefined' ? window.L : null;
    if (status !== 'ready' || !L || !myLocation) return;
    me.current?.remove();
    me.current = L.circleMarker(myLocation, { radius: 8, color: '#fff', weight: 3, fillColor: '#2563eb', fillOpacity: 1 }).addTo(map.current).bindTooltip('You');
  }, [status, myLocation]);

  return (
    <div style={{ position: 'relative', borderRadius: 22, overflow: 'hidden', border: '1px solid #e8e8e6', height, background: '#f4f4f3', isolation: 'isolate' }}>
      <div ref={box} style={{ position: 'absolute', inset: 0 }} aria-label="Map of upcoming activities" role="application" />
      {status !== 'ready' && (
        <div style={{ position: 'absolute', inset: 0, display: 'grid', placeItems: 'center', color: '#6b6b6b', fontSize: 14 }}>
          {status === 'error' ? 'The map could not load. Check your connection.' : 'Loading map…'}
        </div>
      )}
      {status === 'ready' && placed.length === 0 && (
        <div style={{ position: 'absolute', left: 12, right: 12, top: 12, zIndex: 500, background: '#fff', borderRadius: 14, padding: '10px 12px', fontSize: 13, color: '#6b6b6b' }}>
          No activities with a location yet.
        </div>
      )}
      <button
        type="button"
        onClick={onLocate}
        style={{ position: 'absolute', left: 12, bottom: 12, zIndex: 500, display: 'flex', alignItems: 'center', gap: 6, height: 40, padding: '0 14px', borderRadius: 20, border: 0, background: '#0a0a0a', color: '#fff', font: '600 13px Inter, system-ui', boxShadow: '0 4px 14px rgba(0,0,0,.2)' }}
      >
        <LocateFixed size={16} /> {myLocation ? 'Near me' : 'Use my location'}
      </button>
    </div>
  );
}
