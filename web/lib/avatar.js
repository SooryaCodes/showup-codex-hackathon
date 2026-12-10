// Open-source DiceBear avatars (https://www.dicebear.com, "notionists" style, CC0) instead of letters.
const STYLE = 'notionists';
const BG = ['f4f4f3', 'ece8ff', 'e8f1ff', 'fff1dd', 'fde8f6'];

export function dicebear(seed = 'showup', { size = 96, format = 'svg' } = {}) {
  const s = String(seed || 'showup');
  let h = 0; for (let i = 0; i < s.length; i += 1) h = (h * 31 + s.charCodeAt(i)) >>> 0;
  const bg = BG[h % BG.length];
  return `https://api.dicebear.com/9.x/${STYLE}/${format}?seed=${encodeURIComponent(s)}&size=${size}&backgroundColor=${bg}&radius=50`;
}

/** A user's photo if they set one, otherwise a stable DiceBear face seeded by their id (or name). */
export function avatarFor({ avatar_url, avatarUrl, id, user_id, display_name, name } = {}) {
  const photo = avatar_url || avatarUrl;
  if (photo) return photo;
  return dicebear(id || user_id || display_name || name);
}
