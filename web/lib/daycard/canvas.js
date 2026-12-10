const OUTPUT_SIZES = {
  feed: { width: 1080, height: 1350 },
  story: { width: 1080, height: 1920 },
};

function coverImage(ctx, image, x, y, width, height) {
  const scale = Math.max(width / image.naturalWidth, height / image.naturalHeight);
  const sourceWidth = width / scale;
  const sourceHeight = height / scale;
  const sourceX = (image.naturalWidth - sourceWidth) / 2;
  const sourceY = (image.naturalHeight - sourceHeight) / 2;
  ctx.drawImage(image, sourceX, sourceY, sourceWidth, sourceHeight, x, y, width, height);
}

function roundedPhoto(ctx, image, x, y, width, height, radius) {
  ctx.save();
  ctx.beginPath();
  ctx.roundRect(x, y, width, height, radius);
  ctx.clip();
  coverImage(ctx, image, x, y, width, height);
  ctx.restore();
}

function text(ctx, value, x, y, size, color, weight = 700, align = 'left', maxWidth) {
  ctx.fillStyle = color;
  ctx.font = `${weight} ${size}px "Inter Tight", Inter, sans-serif`;
  ctx.textAlign = align;
  ctx.textBaseline = 'alphabetic';
  if (maxWidth) ctx.fillText(value, x, y, maxWidth);
  else ctx.fillText(value, x, y);
}

function scrim(ctx, x, y, width, height, color, opacity, direction = 'bottom') {
  const start = direction === 'top' ? y : y + height;
  const end = direction === 'top' ? y + height : y;
  const gradient = ctx.createLinearGradient(0, start, 0, end);
  const isWhite = color === '#0A0A0A';
  const wash = isWhite ? '255,255,255' : '0,0,0';
  gradient.addColorStop(0, `rgba(${wash},${opacity})`);
  gradient.addColorStop(1, `rgba(${wash},0)`);
  ctx.fillStyle = gradient;
  ctx.fillRect(x, y, width, height);
}

function valueFor(id, stats) {
  return stats.find((item) => item.id === id);
}

function drawStat(ctx, item, x, y, labelSize, valueSize, color, maxWidth) {
  const suffix = item.id === 'reps' && Number(item.value) > 0 ? ' ✓' : '';
  ctx.save();
  ctx.beginPath();
  ctx.rect(x, y - valueSize - labelSize, maxWidth, valueSize + labelSize + 12);
  ctx.clip();
  text(ctx, item.label, x, y - valueSize, labelSize, color, 500);
  text(ctx, `${item.value}${suffix}`, x, y, valueSize, color, 700, 'left', maxWidth);
  ctx.restore();
}

function activeStats(stats, selected) {
  return selected.map((id) => valueFor(id, stats)).filter(Boolean).slice(0, 6);
}

