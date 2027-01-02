# How the Xchilp screens are built

The short version for anyone writing code here. The full record, with who decided what, is the project doc "Xchilp app design rules". Where the two disagree, the project doc is right. Sizes are in points on a 390 by 844 screen.

## Colours and type

- Paper `#F4F1EA`, card `#FFFEFB`, hairline `#DDD8CC`, edge of tables and quotes `#D5D0C4`.
- Reading text `#16181D`, grey for dates and details `#6B675F`, blue `#193882` only for what can be touched, dithered art and counts. Red `#D9482B` only while listening. Highlight `#DDE2EE`.
- Geist for the interface, Newsreader for titles and notes. Poems in Newsreader italic.
- One dither pixel is one point. Art is never scaled.
- No new art, no new use of blue, no big boxes without asking first.

## Every screen

- The top buttons start exactly where the phone's status bar ends. They are 36 round, with a 44 touch area, a hairline edge and almost no shadow.
- What scrolls under them goes blurry and pale. At rest nothing is faded.
- The content fades into the paper over about 45 above the bottom bar.
- Behind sheets and menus: black at 40 percent, 20 behind the small note menu.
- Back is a round button with only the arrow.
- Left and right margins 16, words 20 on Home and 24 in a note.

## New note and talking

- Tap: the blue button becomes the mic with a pen above it. Hold for 0.26 s: it listens at once, with one firm tap in the hand, red and 1.7 times its size.
- A circle of blur and white grows from the button's own centre and edge to 1450 in 0.65 s, and goes back in 0.36 s.
- Only the line being said is large (32 on 40) and black. The one before it steps up at 80 percent in grey, then 66 percent, then it is gone. A short red cursor follows the last word and moves with the voice. No "Listening" label.
- In New note and in a note the line being said stays in the middle. In Search the words start at the top, 29 on 38.
- A tap outside cancels and keeps nothing.

## Home

- Pinned (at most 3, plain lines), Recent notes (pages 128 by 152 that swipe sideways, at most 6), Stacks (three to a row, at most 5), Cases (three to a row, at most 6).
- A stack is a 148 box with a 104 by 22 band. A shelf is his index-tab folder from board 22 on the same 148 box: the names of its three newest stacks on the tabs, the newest note on the front card, name and number of stacks under it (boards 31, 31b, 31c). Not the glassy pocket folder.

## Opening things

- A note grows out of its own small page and goes back into it. Pulling it down closes it.
- A stack's page slides in from the right while its picture flies to the header.
- Settings comes from the left and follows the finger.

## A note

- Title 28 bold. Body 19 on 26, a blank line between parts. Heading 23 bold, subheading 19 bold. List rows 36 without lines, checklist rows 32.
- A quote has a thin grey line on its left. A table has thin grey lines and a bold first row. A folded part is its heading with a small arrow.
- The bottom has the round mic and, after a change, a pill saying what changed, with Undo.
- Titles write themselves a moment after the talking stops: two to four words, never more than five. While one is being thought of, the old title breathes in grey. A tap changes it, and a title the person chose is never touched again.

## The text of a note

One string, one line for each part, with a small mark in front of a line that is more than plain text. See `src/core/format.ts` and its Swift twin `Format.swift`. Change both together, with their tests.

## What is said

- Done on the phone at once: go home, back, undo, "in my … notes, add …", how a note looks, cases, and counting ("remove the last two").
- Everything else goes to the cloud brain (`server/api/brain.js`) with the words, the open note and the names of the notes and stacks. It answers with actions. `src/core/brain.ts` and `src/engine/think.ts` carry them out on Android, `Brain.swift` and `Book.swift` on iPhone. Change both together, with their tests. `answers.json` holds real answers and what must come of each.
- One request is one step, and Undo takes all of it back. On Home, Undo is in the strip that says what was heard.
- Words said into a written note never disappear. When there is nothing to do with them, they are written down.
- Long talk (more than 60 words, or more than 12 in a written note that does not begin like an order) is never sent there. It is kept as it was said.
- With no answer from the cloud, the older rules on the phone take over.
- The reply pill (`ReplyPill.swift`, `src/ui/reply.tsx`) is on every screen above the bottom bar. It says only what the app did, what it is asking, or what can be said next. Never a word about what was written. Three light taps as it starts to type, one firm tap when done. A question gets a Yes button for 12 s; anything else clears after 5. After 20 to 40 s of quiet it shows three things to say on this screen (`hints()`, `hintsFor()`), with real names.
- The mic stays on while moving between pages. A leaving word said alone ends it: stop, bye, that's all, done (`Leaving.swift`, `src/core/leaving.ts`). Inside a sentence it is written. A lone one said into a poem or a text that already has lines is written and asked "Stop too?", and a yes (said, or the button) ends the talk. Tapping the pill also stops. The red button stays New note.
- The iPhone hands a phrase to the brain before Apple's pause when it already reads as finished: it ends in a time, in "and then" / "next", or has a comma followed by more words (`SpeechEngine.early`). Android keeps its pause cut, because a table row is split into columns by the pauses.
- The instructions in `brain.js` and the wording of what it is shown were chosen by a test. Do not change either without running it again.

## Words

Stacks (not folders), Recent notes, Cases, Haptics (not vibration), Xchilp (never Chilp). Never say that nothing leaves the phone.

## Example notes

`scripts/gen-months.py` writes seven months of made-up notes to `src/months.json` and `apple/Chilp/months.json`. Settings, Help puts them in and takes them out. The canvas shows the same ones.

## Talking, on the iPhone

Apple's `SpeechTranscriber` may be used for one talk only. A second analyzer on the same one stops the app (every crash on builds 41 to 62 was this). `SpeechEngine` makes a new one, and a new `Microphone`, each time. Cloud phones do not have this engine, so it can only be tried on a real iPhone.
