/** A plain zip file with nothing squeezed, enough to hand over one text file a note. */
const TABLE = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
export function crc32(b: Uint8Array): number {
  let c = 0xffffffff;
  for (const x of b) c = TABLE[(c ^ x) & 255] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

export type ZipFile = { name: string; data: Uint8Array; at: number };

/** Names that are safe as file names, each one used once: a second "Lists/Milk.txt" becomes "Lists/Milk 2.txt". */
export function fileNames(notes: { folder: string; title: string }[]): string[] {
  const used = new Set<string>();
  const safe = (t: string) => t.replace(/[\\/:*?"<>|\u0000-\u001f]/g, ' ').replace(/\s+/g, ' ').trim().replace(/^\.+|\.+$/g, '').slice(0, 80) || 'Untitled';
  return notes.map((n) => {
    const base = `${safe(n.folder)}/${safe(n.title)}`;
    let name = base;
    for (let i = 2; used.has(name.toLowerCase()); i++) name = `${base} ${i}`;
    used.add(name.toLowerCase());
    return name + '.txt';
  });
}

export function zip(files: ZipFile[]): Uint8Array {
  const enc = new TextEncoder();
  const parts: Uint8Array[] = [], index: Uint8Array[] = [];
  let at = 0, indexSize = 0;
  const head = (sig: number, extra: number[], f: ZipFile, name: Uint8Array, crc: number) => {
    const d = new Date(f.at);
    const time = (d.getHours() << 11) | (d.getMinutes() << 5) | (d.getSeconds() >> 1);
    const day = (Math.max(0, d.getFullYear() - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate();
    const b: number[] = [];
    const u16 = (n: number) => b.push(n & 255, (n >>> 8) & 255), u32 = (n: number) => { u16(n & 65535); u16(n >>> 16); };
    u32(sig);
    if (sig === 0x02014b50) u16(20);
    // Bit 11: the names are UTF-8.
    u16(20); u16(0x0800); u16(0); u16(time); u16(day); u32(crc); u32(f.data.length); u32(f.data.length); u16(name.length); u16(0);
    if (sig === 0x02014b50) { u16(0); u16(0); u16(0); u32(0); u32(extra[0]); }
    return Uint8Array.from(b);
  };
  for (const f of files) {
    const name = enc.encode(f.name), crc = crc32(f.data);
    const local = head(0x04034b50, [], f, name, crc), entry = head(0x02014b50, [at], f, name, crc);
    parts.push(local, name, f.data); index.push(entry, name);
    at += local.length + name.length + f.data.length; indexSize += entry.length + name.length;
  }
  const end = new DataView(new ArrayBuffer(22));
  end.setUint32(0, 0x06054b50, true); end.setUint16(8, files.length, true); end.setUint16(10, files.length, true); end.setUint32(12, indexSize, true); end.setUint32(16, at, true);
  const all = [...parts, ...index, new Uint8Array(end.buffer)];
  const out = new Uint8Array(all.reduce((n, p) => n + p.length, 0));
  let o = 0;
  for (const p of all) { out.set(p, o); o += p.length; }
  return out;
}