function drawCard(ctx, image, options) {
  const { width: w, height: h } = ctx.canvas;
  const { layout, color, brightness, stats, selected } = options;
  const ink = color === 'auto' ? (brightness > 0.57 ? '#0A0A0A' : '#FFFFFF') : color === 'black' ? '#0A0A0A' : '#FFFFFF';
  const shown = activeStats(stats, selected);
  const streakNumber = String(parseInt(valueFor('streak', stats)?.value, 10) || 1);
  const dateLabel = (valueFor('date', stats)?.value || new Date().toLocaleDateString([], { day: 'numeric', month: 'short' })).toUpperCase();
  const pad = w * 0.055;

  if (layout === 'framed') {
    ctx.fillStyle = '#F4F4F3';
    ctx.fillRect(0, 0, w, h);
    const px = w * 0.045;
    const py = h * 0.03;
    const pw = w - px * 2;
    const ph = h * 0.68;
    roundedPhoto(ctx, image, px, py, pw, ph, w * 0.025);
    text(ctx, `DAY ${streakNumber}`, px + w * 0.01, py + ph + h * 0.085, w * 0.075, '#0A0A0A', 700);
    text(ctx, `${dateLabel} · ${(valueFor('workout', stats)?.value || 'WORKOUT').toUpperCase()}`, w - px - w * 0.01, py + ph + h * 0.085, w * 0.031, '#6B6B6B', 600, 'right');
    shown.slice(0, 3).forEach((item, index) => {
      const x = px + index * (pw / 3);
      drawStat(ctx, item, x, h * 0.91, w * 0.028, w * 0.043, '#0A0A0A', pw / 3 - w * 0.025);
    });
    return;
  }

  if (layout === 'split') {
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(0, 0, w, h);
    const photoWidth = w * 0.58;
    coverImage(ctx, image, 0, 0, photoWidth, h);
    ctx.fillStyle = 'rgba(10,10,10,0.08)';
    ctx.fillRect(photoWidth - 2, 0, 2, h);
    const x = photoWidth + w * 0.055;
    text(ctx, 'DAY', x, h * 0.11, w * 0.035, '#6B6B6B', 600);
    text(ctx, streakNumber, x, h * 0.21, w * 0.115, '#0A0A0A', 800);
    text(ctx, (valueFor('workout', stats)?.value || 'WORKOUT').toUpperCase(), x, h * 0.265, w * 0.033, '#0A0A0A', 700);
    shown.slice(0, 5).forEach((item, index) => {
      const y = h * (0.39 + index * Math.min(0.115, 0.5 / Math.max(1, shown.length)));
      drawStat(ctx, item, x, y + h * 0.045, w * 0.025, w * 0.041, '#0A0A0A', w - x - pad);
      ctx.fillStyle = '#E8E8E8';
      ctx.fillRect(x, y + h * 0.058, w - x - pad, 2);
    });
    return;
  }

  if (layout === 'swiss') {
    ctx.fillStyle = '#5B3BFF';
    ctx.fillRect(0, 0, w, h);
    text(ctx, 'DAYS SHOWING UP', pad, h * 0.105, w * 0.036, '#FFFFFF', 700);
    text(ctx, streakNumber, pad, h * 0.28, w * 0.2, '#0A0A0A', 800);
    coverImage(ctx, image, 0, h * 0.33, w, h * 0.67);
    scrim(ctx, 0, h * 0.78, w, h * 0.22, '#FFFFFF', 0.58, 'bottom');
    text(ctx, `${(valueFor('workout', stats)?.value || 'WORKOUT').toUpperCase()}  ·  ${valueFor('reps', stats)?.value || 0} REPS COUNTED`, pad, h * 0.95, w * 0.036, ink, 700, 'left', w - pad * 2);
    return;
  }

  if (layout === 'type') {
    coverImage(ctx, image, 0, 0, w, h);
    scrim(ctx, 0, 0, w, h * 0.4, '#FFFFFF', 0.74, 'top');
    text(ctx, 'SHOW', pad, h * 0.13, w * 0.15, ink, 800);
    text(ctx, 'UP.', pad, h * 0.265, w * 0.19, ink, 800);
    text(ctx, `DAY ${streakNumber}  ·  ${dateLabel}`, pad, h * 0.32, w * 0.036, ink, 600);
    scrim(ctx, 0, h * 0.78, w, h * 0.22, '#FFFFFF', 0.64, 'bottom');
    text(ctx, shown[0] ? `${shown[0].value} ${shown[0].label.toLowerCase()}` : 'Push day, done', pad, h * 0.95, w * 0.04, ink, 700, 'left', w - pad * 2);
    return;
  }

  coverImage(ctx, image, 0, 0, w, h);

  if (layout === 'minimal') {
    const tag = valueFor('workout', stats)?.value || 'PUSH';
    const tagWidth = w * 0.36;
    const tagX = w - pad - tagWidth;
    const tagY = h * 0.045;
    ctx.fillStyle = ink === '#FFFFFF' ? 'rgba(10,10,10,0.72)' : 'rgba(255,255,255,0.82)';
    ctx.beginPath();
    ctx.roundRect(tagX, tagY, tagWidth, h * 0.048, w * 0.018);
    ctx.fill();
    text(ctx, `DAY ${streakNumber} · ${tag.toUpperCase()}`, w - pad * 1.4, tagY + h * 0.033, w * 0.027, ink, 600, 'right', tagWidth - w * 0.04);
    return;
  }

  if (layout === 'big') {
    scrim(ctx, 0, 0, w, h * 0.36, ink, brightness > 0.57 ? 0.52 : 0.68, 'top');
    scrim(ctx, 0, h * 0.76, w, h * 0.24, ink, brightness > 0.57 ? 0.52 : 0.74, 'bottom');
    text(ctx, streakNumber, pad, h * 0.195, w * 0.22, ink, 800);
    text(ctx, 'DAYS SHOWING UP', pad + w * 0.012, h * 0.235, w * 0.036, ink, 700);
    text(ctx, shown.slice(0, 3).map((item) => item.value).join('  ·  '), pad, h * 0.94, w * 0.033, ink, 600, 'left', w - pad * 2);
    return;
  }

  scrim(ctx, 0, h * 0.64, w, h * 0.36, ink, brightness > 0.57 ? 0.48 : 0.78, 'bottom');
  const columns = 3;
  const rows = Math.max(1, Math.ceil(shown.length / columns));
  const blockHeight = h * 0.26;
  const rowHeight = blockHeight / rows;
  const colWidth = (w - pad * 2) / columns;
  shown.forEach((item, index) => {
    const column = index % columns;
    const row = Math.floor(index / columns);
    const x = pad + column * colWidth;
    const y = h - pad - (rows - row - 1) * rowHeight;
    drawStat(ctx, item, x, y, w * 0.027, w * 0.048, ink, colWidth - w * 0.025);
  });
}

