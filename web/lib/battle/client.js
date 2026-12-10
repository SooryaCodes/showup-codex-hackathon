'use client';

import { createSupabaseBrowserClient } from '../supabase/client';

export function createBattleSupabaseClient() {
  const supabase = createSupabaseBrowserClient();
  if (!supabase) {
    throw new Error('Supabase is not configured for this web app.');
  }
  return supabase;
}

export function createGuestToken() {
  const random = () => {
    if (globalThis.crypto?.randomUUID) return globalThis.crypto.randomUUID();
    const bytes = new Uint8Array(24);
    globalThis.crypto?.getRandomValues?.(bytes);
    return Array.from(bytes, (value) => value.toString(16).padStart(2, '0')).join('');
  };
  return random() + random();
}

export function storeBattleToken(code, token) {
  if (typeof window !== 'undefined') {
    window.localStorage.setItem('showup:battle:' + String(code).toUpperCase(), token);
  }
}

export function getBattleToken(code) {
  if (typeof window === 'undefined') return null;
  return window.localStorage.getItem('showup:battle:' + String(code).toUpperCase());
}

export function getOrCreateBattleToken(code) {
  return getBattleToken(code) || (() => {
    const token = createGuestToken();
    storeBattleToken(code, token);
    return token;
  })();
}

export async function getBattleRoom(supabase, code, guestToken = null) {
  const before = Date.now();
  const { data, error } = await supabase.rpc('get_battle_room', {
    p_code: String(code || '').trim().toUpperCase(),
    p_guest_token: guestToken,
  });
  const after = Date.now();
  if (error) throw error;
  if (!data) throw new Error('We could not find that battle. Check the four-letter code.');

  const serverNow = Date.parse(data.server_now);
  const serverOffset = Number.isFinite(serverNow)
    ? serverNow - ((before + after) / 2)
    : 0;
  return { room: data, serverOffset };
}

export function unwrapRpcRow(data) {
  return Array.isArray(data) ? data[0] : data;
}

export function createBattleChannel(supabase, battleId, userId) {
  return supabase.channel('battle:' + battleId, {
    config: {
      private: true,
      broadcast: { ack: true, self: false },
      presence: { key: userId || 'screen-' + Math.random().toString(36).slice(2) },
    },
  });
}

export async function broadcastBattleEvent(channel, event, payload) {
  const status = await channel.send({ type: 'broadcast', event, payload });
  if (status !== 'ok') throw new Error('Realtime update could not be sent.');
}

export function battleInviteLink(code) {
  if (typeof window === 'undefined') return '/join/' + code;
  return window.location.origin + '/join/' + encodeURIComponent(code);
}

export async function copyText(text) {
  if (navigator.clipboard?.writeText) {
    await navigator.clipboard.writeText(text);
    return;
  }
  const field = document.createElement('textarea');
  field.value = text;
  field.setAttribute('readonly', '');
  field.style.position = 'fixed';
  field.style.opacity = '0';
  document.body.appendChild(field);
  field.select();
  document.execCommand('copy');
  field.remove();
}

export function errorMessage(error, fallback = 'Something went wrong. Please try again.') {
  if (!error) return fallback;
  const message = String(error.message || error);
  if (/invalid or unavailable battle invite|battle is full/i.test(message)) {
    return 'That code has expired or the battle is full.';
  }
  return message || fallback;
}
