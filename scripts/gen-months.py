#!/usr/bin/env python3
"""Seven months of one person's notes, all made up, so the screens can be seen full.
Writes the same file for both apps: src/months.json and apple/Chilp/months.json.
In the app: Settings, Help, "Fill with example notes". Nothing here is anybody's real note."""
import json, random, os
R = random.Random(7)
SPAN = 214   # days since the first note
# stack, where its band sits (0 to 4), shelf
STACKS = [("Sunday notes", 1, "Church"), ("Bible study", 3, "Church"), ("Prayers", 0, "Church"),
  ("Listening", 2, "Music"), ("Beats", 4, "Music"), ("Verses", 1, "Music"), ("Shows", 3, "Music"),
  ("Studio", 3, "Work"), ("Clients", 0, "Work"), ("Meetings", 2, "Work"), ("Site visits", 4, "Work"),
  ("Groceries", 2, "Home"), ("Recipes", 4, "Home"), ("House", 1, "Home"), ("Car", 3, "Home"),
  ("Journal", 2, "Writing"), ("Poems", 1, "Writing"), ("Ideas", 4, "Writing"),
  ("Lisbon", 1, "Trips"), ("Austin", 3, "Trips"), ("Packing", 0, "Trips"),
  ("Inbox", 2, None), ("Gym", 4, None), ("Books", 1, None), ("Gifts", 3, None)]
SHELVES = ["Work", "Music", "Church", "Home", "Writing", "Trips"]
N = []
def L(stack, title, days, *items, pin=False, hour=None): N.append(dict(t=title, s=stack, k="list", d=days, i=[[x[2:], 1] if x.startswith("x ") else [x, 0] for x in items], p=pin, h=hour))
def T(stack, title, days, body, pin=False, hour=None): N.append(dict(t=title, s=stack, k="text", d=days, b=body, p=pin, h=hour))
def P(stack, title, days, body): N.append(dict(t=title, s=stack, k="poem", d=days, b=body))
def table(intro, head, *rows): return (intro + "\n\n" if intro else "") + "\n".join("| " + " | ".join(r) + " |" for r in (head, *rows))

# pinned
T("Listening", "TTG notes", 0, table("What he does with his voice, and what the beat does back.", ("Song", "Time", "What I heard"),
  ("Hey now", "1:11", "The pause before the second verse"), ("TV off", "2:10", "The beat flips and he changes his voice with it"),
  ("Reincarnated", "0:42", "Goes rough, like an old record"), ("Man at the garden", "3:05", "Gets louder without getting faster"),
  ("Dodger blue", "0:58", "Bass leaves for one bar"), ("Peekaboo", "1:30", "Repeats one word until it is a drum")), pin=True, hour=-0.3)
L("Groceries", "This week", 0, "x Rice", "x Chicken thighs", "Plantain", "Butter", "Two tins of tomatoes", "Oat milk", "Coffee beans", "Scotch bonnet", "Dish soap", pin=True, hour=-1.2)
L("Studio", "Before the launch", 1, "x Photograph the prototype", "x Write the first email", "Fix the sign-up page", "Ask Dayo about the film", "Book the room for the 21st", "Print twenty cards", "Send Mara the press list", pin=True)
# the last two weeks, by hand
T("Meetings", "Call with Mara", 0, "She likes the smaller one. Wants the strap shorter and the button on the left.\n\n## She asked for\n* A sample by the 12th\n* Two more colours, nothing bright\n* One page that explains it to her boss\n\nI said yes to the first two.", hour=-2.1)
T("", "New year", 1, "Woke up before everyone. The street was quiet except for one person sweeping.\n\nI don't want a list of promises this year. I want to finish the thing I already started, and to call home on Sundays.")
P("Poems", "First of January", 1, "The kettle again,\nthe same cup,\na different number on the wall.\n\nNothing has changed\nand I am so glad of it.")
L("Recipes", "Jollof for twelve", 2, "x Tatashe and tomatoes, blended", "x Onions, more than you think", "Stock from the chicken", "Thyme, curry, bay leaf", "Rice, washed until clear", "Foil under the lid", "Leave the bottom alone")
T("", "A lamp that reads the room", 2, "It gets warmer when people lower their voices. No app, no switch. You would only notice it after a week.")
L("Clients", "Harbour Coffee", 3, "x Send the three menus", "x Photos of the counter", "Change the grey", "Ask about the second shop", "Invoice after Friday")
T("Sunday notes", "Patience", 6, "James 5, the farmer and the rain.\n\n## Three points\n1. Waiting is work\n1. You can't pull a plant up to help it\n1. Somebody planted what you are eating\n\n> Waiting is not the same as doing nothing\n\nLook up the word for patience that means long breath.")
L("Austin", "Weekend in Austin", 4, "x Book the bus", "x Ask Femi for the sofa", "Breakfast tacos, the blue trailer", "The record shop on the corner", "Walk the lake before nine", "Leave by four on Sunday")
T("", "Dad's number for the plumber", 4, "Ask for Mr Bello, say it is about the kitchen. Mornings only.")
L("Gym", "Week 27", 3, "x Squats, five by five", "x Rows", "x Press ups, three sets", "Long run, slow", "Stretch the left hip")
T("Books", "What I read this year", 5, table("", ("Book", "Month", "One line"), ("The old house", "June", "Slow, and then not"), ("Small boats", "August", "I missed my stop twice"),
  ("How cities sleep", "October", "Made me look at windows"), ("A hundred kitchens", "November", "Cooked from it, still stained")))
