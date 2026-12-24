// Cloud speech-to-text for phones that have not downloaded the on-device speech model.
// The app sends a short clip (up to about 40 seconds of 16 kHz mono WAV, base64).
// The gateway key never ships in the app: on Vercel this function signs in to
// AI Gateway with the deployment's own identity.

const MODELS = ['openai/gpt-transcribe', 'microsoft/mai-transcribe-2.5'];

const hits = new Map();
function allowed(ip) {
  const now = Date.now();
  const h = (hits.get(ip) || []).filter((t) => now - t < 60_000);
  h.push(now);
  hits.set(ip, h);
  if (hits.size > 5000) hits.clear();
  return h.length <= 30;
}

const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });

export async function GET() {
  return json({ ok: true, models: MODELS });
}

export async function POST(request) {
  const ip = (request.headers.get('x-forwarded-for') || 'unknown').split(',')[0].trim();
  if (!allowed(ip)) return json({ error: 'too many requests' }, 429);

  let body;
  try { body = await request.json(); } catch { return json({ error: 'bad json' }, 400); }
  const audio = typeof body?.audio === 'string' ? body.audio : '';
  // 40 s of 16 kHz 16-bit mono is 1.28 MB, about 1.7 MB as base64.
  if (audio.length < 2000 || audio.length > 1_800_000) return json({ error: 'bad audio' }, 400);

  const key = process.env.AI_GATEWAY_API_KEY || request.headers.get('x-vercel-oidc-token') || process.env.VERCEL_OIDC_TOKEN;
  if (!key) return json({ error: 'gateway not configured' }, 500);

  const t0 = Date.now();
  let last = '';
  for (const model of MODELS) {
    try {
      const res = await fetch('https://ai-gateway.vercel.sh/v4/ai/transcription-model', {
        method: 'POST',
        headers: {
          authorization: `Bearer ${key}`,
          'ai-gateway-protocol-version': '0.0.1',
          'ai-transcription-model-specification-version': '4',
          'ai-model-id': model,
          'content-type': 'application/json',
        },
        body: JSON.stringify({ audio, mediaType: 'audio/wav' }),
        signal: AbortSignal.timeout(12000),
      });
      if (!res.ok) { last = `${model} ${res.status}: ${(await res.text()).slice(0, 200)}`; continue; }
      const out = await res.json();
      return json({ text: String(out?.text ?? '').trim(), model, seconds: out?.durationInSeconds ?? null, ms: Date.now() - t0 });
    } catch (e) {
      last = `${model}: ${String(e)}`;
    }
  }
  return json({ error: 'transcription failed', detail: last }, 502);
}
