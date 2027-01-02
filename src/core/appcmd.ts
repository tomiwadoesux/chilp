import { stripLead } from './router';
import { tokens } from './fuzzy';

/** Things you can say that act on the app itself, not on the list in front of you. */
export type AppCommand =
  | { cmd: 'open'; name: string }
  | { cmd: 'home' }
  | { cmd: 'back' }
  | { cmd: 'recent' }
  | { cmd: 'newList'; title?: string; folder?: string; kind?: 'text' | 'poem' }
  | { cmd: 'newFolder'; name: string }
  | { cmd: 'newShelf'; name: string }
  | { cmd: 'shelves' }
  | { cmd: 'shelve'; stack?: string; shelf: string }
  | { cmd: 'pin' }
  | { cmd: 'unpin' }
  | { cmd: 'move'; folder: string }
  | { cmd: 'search'; query: string }
  | { cmd: 'renameNote'; title: string };

const cap = (s: string) => (s ? s[0].toUpperCase() + s.slice(1) : s);

/** The app command in an utterance, or null when it is ordinary list talk. */
/** A short order on its own ("open music", "open a new note", "go home"), not a compound request that needs the brain. */
export function plainAppCommand(text: string): AppCommand | null {
  const t = text.trim();
  if (/\b(?:and|then|also|with|plus)\b|,|;/i.test(t) || t.split(/\s+/).length > 8) return null;
  return parseAppCommand(t);
}

export function parseAppCommand(text: string): AppCommand | null {
  let s = text.trim().replace(/[.!?,]+$/, '');
  s = stripLead(s).replace(/\s+please$/i, '').replace(/\s+/g, ' ');
  const lower = s.toLowerCase();
  if (!lower) return null;
  let m: RegExpMatchArray | null;

  if (/^(?:(?:go|take me) )?(?:back )?home$|^(?:show|open)(?: me)?(?: the| my)? (?:home|folders|stacks)$/.test(lower)) return { cmd: 'home' };
  if (/^(?:go )?back$/.test(lower)) return { cmd: 'back' };
  if (/^(?:show|open)(?: me)?(?: the| my| all)? recent(?: notes)?$|^see all recent$/.test(lower)) return { cmd: 'recent' };

  if ((m = lower.match(/^(?:new|create|make|start|add)(?: a| an)?(?: new)? folder(?: called| named| for)? (.+)$/))) return { cmd: 'newFolder', name: cap(m[1]) };
  // A stack is what a folder is called on screen. "Add a stack of plates" is still something to buy.
  if ((m = lower.match(/^(?:(?:new|create|make|start)(?: a| an)?(?: new)?|add(?: a| an)? new) stack(?: called| named| for)? (?!of\b)(.+)$|^add(?: a| an)? stack (?:called|named) (.+)$/))) return { cmd: 'newFolder', name: cap(m[1] ?? m[2]) };
  // A shelf holds stacks.
  if (/^(?:show|open|see)(?: me)?(?: the| my| all)?(?: the| my)? (?:shelves|cases)$/.test(lower)) return { cmd: 'shelves' };
  if ((m = lower.match(/^(?:(?:new|create|make|start)(?: a| an)?(?: new)?|add(?: a| an)? new) (?:shelf|case)(?: called| named| for)?,? (.+)$|^add(?: a| an)? (?:shelf|case) (?:called|named) (.+)$/))) return { cmd: 'newShelf', name: cap(m[1] ?? m[2]) };
  if ((m = lower.match(/^(?:put|move|add|stand) (?:(?:this|that|it)(?: stack)?|(?:the |my )?(.+?)(?: stack)?) (?:on|onto|to|in|into)(?: the| my)? (?:(.+?) (?:shelf|case)|(?:shelf|case) (.+))$/))) return { cmd: 'shelve', ...(m[1] ? { stack: m[1] } : {}), shelf: cap(m[2] ?? m[3]) };
  // "new list" is a checklist, "new note" is plain text, "new poem" keeps its line breaks.
  if ((m = lower.match(/^(?:open(?: a| an)? new|(?:new|create|make|start)(?: a| an)?(?: new)?) (list|note|poem)(?: (?:called |named |for )?(.+?))??(?: in(?: the| my)? (.+?)(?: folder| stack)?)?$/))) {
    const out: AppCommand = { cmd: 'newList' };
    if (m[2]) out.title = cap(m[2]);
    if (m[3]) out.folder = cap(m[3]);
    if (m[1] === 'note') out.kind = 'text';
    if (m[1] === 'poem') out.kind = 'poem';
    return out;
  }

  if (/^pin(?: (?:this|that|it))?(?: note| list| one)?$/.test(lower)) return { cmd: 'pin' };
  if (/^unpin(?: (?:this|that|it))?(?: note| list| one)?$/.test(lower)) return { cmd: 'unpin' };

  if ((m = lower.match(/^(?:move|put|file|send) (?:this|that|it)(?: note| list| one)? (?:to|in|into|under)(?: the| my)? (.+?)(?: folder| stack)?$/))) {
    if (/^(?:top|bottom|start|end)$/.test(m[1])) return null; // "move it to the top" is list talk
    return { cmd: 'move', folder: cap(m[1]) };
  }

  if ((m = lower.match(/^(?:where did i (?:say|write|put|mention)|what did i say about|find|search(?: for)?|look for|look up)(?: something| anything)?(?: about)?(?: the| my)? (.+)$/))) return { cmd: 'search', query: m[1] };

  if ((m = lower.match(/^(?:rename|call|name|title) (?:this|that|it)(?: note| list| one)?(?: to| as)? (.+)$/))) return { cmd: 'renameNote', title: cap(m[1]) };
  if ((m = lower.match(/^(?:the )?(?:title|name) (?:of |for )?(?:this|that|the|it)?(?: note| list| poem| one)? (?:is|should be|will be)(?: called)? (.+)$|^(?:this|the) (?:note|list|poem) is (?:called|named|titled) (.+)$|^(?:title|name)(?: it)?:? (.+)$/))) return { cmd: 'renameNote', title: cap(m[1] ?? m[2] ?? m[3]) };

  if ((m = lower.match(/^(?:open|show(?: me)?|go to|take me to)(?: the| my)? (.+?)(?: folder| stack| list| note)?$/))) return { cmd: 'open', name: m[1] };
  return null;
}

/** Best match for a spoken name among real names: exact, then starts-with, then contains. */
export function resolveName(spoken: string, names: string[]): string | null {
  const q = tokens(spoken).join(' ');
  if (!q) return null;
  const keyed = names.map((name) => ({ name, key: tokens(name).join(' ') }));
  return (
    keyed.find((k) => k.key === q)?.name ??
    keyed.find((k) => k.key && (k.key.startsWith(q) || q.startsWith(k.key)))?.name ??
    keyed.find((k) => k.key.includes(q))?.name ??
    null
  );
}