T("Verses", "Second verse, the long one", 5, "Start on the two, not the one. Say it almost like talking.\n\n* Line about the bus\n* Line about my uncle's radio\n* The quiet bit\n\nNo rhyme on the last line. Let it hang.")
L("House", "Things to fix", 7, "x Kitchen tap", "Bedroom door sticks", "The lamp that hums", "Paint behind the sofa", "New key for Tobi")
T("Bible study", "Ruth, chapter two", 9, "She asks before she picks anything. He had already told them to leave some behind on purpose.\n\n* Why does he notice her\n* What does kindness cost him\n\nBring this up on Wednesday.")
L("Gifts", "Christmas", 8, "x Mum, the long scarf", "x Tobi, headphones", "x Grandma, the photo in a frame", "x Femi, hot sauce", "x Dayo, a notebook")
T("Shows", "The small room, December", 10, "Forty people, no stage. He turned the mic off for the last song and nobody breathed.\n\n==Do one like this.==")
L("Site visits", "Warehouse on Fifth", 11, "x Measure the door", "x Photos of the ceiling", "Where does the light come from at four", "Ask about the lift", "Power on the back wall")
L("Car", "Before the long drive", 12, "x Tyres", "x Oil", "Washer fluid", "Spare charger", "Insurance paper in the glove box")
T("Beats", "Tape 14", 12, table("", ("Name", "Speed", "What it needs"), ("Rain on tin", "84", "A bass that arrives late"), ("Auntie", "92", "Less"), ("Fourth floor", "76", "A voice, not mine")))
T("Lisbon", "What I want to remember", 20, "The hill that goes on after you think it has ended. Tiles the colour of this app.\n\nA man selling one fish. The lady who corrected my please.")
T("Prayers", "For this month", 14, "* Mum's knee\n* Dayo's interview\n* The launch, and me being kind during it\n* The family on the second floor")
# recurring things, all different
def spread(a, b, every, wobble=2):
    d = a
    while d < b: yield d; d += every + R.randint(-wobble, wobble)
FOOD = "Rice|Plantain|Yam|Eggs|Oat milk|Butter|Bread|Coffee beans|Tomatoes|Red onions|Scotch bonnet|Spinach|Chicken thighs|Mackerel|Limes|Ginger|Garlic|Yoghurt|Apples|Bananas|Black beans|Groundnut oil|Cheese|Tea bags|Honey|Pasta|Salt|Foil|Dish soap|Bin bags|Sweet potatoes|Carrots|Peppers|Flour|Frozen peas|Dates".split("|")
WHY = ["Groceries", "Big shop", "Just a few things", "For Sunday lunch", "Market", "For the week", "Dinner for six", "Nothing in the fridge", "Shop before the rain", "For Tobi's birthday"]
for n, d in enumerate(spread(8, SPAN, 8)):
    f = R.sample(FOOD, R.randint(6, 10)); L("Groceries", WHY[n % len(WHY)], d, *["x " + x if R.random() < .93 else x for x in f])
