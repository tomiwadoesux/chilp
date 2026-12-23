// Cloud fallback for phones with no on-device language model.
// The app sends the words (already turned into text on the phone) and the
// current list. The model answers with a short list of operations, never the
// list itself. The gateway key never ships in the app: on Vercel this function
// signs in to AI Gateway with the deployment's own identity.

const MODEL = 'anthropic/claude-haiku-5.5';
const BACKUP = ['openai/gpt-6-luna'];

const SCHEMA = {
  type: 'object',
  properties: {
    ops: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          op: { type: 'string', enum: ['add', 'check', 'uncheck', 'remove', 'rename', 'move', 'regroup', 'clear', 'undo', 'noop'] },
          items: { type: 'array', items: { type: 'string' } },
          from: { type: 'string' },
          to: { type: 'string' },
          item: { type: 'string' },
          by: { type: 'string', enum: ['section', 'none'] },
          reason: { type: 'string' },
        },
        required: ['op'],
        additionalProperties: false,
      },
    },
  },
  required: ['ops'],
  additionalProperties: false,
};

const SYSTEM = `You edit a shopping list by voice. You never write the list. You output only JSON: {"ops":[...]}.
Ops: add (items: names, quantity in the name is fine), check (items already bought or already owned), uncheck, remove (take off the list), rename (from,to), move (item, to: top|bottom), regroup (by: section|none), clear, undo, noop (reason).
Rules: use item names exactly as they appear on the list when referring to existing items. "I already have X" means check X. "Take X off" means remove. "Actually, Y" after adding X means fix X to Y. Never invent items the person did not say. If unsure, noop with a reason.`;

const SHOTS = [
  ['(empty)', 'milk, eggs, bananas, bread, butter, diet coke and peanut butter', { ops: [{ op: 'add', items: ['milk', 'eggs', 'bananas', 'bread', 'butter', 'diet coke', 'peanut butter'] }] }],
  ['1. [ ] Milk\n2. [ ] Eggs\n3. [ ] Bananas\n4. [ ] Bread', 'and then actually, I think I have bananas and bread already', { ops: [{ op: 'check', items: ['Bananas', 'Bread'] }] }],
  ['1. [ ] Milk\n2. [ ] Yogurt', 'the yogurt, make it greek yogurt', { ops: [{ op: 'rename', from: 'Yogurt', to: 'Greek yogurt' }] }],
  ['1. [ ] Milk\n2. [ ] Eggs\n3. [ ] Coffee', 'can you separate these by section of the grocery store', { ops: [{ op: 'regroup', by: 'section' }] }],
  ['1. [ ] Milk', 'what time is it', { ops: [{ op: 'noop', reason: 'not a list edit' }] }],
];

// A small brake on abuse: 30 requests a minute per address, per warm instance.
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
  return json({ ok: true, model: MODEL });
}

export async function POST(request) {
  const ip = (request.headers.get('x-forwarded-for') || 'unknown').split(',')[0].trim();
  if (!allowed(ip)) return json({ error: 'too many requests' }, 429);

  let body;
  try { body = await request.json(); } catch { return json({ error: 'bad json' }, 400); }
  const said = typeof body?.said === 'string' ? body.said.trim() : '';
  const list = typeof body?.list === 'string' ? body.list : '';
  if (!said || said.length > 400 || list.length > 6000) return json({ error: 'bad input' }, 400);

  const key = process.env.AI_GATEWAY_API_KEY || request.headers.get('x-vercel-oidc-token') || process.env.VERCEL_OIDC_TOKEN;
  if (!key) return json({ error: 'gateway not configured' }, 500);

  const messages = [{ role: 'system', content: SYSTEM }];
  for (const [l, s, a] of SHOTS) {
    messages.push({ role: 'user', content: `LIST:\n${l}\nSAID: ${s}` });
    messages.push({ role: 'assistant', content: JSON.stringify(a) });
  }
  messages.push({ role: 'user', content: `LIST:\n${list || '(empty)'}\nSAID: ${said}` });

  const t0 = Date.now();
  const res = await fetch('https://ai-gateway.vercel.sh/v1/chat/completions', {
    method: 'POST',
    headers: { authorization: `Bearer ${key}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      model: MODEL,
      models: BACKUP,
      messages,
      max_tokens: 300,
      stream: false,
      response_format: { type: 'json_schema', json_schema: { name: 'plan', strict: true, schema: SCHEMA } },
    }),
    signal: AbortSignal.timeout(8000),
  }).catch((e) => ({ ok: false, status: 504, text: async () => String(e) }));

  if (!res.ok) {
    const detail = (await res.text()).slice(0, 300);
    return json({ error: 'model call failed', status: res.status, detail }, 502);
  }
  const out = await res.json();
  const raw = out?.choices?.[0]?.message?.content ?? '';
  let ops = [];
  try {
    const parsed = JSON.parse(raw.slice(raw.indexOf('{'), raw.lastIndexOf('}') + 1));
    if (Array.isArray(parsed.ops)) ops = parsed.ops.slice(0, 6);
  } catch {}
  return json({ ops, model: out?.model ?? MODEL, ms: Date.now() - t0, usage: out?.usage ?? null });
}
