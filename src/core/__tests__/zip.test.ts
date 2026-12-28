// @ts-nocheck: this one runs in Node and asks Python to open the file.
import { execFileSync } from 'child_process';
import { mkdtempSync, writeFileSync } from 'fs';
import { tmpdir } from 'os';
import { join } from 'path';
import { crc32, fileNames, zip } from '../zip';

const bytes = (t: string) => new Uint8Array(Buffer.from(t, 'utf8'));

test('crc', () => { expect(crc32(bytes('123456789'))).toBe(0xcbf43926); });

test('names are safe and never used twice', () => {
  expect(fileNames([{ folder: 'Lists', title: 'Milk' }, { folder: 'Lists', title: 'milk' }, { folder: 'A/B', title: '..' }])).toEqual(['Lists/Milk.txt', 'Lists/milk 2.txt', 'A B/Untitled.txt']);
});

test('another program can open it', () => {
  const file = join(mkdtempSync(join(tmpdir(), 'zip-')), 'notes.zip');
  writeFileSync(file, zip([{ name: 'Lists/Ẹ̀wà.txt', data: bytes('Rice\nBeans, ẹ̀wà'), at: Date.UTC(2026, 11, 27) }, { name: 'Poems/Rain.txt', data: bytes('The roof'), at: Date.now() }]));
  const out = execFileSync('python3', ['-c', 'import sys,zipfile;z=zipfile.ZipFile(sys.argv[1]);assert z.testzip() is None;print("|".join(n+"="+z.read(n).decode() for n in z.namelist()))', file], { encoding: 'utf8', env: { ...process.env, PYTHONIOENCODING: 'utf8' } });
  expect(out.trim()).toBe('Lists/Ẹ̀wà.txt=Rice\nBeans, ẹ̀wà|Poems/Rain.txt=The roof');
});