SERMON = [("The cost of quiet", "1 Kings 19", "The still small voice comes after the noise, not instead of it.", ["Elijah was tired, not wrong", "He is fed before he is told anything"]),
 ("Salt", "Matthew 5", "Salt only works when it disappears into something.", ["Nobody compliments the salt", "Too much is also a problem"]),
 ("A table in front of them", "Psalm 23", "The table is set while the trouble is still in the room.", ["He does not wait for it to be safe", "The cup is already full"]),
 ("Bread for today", "Exodus 16", "It went bad when they tried to keep it.", ["Enough is a daily word", "What am I storing"]),
 ("The second son", "Luke 15", "The older one never left and was still far from home.", ["Two ways of being lost", "The father goes out twice"]),
 ("Nets", "John 21", "Same lake, same boat, other side.", ["They had worked all night", "He had already made breakfast"]),
 ("Small beginnings", "Zechariah 4", "Do not look down on the day it starts.", ["Who laughs at the first brick", "Finish with the same hands"]),
 ("Doors", "Revelation 3", "It is knocked on, never kicked.", ["Who is outside", "Supper, not a speech"]),
 ("What Martha said", "John 11", "She says the hard thing first and the true thing next.", ["Honest is not the same as faithless", "He cries even though he knows"]),
 ("Building in the dry season", "Genesis 6", "Nobody had seen rain.", ["Work that looks silly for years", "The door is shut from outside"]),
 ("Thank you, out loud", "Luke 17", "Ten were healed and one came back.", ["He was the stranger", "Say it the same day"]),
 ("Rest", "Genesis 2", "The first full day people had was a day off.", ["Rest before work, not as a prize for it", "Turn the phone over"]),
 ("Ordinary oil", "2 Kings 4", "It ran until the jars ran out.", ["Borrow more jars", "Shut the door first"]),
 ("The long way round", "Exodus 13", "He did not take them by the short road, and said why.", ["Near is not always ready", "Carry the bones"])]
for n, d in enumerate(spread(13, SPAN, 14, 0)):
    t, ref, one, pts = SERMON[n % len(SERMON)]
    T("Sunday notes", t, d, f"{ref}\n\n{one}\n\n## Keep\n" + "\n".join("* " + p for p in pts))
STUDY = [("Psalm 1", "A tree does not rush. What is the water, for me, this month?"), ("Jonah, all of it", "He is angry about a plant. Funny, and then not."), ("Questions for Wednesday", "* Is doubt allowed at the table\n* Who decides what is small\n* What did they do on the Saturday"),
 ("Proverbs, one a day", "Day nine. The one about the soft answer. I did not manage it."), ("Nehemiah and the wall", "Each person built the bit in front of their own house."), ("Mark 4", "Asleep on a cushion. The cushion is such a strange thing to mention.")]
