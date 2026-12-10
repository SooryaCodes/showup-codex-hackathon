import { mkdir, writeFile } from 'node:fs/promises';
import path from 'node:path';

// Development-only helper: saves generated artwork into public/art. Disabled in production builds.
export async function POST(request) {
  if (process.env.NODE_ENV === 'production') return new Response('Not found', { status: 404 });
  const { name, dataUrl } = await request.json();
  if (!/^[a-z0-9-]{1,40}$/.test(name || '') || !/^data:image\/png;base64,/.test(dataUrl || '')) {
    return Response.json({ error: 'Bad input' }, { status: 400 });
  }
  const dir = path.join(process.cwd(), 'public', 'art');
  await mkdir(dir, { recursive: true });
  const bytes = Buffer.from(dataUrl.split(',')[1], 'base64');
  await writeFile(path.join(dir, `${name}.png`), bytes);
  return Response.json({ saved: `/art/${name}.png`, bytes: bytes.length });
}
