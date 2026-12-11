'use client';

import { useEffect, useRef, useState } from 'react';
import { LocateFixed } from 'lucide-react';

const LEAFLET_JS = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.js';
const LEAFLET_CSS = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.css';
const THRISSUR = [10.5276, 76.2144];
const CAT_COLOR = { Runs: '#5b3bff', Combat: '#0a0a0a', Turf: '#16a34a', Gym: '#e5484d', Yoga: '#f59e0b' };
const svg = (d) => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
// Simple line icons per activity type (drawn inline, no icon font needed).
const CAT_GLYPH = {
  Runs: svg('<circle cx="14" cy="4" r="2"/><path d="m7 21 3-6 3 2v5"/><path d="m6 12 3-4 4 1 3 4h3"/>'),
  Combat: svg('<path d="M7 11V7a2 2 0 0 1 4 0v4"/><path d="M11 9a2 2 0 0 1 4 0v3"/><path d="M15 10a2 2 0 0 1 4 0v4a6 6 0 0 1-6 6h-1a6 6 0 0 1-6-6v-3a2 2 0 0 1 4 0"/>'),
  Turf: svg('<circle cx="12" cy="12" r="9"/><path d="m12 7 4 3-1.5 4.5h-5L8 10z"/>'),
  Gym: svg('<path d="M6 7v10M18 7v10M3 10v4M21 10v4M6 12h12"/>'),
  Yoga: svg('<circle cx="12" cy="4" r="2"/><path d="M12 6v6M5 10l7 2 7-2M8 21l4-9 4 9"/>'),
};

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
      // Clean light-grey basemap with labels on top, so the pins stand out (Esri, free with attribution).
      L.tileLayer('https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Base/MapServer/tile/{z}/{y}/{x}', {
        maxZoom: 16,
        attribution: 'Tiles &copy; Esri &mdash; Esri, HERE, Garmin, &copy; OpenStreetMap contributors',
      }).addTo(map.current);
      L.tileLayer('https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Reference/MapServer/tile/{z}/{y}/{x}', {
        maxZoom: 16,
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
      const glyph = CAT_GLYPH[a.category] || CAT_GLYPH.Runs;
      const icon = L.divIcon({
        className: 'showup-pin',
        html: `<div style="position:relative;width:44px;height:54px;filter:drop-shadow(0 6px 10px rgba(10,10,10,.28))">
          <svg width="44" height="54" viewBox="0 0 44 54" aria-hidden="true"><path d="M22 53C22 53 4 33.6 4 21.5 4 11.3 12.1 3 22 3s18 8.3 18 18.5C40 33.6 22 53 22 53Z" fill="${color}" stroke="#fff" stroke-width="3"/></svg>
          <span style="position:absolute;left:0;top:9px;width:44px;display:grid;place-items:center;color:#fff">${glyph}</span>
          ${a.going ? `<b style="position:absolute;right:-6px;top:-4px;min-width:20px;height:20px;padding:0 5px;border-radius:10px;background:#fff;color:#0a0a0a;font:600 11px/20px Inter,system-ui;text-align:center;box-shadow:0 2px 6px rgba(0,0,0,.18)">${a.going}</b>` : ''}
        </div>`,
        iconSize: [44, 54],
        iconAnchor: [22, 53],
        tooltipAnchor: [0, -48],
      });
      const marker = L.marker([a.latitude, a.longitude], { icon, title: a.title, keyboard: true }).addTo(layer.current);
      marker.bindTooltip(`<b>${escapeHtml(a.title)}</b><br>${escapeHtml(a.location_name || a.area || '')} · ${a.going} going`, { direction: 'top' });
      marker.on('click', () => onOpen?.(a.id));
      points.push([a.latitude, a.longitude]);
    }
    if (myLocation) points.push(myLocation);
    if (points.length > 1) map.current.fitBounds(points, { padding: [48, 48], maxZoom: 14 });
    else if (points.length === 1) map.current.setView(points[0], 14);
  }, [status, activities, myLocation]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    const L = typeof window !== 'undefined' ? window.L : null;
    if (status !== 'ready' || !L || !myLocation) return;
    me.current?.remove();
    me.current = L.circleMarker(myLocation, { radius: 8, color: '#fff', weight: 3, fillColor: '#2563eb', fillOpacity: 1 }).addTo(map.current).bindTooltip('You');
  }, [status, myLocation]);

  return (
    <div style={{ position: 'relative', borderRadius: 22, overflow: 'hidden', border: '1px solid #e8e8e6', height, background: '#f4f4f3', isolation: 'isolate', boxShadow: '0 1px 0 rgba(0,0,0,.02)' }}>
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
        style={{ position: 'absolute', left: 12, bottom: 30, zIndex: 500, display: 'flex', alignItems: 'center', gap: 6, height: 40, padding: '0 14px', borderRadius: 20, border: 0, background: '#0a0a0a', color: '#fff', font: '600 13px Inter, system-ui', boxShadow: '0 4px 14px rgba(0,0,0,.2)' }}
      >
        <LocateFixed size={16} /> {myLocation ? 'Near me' : 'Use my location'}
      </button>
    </div>
  );
}