for n, (t, b) in enumerate(STUDY): T("Bible study", t, 24 + n * 29, b)
for n, (t, b) in enumerate([("Thank yous", "* The lift that worked\n* Femi calling for no reason\n* Rain after the heat"), ("Before the interview", "Calm hands. Say less. Listen to the end of the question."), ("For Grandma", "That the new tablets suit her, and that I go and see her before I am asked."), ("Short one", "Help me finish things.")]): T("Prayers", t, 38 + n * 41, b)
JOURNAL = [("Rain all day", "Nobody came to the studio. I drew the same hinge eleven times and the last one works."), ("Walked home", "Took the long way past the school. Somebody was practising trumpet badly and did not stop, which I respected."), ("Tired, good tired", "Carried everything up four floors. Slept in my clothes."), ("Argued with Dayo", "About a colour. It was not about the colour. I rang him after."), ("Mum's birthday", "She wore the scarf indoors. She told the story about the goat again and it was better this time."), ("Lost the keys", "They were in the fridge. I have no explanation."), ("First sale", "A stranger bought one. I read her message four times."), ("Too hot", "Worked on the floor with the fan. Everything I made today is slightly damp."), ("Quiet Sunday", "Church, rice, sleep, rice."), ("Said no", "To the big job. Felt sick, then felt light."), ("Night bus", "The driver knew everybody's stop."), ("The power went", "So we talked. Two hours, one candle, and Tobi can sing?"), ("Halfway", "Six months of this. I talk more than I write and I remember more than I did."), ("Bad meeting", "I explained it too much. Next time, show it and wait."), ("The sea", "Went with Femi. Cold, loud, perfect. Said nothing useful all day."), ("Slow morning", "Coffee, window, one page. That was enough."), ("Old photos", "I had the same face when I was four and was told off."), ("Uncle's radio", "He let me take it home. It only gets one station and it is the right one."), ("Made bread", "Flat. Ate all of it."), ("A good hour", "Between four and five. I don't know what I did differently.")]
for n, d in enumerate(spread(7, SPAN, 10, 3)): T("Journal", *(JOURNAL[n % len(JOURNAL)][0], d, JOURNAL[n % len(JOURNAL)][1]))
for n, (t, b) in enumerate([("Fourth floor", "We carried the table up\nand it is still too big,\nand nobody has said so."), ("My uncle's radio", "One station.\nIt clears its throat all night\nlike a man about to apologise."), ("August", "The heat leans on the door.\nI let it in.\nIt has nowhere else to go."), ("Instructions", "Fold the letter twice.\nDo not read it again.\nYou know what you said."), ("Market", "She weighs the tomatoes\nand my accent,\nand gives me one extra."), ("Bus 14", "Everyone asleep\nbut the driver and me,\nand one of us is paid."), ("Small", "I made a small thing.\n\nIt sat on the table\nall evening\nbeing enough."), ("After the argument", "Two cups.\nOne washed."), ("Lagos, on the phone", "Behind your voice\na generator,\na cockerel,\nmy whole childhood."), ("Snow, once", "We were all outside\nin the wrong shoes.")]): P("Poems", t, 12 + n * 20, b)
for n, (t, b) in enumerate([("Doorbell that waits", "It knows when the baby is asleep and blinks instead."), ("Names for the small one", "* Pip\n* Fold\n* Tin\n* Sunday"), ("A shop with one thing in it", "It changes every month. You can only buy the thing."), ("Map of smells", "Bakery, petrol, rain, the barber. Draw the city like that."), ("Chair for waiting", "Everybody designs chairs for sitting. Nobody designs one for waiting."), ("Cards you plant", "The thank you card is the seed packet."), ("Film idea", "One phone box. Everyone who ever used it, in the order they used it."), ("Radio for one street", "Only the people who live there can hear it, and only they can talk on it."), ("Menu by weather", "When it rains there is soup and nothing else."), ("Bag with a memory", "It tells you what you usually forget.")]): T("Ideas", t, 16 + n * 19, b)
LISTEN = [("Songs for the drive", ["The one Femi played", "x That live version with the crowd", "Anything with a choir", "x The slow one from June"]), ("Albums to sit down for", ["x The blue one", "The one with no singing", "x Her first", "The double one, in one go"]), ("Radio, heard once", ["Woman, guitar, something about a river", "Song with the wrong note that is right"]), ("Basslines", ["x The one that walks", "The one that only plays two notes", "x The late one"]), ("For the launch", ["x Start quiet", "Nothing with a drop", "End on something everyone knows"])]
for n, (t, i) in enumerate(LISTEN): L("Listening", t, 18 + n * 36, *i)
for n, d in enumerate(spread(26, SPAN, 15)): T("Beats", f"Tape {13 - n}", d, R.choice(["Three ideas, one good. The good one is the mistake at the end.", "Recorded the stairwell. It is a better drum than my drum.", "Too busy. Take out everything that is showing off.", "Slowed the choir down until it was weather.", "Made with one finger on the train. Keep it like that.", "Loop is fine. It needs a reason to stop."])) if 13 - n > 0 else None
for n, (t, b) in enumerate([("Hook, first go", "Four words. Sing it lower than feels right."), ("Lines I can't place yet", "* Something about a borrowed coat\n* The stairs know my name\n* Rent is a kind of weather"), ("Bridge", "Drop everything but the hand claps. Say the title here and nowhere else."), ("For Tobi's track", "Eight bars. Leave room, it is her song."), ("Old verse, fixed", "Cut the clever line. It was only there to be clever.")]): T("Verses", t, 22 + n * 33, b)
for n, (t, b) in enumerate([("Park, in July", "Sound was bad and it did not matter. The drummer smiled the whole time."), ("Church basement", "Three bands, one amp. Ask the second one for a tape."), ("Open mic", "Did two. Shook for the first and not for the second.")]): T("Shows", t, 46 + n * 52, b)
for n, (t, i) in enumerate([("Prototype three", ["x Thinner back", "x Softer click", "x Lose the logo", "Try it in a coat pocket"]), ("Colours", ["x Bone", "x Ink", "Clay", "x No green"]), ("Photos we need", ["x In a hand", "x On the blue chair", "Somebody laughing, not at it"]), ("Packaging", ["x No plastic", "x Opens with one hand", "A note from me inside", "x Cheaper tape"]), ("Questions people ask", ["Does it record me", "x How long does it last", "Can I get it wet", "Why blue"]), ("To learn", ["x Draft angles", "x What a gasket is for", "Anodising"]), ("The email", ["x Shorter", "x One picture", "x Ask for one thing"])]): L("Studio", t, 9 + n * 27, *i)
for n, (t, i) in enumerate([("Harbour Coffee, first visit", ["x Meet Ines", "x Count the seats", "x What do people hold while they wait"]), ("The school", ["x Sign for the gate", "x Letters a child can read from the road", "Paint that survives footballs"]), ("Mr Adeyemi's shop", ["x New board", "x Keep the old hand lettering", "x Fix the light"]), ("Ines, second shop", ["Same menu, bigger", "x No chalk", "Shelf by the door"]), ("The choir", ["x Poster", "x Programme", "x Wrong date, print again"])]): L("Clients", t, 19 + n * 38, *i)
for n, (t, b) in enumerate([("Monday, all of us", "* Dayo has the film\n* I have the page\n* Nobody has the boxes\n\nNobody has the boxes."), ("With the printer", "Two weeks, not one. Gloss is a mistake. He showed me why with his thumb."), ("Ines", "She draws while she talks. Keep the napkin."), ("The accountant", "Keep every receipt. Yes, that one too."), ("Dayo, about the film", "Start on the hands. No music until the door opens."), ("The landlord", "New lock by Friday. He said Friday twice."), ("Bank", "Bring the letter, the other letter and proof that I am me.")]): T("Meetings", t, 15 + n * 28, b)
for n, (t, i) in enumerate([("The roof", ["x Wind from the left", "x Nowhere to sit", "Good at six, terrible at noon"]), ("Shop on the corner", ["x 4.2 metres wide", "x One step, no ramp", "The smell is the bakery, keep it"]), ("Studio two", ["x Big window", "x Loud neighbours", "x Good loud, drums"])]): L("Site visits", t, 44 + n * 49, *i)
for n, (t, i) in enumerate([("Moin moin", ["x Beans, peeled, sorry", "Pepper and onion", "Egg in the middle", "Steam forty minutes"]), ("Tobi's noodles", ["Garlic first", "Soy, sugar, lime", "Too much chilli", "Egg on top"]), ("Zobo", ["Hibiscus", "Ginger", "Pineapple skin", "Cloves", "Overnight in the fridge"]), ("Bread, again", ["Strong flour", "More water than feels right", "Wait", "Wait more"]), ("Stew for the freezer", ["Blend the base", "Fry until the oil comes up", "Label it this time"]), ("Plantain, three ways", ["Black skin for sweet", "Yellow for chips", "Green for the pot"]), ("Femi's hot sauce", ["Ten scotch bonnets", "Mango", "Vinegar", "Open a window"])]): L("Recipes", t, 21 + n * 27, *i)
for n, (t, i) in enumerate([("Who has a key", ["Mum", "Tobi", "The lady downstairs"]), ("Move the living room", ["x Sofa to the window", "x Books by the door", "Lamp somewhere kinder"]), ("Plants", ["x Water on Sundays", "x The tall one hates me", "Ask about the yellow leaves"]), ("Meter readings", ["x June", "x August", "x October", "December"])]): L("House", t, 30 + n * 42, *i)
L("Car", "The noise", 66, "x Only when turning left", "x Not when it is cold", "Ask Mr Bello's brother"); L("Car", "Tickets and dates", 118, "x Road tax", "x Service in August", "Next one in February")
L("Lisbon", "Where to eat", 31, "x The place with six tables", "x Custard tarts, the wrong queue is the right one", "Grilled sardines", "x The bar with no name"); L("Lisbon", "Before I go", 44, "x Passport", "x Tell the bank", "x Learn please, thank you, sorry", "x Somebody for the plants")
T("Lisbon", "Day three", 27, "Walked until my shoes gave up. Bought shoes. Walked back.\n\nThe tram is for photographs. The bus is for getting there."); L("Austin", "Last time", 97, "x The barbecue with the queue", "x Swim in the spring", "Museum, closed on Monday")
for n, (t, i) in enumerate([("Weekend bag", ["x Charger", "x Two shirts", "x Toothbrush", "x This phone", "Umbrella"]), ("Lisbon, one bag", ["x Passport", "x Linen shirt", "x Good shoes", "x Plug with the round pins", "Less than that"]), ("Work trip", ["x Samples", "x Cards", "x The nice jacket", "Snacks"])]): L("Packing", t, 5 + n * 41, *i)
for n, d in enumerate(spread(10, SPAN, 15)): L("Gym", f"Week {26 - n * 2}", d, *R.sample(["x Squats, five by five", "x Rows", "x Press ups, three sets", "x Long run, slow", "x Swim, twenty lengths", "x Nothing, on purpose", "x Skipping rope", "x Deadlifts, light", "Stretch the left hip"], 4))
for n, (t, b) in enumerate([("Line from page ninety", "It was about a door, and it was not about a door."), ("Lend these out", "* Small boats, to Femi\n* The cookbook, to Mum, she will keep it"), ("To read", "[ ] The one Ines talked about\n[ ] Anything about bridges\n[x] The short one\n[ ] Poems, not mine"), ("Gave up on", "Three hundred pages and nobody had eaten anything.")]): T("Books", t, 33 + n * 40, b)
L("Gifts", "Mum's birthday", 88, "x Scarf, the long one", "x Call before eight", "x Cake from the other place"); L("Gifts", "People who like socks", 131, "Dad", "Dad", "Also Dad"); L("Gifts", "Tobi, turning twenty", 160, "x Microphone", "x Card everyone signs")
LOOSE=("Wifi at the studio","Parcel","Word I liked","Shirt size","Remember this song","Left at the lights")
for n, (t, b) in enumerate([("Wifi at the studio", "It is on the back of the door. Stop asking Dayo."), ("Film Ines mentioned", "Black and white, a bicycle, somebody's father."), ("Parcel", "With the lady downstairs. Bring her something."), ("Word I liked", "Lull."), ("Ask the chemist", "If the blue one and the white one can be taken together."), ("Shirt size", "Medium in the shop with the stairs. Large everywhere else."), ("Number on the wall", "It said closing down in 2019. Still open."), ("Remember this song", "Tuesday, the barber's, about ten past two."), ("Return", "Femi's drill. Also Femi's other drill."), ("Left at the lights", "Then the green gate. If you see the church you have gone too far.")]): T("" if t in LOOSE else "Inbox", t, 11 + n * 17, b)

N = [n for n in N if n["d"] <= SPAN]
for n in N: n["p"] = bool(n.get("p"))
assert sum(n["p"] for n in N) == 3
names = [s[0] for s in STACKS]
for n in N: assert n["s"] == "" or n["s"] in names, n
for i, n in enumerate(N):
    n["h"] = n["h"] if n.get("h") is not None else R.choice([7.2, 8.5, 9.7, 12.1, 13.4, 16.2, 18.3, 20.6, 21.9, 22.8]) + R.random() / 2
    if n["k"] == "text": n.setdefault("b", "")
out = {"stacks": [list(s[:2]) for s in STACKS], "shelves": [[h, [s[0] for s in STACKS if s[2] == h]] for h in SHELVES], "notes": sorted(N, key=lambda n: (n["d"], -n["h"]))}
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
for f in ("src/months.json", "apple/Chilp/months.json"):
    with open(os.path.join(root, f), "w") as fh: json.dump(out, fh, ensure_ascii=False, separators=(",", ":"))
from collections import Counter
print(len(N), "notes", Counter(n["s"] for n in N)); print(os.path.getsize(os.path.join(root, "src/months.json")), "bytes")