function loadImage(source) {
  return new Promise((resolve, reject) => {
    const image = new Image();
    if (/^https?:\/\//.test(source)) image.crossOrigin = 'anonymous'; // keep the canvas exportable
    image.onload = () => resolve(image);
    image.onerror = reject;
    image.src = source;
  });
}

export async function photoBrightness(source, layout = 'stats') {
  if (!source) return 0.35;
  const image = await loadImage(source);
  const sample = document.createElement('canvas');
  sample.width = 32;
  sample.height = 32;
  const ctx = sample.getContext('2d', { willReadFrequently: true });
  coverImage(ctx, image, 0, 0, 32, 32);
  const pixels = ctx.getImageData(0, 0, 32, 32).data;
  const yStart = layout === 'big' || layout === 'type' ? 0 : 18;
  let total = 0;
  let count = 0;
  for (let y = yStart; y < 32; y += 1) {
    for (let x = 0; x < 32; x += 1) {
      const offset = (y * 32 + x) * 4;
      total += (pixels[offset] * 0.2126 + pixels[offset + 1] * 0.7152 + pixels[offset + 2] * 0.0722) / 255;
      count += 1;
    }
  }
  return total / count;
}

export async function createDayCardCanvas({ source, size, ...options }) {
  if (!source) throw new Error('Add a check-in photo first.');
  await document.fonts?.ready;
  const dimensions = OUTPUT_SIZES[size] || OUTPUT_SIZES.feed;
  const canvas = document.createElement('canvas');
  canvas.width = dimensions.width;
  canvas.height = dimensions.height;
  const ctx = canvas.getContext('2d');
  const image = await loadImage(source);
  drawCard(ctx, image, { ...options, ...dimensions });
  return canvas;
}

export async function downloadDayCard(options) {
  const canvas = await createDayCardCanvas(options);
  const blob = await new Promise((resolve, reject) => canvas.toBlob((value) => value ? resolve(value) : reject(new Error('Could not export this card.')), 'image/png'));
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = `showup-day-card-${options.size === 'story' ? 'story' : 'feed'}.png`;
  link.click();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
  return canvas;
}

export async function shareDayCard(options) {
  const canvas = await createDayCardCanvas(options);
  const blob = await new Promise((resolve, reject) => canvas.toBlob((value) => value ? resolve(value) : reject(new Error('Could not export this card.')), 'image/png'));
  const file = new File([blob], `showup-day-card-${options.size}.png`, { type: 'image/png' });
  const caption = options.caption || '';
  const canShareFile = typeof navigator !== 'undefined' && navigator.share && navigator.canShare?.({ files: [file] });
  if (canShareFile) {
    try {
      await navigator.share({ files: [file], title: 'My Showup Day Card', text: caption });
      return 'shared';
    } catch (error) {
      if (error?.name === 'AbortError') return 'cancelled';
    }
  }
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = `showup-day-card-${options.size}.png`;
  link.click();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
  return 'downloaded';
}
