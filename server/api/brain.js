// What somebody said, turned into what the app should do: open, find, add, tick, write, move, name, undo.
// The app sends the words, what is on screen, and the titles of the notes. The model answers with a short list of
// actions, never with the note itself, and the app checks every one of them. The gateway key never ships in the app:
// on Vercel this function signs in to AI Gateway with the deployment's own identity. Nothing is kept here.
// The instructions were chosen by a test of 221 requests. Change them only together with that test.

const MODEL = 'anthropic/claude-haiku-5.5';
const BACKUP = ['openai/gpt-6-luna'];

const DO = ['open', 'go', 'find', 'new_note', 'new_stack', 'add', 'write', 'row', 'delete_row', 'tick', 'untick', 'remove', 'rename_item', 'move_item', 'sort', 'clear', 'delete_last', 'rename_note', 'move_note', 'pin', 'delete_note', 'rename_stack', 'delete_stack', 'undo', 'ask', 'nothing'];
const str = { type: 'string' }, strs = { type: 'array', items: str };
const SCHEMA = {
  type: 'object', additionalProperties: false, required: ['actions'],
  properties: { actions: { type: 'array', items: { type: 'object', additionalProperties: false, required: ['do'], properties: {
    do: { type: 'string', enum: DO }, note: str, stack: str, to: str, query: str, kind: { type: 'string', enum: ['list', 'text', 'poem', 'table'] }, title: str, name: str, items: strs, text: str,
    columns: strs, rows: { type: 'array', items: strs }, cells: strs, which: str, from: str, item: str, qty: str, on: { type: 'boolean' }, question: str,
  } } } },
};

const SYSTEM = `You are the hands of a voice notebook. The person talks; you answer only with JSON {"actions":[...]}, in the order to run them. You never chat.
Actions. "note" is an exact title from NOTES; leave it out for the open note.
open {note} or {stack}; go {to: home|back|recent|stacks}; find {query} looks through every note
new_note {kind: list|text|poem|table, title, stack, items, text, columns, rows}; new_stack {name}
add {note, items} list items, how many goes in front in figures: "2 tins of milk", "3 mangoes"; write {note, text} text or poem, the person's own words; row {note, cells} one cell a column, times as 1:05; delete_row {note, which: number or last}
tick, untick, remove {note, items: exact names on the list}; rename_item {note, from, to, qty}; move_item {note, item, to: top|bottom} changes the order inside a list; sort {note, on}; clear {note}; delete_last {note} last line of a text
rename_note {note, title}; move_note {note, stack} puts a note in a stack; pin {note, on}; delete_note {note}; rename_stack {stack, title}; delete_stack {stack}; undo {}
ask {question} when it could mean two things and a wrong guess would lose something; nothing {} when it is not for this app
Rules.
1. Inside a text note or poem, speech is writing. Use write, word for word, unless the whole sentence is plainly an order to the app: to change this note, its name or its place, or to go somewhere. If a sentence is about life, people or things in the world, it is writing, even when it starts with open, go, delete, find or start. When unsure inside a text note, write. Never answer nothing there because words sound odd.
2. On home, a thought becomes a new text note with every word in text. Bare things to buy or do become a new list.
3. Making something new never needs a question. Give a title only if they said one, and a stack only if they said one or one is open; otherwise leave those out, the app fills them in.
4. When a note is named, act on it without opening it. A shopping list means the grocery list.
5. A question about what is in the notes: open the note it is in if the title makes that plain, otherwise find with one or two key words. To see which lists, notes or stacks there are, or a kind of them, open the stack with that name, or go to stacks or recent.
6. If they correct themselves, do only the last version. Leave out fillers.
7. "This", "that", "it", "the other one" mean LAST TOUCHED, the open note, the first of FOUND, or the next best match. "The other one" is never the one already open: take the note most like it. A short follow-up such as "and the rice" does to the new thing what LAST SAID did. "Take that back" is undo.
8. First, second, last and "the last two" count down the numbered lines, ticked ones too. Check the numbers before you answer.
9. Names may be misheard. Pick the name that sounds closest and do it, unless two fit equally well. People may speak Nigerian English or Pidgin.
10. Deleting a whole note they named is fine. Deleting everything, or something unnamed on home, needs ask.
Examples, from another notebook.
Open text note "Diary". SAID: open the window and find your shoes -> {"actions":[{"do":"write","text":"open the window and find your shoes"}]}
Open text note "Diary". SAID: she told me delete it all and start again -> {"actions":[{"do":"write","text":"she told me delete it all and start again"}]}
Open text note "Diary". SAID: name this one garden plans -> {"actions":[{"do":"rename_note","title":"Garden plans"}]}
Open list 1. [ ] Rope 2. [ ] Nails 3. [x] Glue 4. [ ] Tape. SAID: take off the bottom two -> {"actions":[{"do":"remove","items":["Glue","Tape"]}]}
Same list, LAST SAID: remove the rope. SAID: and the nails -> {"actions":[{"do":"remove","items":["Nails"]}]}
Home. SAID: I keep thinking about the sea -> {"actions":[{"do":"new_note","kind":"text","text":"I keep thinking about the sea"}]}
Home. SAID: fresh poem -> {"actions":[{"do":"new_note","kind":"poem"}]}`;

// A small brake on abuse: 60 requests a minute per address, per warm instance.
const hits = new Map();
function allowed(ip) {
  const now = Date.now();
  const h = (hits.get(ip) || []).filter((t) => now - t < 60_000);
  h.push(now);
  hits.set(ip, h);
  if (hits.size > 5000) hits.clear();
  return h.length <= 60;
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
  const screen = typeof body?.screen === 'string' ? body.screen.trim() : '';
  if (!said || said.length > 600 || !screen || screen.length > 12000) return json({ error: 'bad input' }, 400);

  const key = process.env.AI_GATEWAY_API_KEY || request.headers.get('x-vercel-oidc-token') || process.env.VERCEL_OIDC_TOKEN;
  if (!key) return json({ error: 'gateway not configured' }, 500);
  const t0 = Date.now();
  const res = await fetch('https://ai-gateway.vercel.sh/v1/chat/completions', {
    method: 'POST',
    headers: { authorization: `Bearer ${key}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      model: MODEL, models: BACKUP, stream: false, max_tokens: 700, reasoning: { effort: 'none' },
      messages: [{ role: 'system', content: SYSTEM }, { role: 'user', content: `${screen}\nSAID: ${said}` }],
      response_format: { type: 'json_schema', json_schema: { name: 'actions', strict: false, schema: SCHEMA } },
    }),
    signal: AbortSignal.timeout(6000),
  }).catch((e) => ({ ok: false, status: 504, text: async () => String(e) }));
  if (!res.ok) return json({ error: 'model call failed', status: res.status, detail: (await res.text()).slice(0, 300) }, 502);
  const out = await res.json();
  const raw = out?.choices?.[0]?.message?.content ?? '';
  // Now and then the first letters are missing. The list itself is then still whole.
  const from = (a, b, pick) => { try { return pick(JSON.parse(raw.slice(raw.indexOf(a), raw.lastIndexOf(b) + 1))); } catch { return null; } };
  const actions = from('{', '}', (x) => x.actions) ?? from('[', ']', (x) => x);
  if (!Array.isArray(actions)) return json({ error: 'no actions' }, 502);
  return json({ actions: actions.slice(0, 12), model: out?.model ?? MODEL, ms: Date.now() - t0 });
}
