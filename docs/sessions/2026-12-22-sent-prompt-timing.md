# 2026-12-22 — When and how fixes from Claude Code are recorded (discussion only)

No code changed. Branch `sent-prompt-timing`, from `main` at 1.2.1. Nothing below is decided unless it says so. Examples are made up.

## The question
The owner dictated into Claude Code in Terminal, fixed a misheard name before sending, and asked whether the fix was recorded.
What matters to the owner is that **the original, the audio and the fix are recorded reliably**. Judging accuracy comes later.

## What was checked (this Mac, read-only)
- Dictation 720 (11:31:29): original text and audio saved. The fixed prompt was in Claude Code's session file 14 s later.
- At 11:45 the fix was not in Dami yet. Expected: its 15 minutes closed at 11:46:29, and checks run every 5 minutes.
  **Open:** nobody has confirmed that it arrived. See "Next".
- The live watch lost the pasted text (`spanLost`) for all of 718–723, in Terminal.
- Fixes saved so far, all time, by app and source:

| App | Read live from the field (`auto`) | From the sent prompt (`sent`) |
|---|---|---|
| Google Chrome | 18 | not applicable |
| cmux | 23 | 27 |
| Terminal | 3 | 3 |

- Chrome isn't complete either: 5 of 33 live watches since 2026-12-15 ended `spanLost`. Whether any held a fix is unknown.

## How it works now
Two separate paths:
1. **Live** (`PasteWatcher`): reads the field once a second for up to 2 minutes, and saves when the watch ends (sent, next
   dictation, app or field changed). Works in Chrome and similar. In Terminal, Accessibility hands over the whole screen and
   scrollback, so the pasted text is easily lost; the likely reason is Claude Code redrawing the screen (not tested).
2. **Sent prompt** (`SentPromptWatcher`, `SentPrompt`): only for Claude Code. Every 5 minutes, dictations older than 15 minutes are
   compared **once** with the prompts sent in those 15 minutes. So a fix shows up about 15 to 20 minutes after dictating.

Three things were easy to mix up:
- **Comparing** here is how the fix is *recorded*: the prompt has to be lined up with the dictation to know what changed.
- **Learning** follows by itself: a change that sounds alike and isn't contradicted becomes a replacement, with Undo.
- **Evaluating** accuracy from the saved records is separate and later.

And two different times:
- **When to compare:** now, after 15 minutes. Waiting exists because each dictation is compared once; too early would end as
  `notFound` for a prompt not sent yet.
- **How late a prompt still counts:** 15 minutes. Longer catches late sends but risks linking to a similar, unrelated prompt.

What happens within the 15 minutes (from reading the code):

| Case | Fix recorded? |
|---|---|
| Sent, then the window is closed | Yes, Claude Code keeps the prompt in a file |
| Dami quit and opened again | Yes, waiting dictations are compared after launch |
| Window closed without sending | No, there is no sent prompt |
| Sent after more than 15 minutes | No |
| Typed in Terminal outside Claude Code | Not by this path |

## Problem found: a fixed resend loses to the original
`SentPrompt.bestMatch` takes the prompt with the highest coverage: the share of the dictation's words found in it, in order, at
least 50 %. Dictated: "내일 Dan이 발표 자료 보내줘" (5 words, the name misheard).

| Sent | Coverage | Result |
|---|---|---|
| 내일 날씨 알려줘 | 1/5 | Dropped, under 50 % |
| 내일 Dami 발표 자료 보내줘 | 4/5 | **Chosen**, the fix is recorded |
| 발표 자료 다시 보내줘 | 3/5 | A candidate, but lower |

It fails when the dictation is sent as it is, stopped, fixed and sent again:

| Sent | Coverage | Result |
|---|---|---|
| 내일 Dan이 발표 자료 보내줘 (stopped) | 5/5 | Chosen, recorded as `unchanged` |
| 내일 Dami 발표 자료 보내줘 | 4/5 | Loses, so **the fix is missed** |

An untouched copy always scores 100 %. The owner did exactly this today (dictation 721). Found by reading the code; no test yet.

## Options discussed

| Option | Good | Bad |
|---|---|---|
| Keep 15 minutes | Sees every prompt before choosing; already works | Fix appears 15–20 minutes later |
| Once a day | Same accuracy, slightly less work | Fixes and learning a day late; the saving is small, since only added lines are read |
| Every 30 s while a dictation waits | Fast, simple | Polling; replaced by the next option |
| At the moment of sending (owner's idea) | Within seconds; no polling; nothing ends early as `notFound` | See below |
| At sending, provisional, final after 15 minutes | Fast, and can still be corrected | Most code |

**At the moment of sending** would use FSEvents on `~/.claude/projects`: a new line in a session file is the signal. No network is
involved. Downsides:
1. It may settle on the first similar prompt before the real one is sent.
2. It can overlap with the live watch (up to 2 minutes), and one could overwrite the other's fix. Today the 15 minutes keep them apart.
3. A wrongly learned replacement would apply sooner.
4. The files also change while Claude replies, so events are frequent: group them and read only what was added. Load not measured
   (v1.2 measured 0.8 s for all 250 MB, once).
5. The periodic check must stay, for missed events and for prompts sent while Dami was closed.
6. It makes recording faster but hardly records *more* fixes.

**Provisional, then final** answers 1 and 3: save at sending; within 15 minutes, replace it if a better prompt arrives; learn only
once final. 2, 4 and 5 remain.

## Recommendation (agent; the owner hasn't decided)
1. **Fix the choice first.** Among prompts that are nearly the same text, take the last one sent. Small, useful whatever the timing,
   and the only item here that recovers fixes now lost. Keep highest coverage between prompts that clearly differ.
2. **Then, only if the wait is a bother,** provisional recording at the moment of sending.
3. Keep 15 minutes as the matching range. The median send was 22 s after dictating (v1.2 plan).

## Next
- [ ] **On the Mac this was dictated on:** check that 720 now has a fix with source `sent`, and how 721 ended. Each Mac has its own
  database, so another Mac can't show this. If 720 has no fix, that is a bug, and comes first.
- [ ] Owner: decide on 1, and whether 2 is wanted.
- [ ] For 1, tests in `SentPromptTests` first: stopped and resent with a fix; a similar but different later prompt; the same sentence
  dictated twice. Decide what "nearly the same" means, and measure old rule against new on a copy of the database, counts only.
- [ ] For 2, settle the order between the live watch and the sent prompt before writing code, and measure the load.

Code: `Dami/Insertion/SentPromptWatcher.swift`, `Dami/Insertion/PasteWatcher.swift`, `DamiCore/Sources/DamiCore/SentPrompt.swift`,
`Dami/Storage/Store.swift` (`dictationsToCompareWithSent`, `recordSent`).
