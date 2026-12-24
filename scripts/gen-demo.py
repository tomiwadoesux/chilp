#!/usr/bin/env python3
"""Writes the sample notes used for screenshots, once for each app, from one description.
Counts, names and days match the design boards (All folders and the folder page)."""
import json
L = lambda *items: [[i, False] if isinstance(i, str) else [i[0], True] for i in items]
D = lambda name: (name,)   # a ticked item
FOLDERS = [("Lists", 2), ("Hungkee", 0), ("Journal", 3), ("Poems", 1), ("Inbox", 4), ("Recipes", 2), ("Ideas", 0), ("Work", 3)]
# title, folder, kind, days ago, minutes into the order of that day (later = newer), content, pinned
N = [
 ("Grocery list", "Lists", "list", 0, 2, L("Milk", "Eggs", D("Bananas"), D("Bread"), "Coffee", "Greek yogurt", "Plantain", "Charger"), True),
 ("Call notes", "Lists", "text", 0, 1, "Supplier wants the deposit by Friday. Ask about the second batch, and whether delivery covers Ibadan or stops at the depot.\n\nCall back before noon and get the name of the driver.", False),
 ("Dinner for six", "Lists", "list", 1, 3, L("Jollof base", D("Two chickens"), "Plantain", "Pepper mix", "Soft drinks", "Ice", "Paper plates"), False),
 ("The walk home", "Lists", "poem", 1, 2, "The light at Challenge roundabout\nwas the colour of ripe pawpaw,\nand nobody was in a hurry.\n\nEven the okadas idled,\nlistening.\n\nI took the long way.", False),
 ("Showroom follow-ups", "Hungkee", "list", 1, 1, L(D("Call the Ibadan dealer about the March order"), "Send the new price list", "Book the truck for Thursday", "Confirm spare parts", "Update the client group"), True),
 ("Morning pages", "Journal", "list", 4, 2, L("Woke early", "Wrote before the house was up", "Quiet until seven"), False),
 ("Sunday", "Journal", "text", 4, 1, "Slept late, then the long drive. The road was empty past the toll gate and I talked the whole way, mostly to myself.\n\nWrote none of it down until now, which is the point of this thing.", False),
 ("Rain on the roof", "Poems", "poem", 5, 2, "First two lines\nAnd a rhyme still to fix before Sunday", False),
 ("Draft, untitled", "Poems", "poem", 8, 1, "Say it plain and say it once,\nthen leave the room\nbefore it asks for more.\n\nThe door knows\nhow to close.\nLet it.", False),
 ("Things to return", "Inbox", "list", 8, 2, L("Charger", "The blue folder", "The borrowed book", "And the spare key"), False),
 ("Packing list", "Inbox", "list", 9, 1, L("Charger", "Passport", "Two shirts", "Toothbrush", "Notebook", "Umbrella"), False),
 ("Jollof base", "Recipes", "list", 12, 2, L("Tomato", "Pepper", "Onion", "Thyme", "A little curry", "Low heat"), False),
 ("Moin moin", "Recipes", "text", 13, 1, "Steamed forty minutes, with egg in the middle.", False),
 ("Zobo", "Recipes", "text", 14, 1, "With ginger and pineapple, chilled overnight.", False),
 ("Notebook", "Ideas", "list", 24, 2, L("A notebook you talk to", "That keeps only the words"), False),
 ("Shelf labels", "Ideas", "text", 25, 1, "Labels that update themselves when prices change.", False),
 ("Doorbell", "Ideas", "text", 26, 1, "A quieter doorbell for the afternoon nap.", False),
 ("Weekly numbers", "Work", "list", 33, 2, L("Due Thursday", "Before the call with the showroom"), False),
 ("Display stands", "Work", "list", 34, 1, L("Follow up with the showroom about the display stands"), False),
 ("Schedule", "Work", "list", 35, 1, L("Draft the delivery schedule for the first week"), False),
]
WANT = {"Lists": 4, "Hungkee": 9, "Journal": 31, "Poems": 17, "Inbox": 12, "Recipes": 8, "Ideas": 6, "Work": 26}
FILL = {"Hungkee": ("Dealer call", "list"), "Journal": ("Evening pages", "text"), "Poems": ("Fragment", "poem"), "Inbox": ("To sort", "list"), "Recipes": ("Sunday stew", "list"), "Ideas": ("Small idea", "text"), "Work": ("To do", "list")}
for f, want in WANT.items():
    have = [n for n in N if n[1] == f]
    oldest = max(n[3] for n in have)
    for i in range(want - len(have)):
        base, kind = FILL[f]
        body = L("First thing", "Second thing") if kind == "list" else ("A line kept for later.\nAnother under it." if kind == "poem" else "A few words kept for later.")
        N.append((f"{base} {i + 1}", f, kind, oldest + 2 + i * 2, 1, body, False))
for f, want in WANT.items(): assert sum(1 for n in N if n[1] == f) == want, f

ts = ["// Written by scripts/gen-demo.py. Sample notes for screenshots; real users start empty.",
      "export type DemoNote = { title: string; folder: string; kind: 'list' | 'text' | 'poem'; days: number; order: number; items: [string, boolean][]; body: string; pinned: boolean };",
      "export const DEMO_FOLDERS: [string, number][] = " + json.dumps(FOLDERS, ensure_ascii=False) + ";",
      "export const DEMO_NOTES: DemoNote[] = ["]
sw = ["// Written by scripts/gen-demo.py. Sample notes for screenshots; real users start empty.", "import Foundation", "",
      "struct DemoNote { let title: String; let folder: String; let kind: String; let days: Int; let order: Int; let items: [(String, Bool)]; let body: String; let pinned: Bool }", "",
      "enum Demo {",
      "    static let folders: [(String, Int)] = [" + ", ".join(f'("{a}", {b})' for a, b in FOLDERS) + "]",
      "    static let notes: [DemoNote] = ["]
q = lambda s: json.dumps(s, ensure_ascii=False)
for t, f, k, d, o, c, p in N:
    items = c if k == "list" else []
    body = "" if k == "list" else c
    ts.append(f"  {{ title: {q(t)}, folder: {q(f)}, kind: '{k}', days: {d}, order: {o}, items: {json.dumps(items, ensure_ascii=False)}, body: {q(body)}, pinned: {'true' if p else 'false'} }},")
    sw.append(f"        DemoNote(title: {q(t)}, folder: {q(f)}, kind: {q(k)}, days: {d}, order: {o}, items: [" + ", ".join(f"({q(a)}, {'true' if b else 'false'})" for a, b in items) + f"], body: {q(body)}, pinned: {'true' if p else 'false'}),")
ts.append("];"); sw += ["    ]", "}"]
open("src/demo.ts", "w").write("\n".join(ts) + "\n")
open("apple/Chilp/Model/Demo.swift", "w").write("\n".join(sw) + "\n")
print(len(N), "notes")
