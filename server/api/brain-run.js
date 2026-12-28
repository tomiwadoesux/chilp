// A test copy only, never on main: runs fixed phrases past two models and hands back exactly what they said.
import { SCREENS, ROWS, PROMPTS, SCHEMA } from '../brain-data.js';
export const maxDuration = 300;
const MODELS = { haiku: 'anthropic/claude-haiku-5.5', luna: 'openai/gpt-6-luna' };
export async function GET(request) {
  const q = new URL(request.url).searchParams, m = MODELS[q.get('m')], sys = PROMPTS[q.get('p') ?? 'v1'], effort = q.get('e') === 'low' ? 'low' : 'none';
  const from = +(q.get('from') ?? 0), to = Math.min(+(q.get('to') ?? 60), from + 260), half = q.get('half'), via = q.get('via') ?? 'typed';
  const key = process.env.AI_GATEWAY_API_KEY || request.headers.get('x-vercel-oidc-token') || process.env.VERCEL_OIDC_TOKEN;
  if (!m || !sys || !key) return Response.json({ error: 'bad input', m: !!m, sys: !!sys, key: !!key }, { status: 400 });
  const rows = ROWS.filter((r) => r[2] === via && (!half || r[1] === half)).slice(from, to), out = [];
  const one = async ([k, , , s, said]) => {
    for (let go = 0; go < 3; go++) {
      const t0 = Date.now();
      const res = await fetch('https://ai-gateway.vercel.sh/v1/chat/completions', { method: 'POST', headers: { authorization: `Bearer ${key}`, 'content-type': 'application/json' }, signal: AbortSignal.timeout(20000), body: JSON.stringify({ model: m, stream: false, max_tokens: effort === 'none' ? 500 : 2000, reasoning: { effort }, messages: [{ role: 'system', content: sys }, { role: 'user', content: `${SCREENS[s]}\nSAID: ${said}` }], response_format: { type: 'json_schema', json_schema: { name: 'actions', strict: false, schema: SCHEMA } } }) }).catch((e) => ({ ok: false, status: 0, text: async () => String(e) }));
      if (!res.ok) { const d = (await res.text()).slice(0, 200); if (go < 2 && (res.status === 0 || res.status === 429 || res.status >= 500)) { await new Promise((r) => setTimeout(r, 1500 * (go + 1))); continue; } return { k, error: res.status, d, go }; }
      const o = await res.json(), u = o.usage ?? {};
      return { k, t: o.choices?.[0]?.message?.content ?? '', ms: Date.now() - t0, i: u.prompt_tokens, o: u.completion_tokens, r: u.completion_tokens_details?.reasoning_tokens ?? 0, c: u.prompt_tokens_details?.cached_tokens ?? 0, cost: u.cost ?? null, fin: o.choices?.[0]?.finish_reason, go };
    }
  };
  let at = 0; await Promise.all(Array.from({ length: 10 }, async () => { while (at < rows.length) out.push(await one(rows[at++])); }));
  return Response.json({ m, p: q.get('p') ?? 'v1', effort, n: rows.length, out });
}
