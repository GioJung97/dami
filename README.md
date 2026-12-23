<p align="center">
  <img src="docs/assets/dami-icon.png" width="128" height="128" alt="Dami icon">
</p>

<h1 align="center">Dami</h1>

<p align="center">
  Offline dictation for macOS. Hold a key, speak, and the text is pasted at your cursor.<br>
  English and one other language, even in the same sentence. Your voice never leaves your Mac.
</p>

<p align="center">
  <img src="docs/assets/dami-demo.gif" width="800" alt="Holding Right Command and Right Option in a notes window: the Dami indicator shows the recording, then a check, and the sentence appears at the cursor. A second dictation mixes Korean and English.">
</p>

Speech recognition runs on your Mac with [WhisperKit](https://github.com/argmaxinc/WhisperKit). There's no account and no
subscription, and your voice isn't uploaded. English words in a sentence in your other language stay in English.

It's an early version, built for its author's daily use. It learns from the fixes you make anyway, and everything it learns can be undone.
The name comes from Korean 담다, "to hold, to put in": it holds what you say. Formerly called LocalFlow.

## Install

Apple Silicon Mac, macOS 14 or newer (so far tested on macOS 15.3 and 27.0.1), and about 1 GB free for the speech model (632 MB), which
downloads once on first launch.

### From a .dmg

Download `Dami-<version>.dmg` from [Releases](https://github.com/GioJung97/dami/releases), then:

1. Open it and drag **Dami** onto **Applications**.
2. Open Dami from Applications. Dami isn't notarized by Apple, so macOS blocks it the first time with a message that it can't
   check the app. Choose **Done**, not Move to Trash.
3. Open **System Settings › Privacy & Security** (or double-click **Privacy & Security** in the .dmg window), scroll down to **Security**, and choose **Open Anyway** next to the line about
   Dami. Confirm with your password or Touch ID, then **Open**. macOS only asks this once.
4. Setup walks you through the permissions and the model download.

To update, quit Dami (menu bar icon › Quit Dami), then drag the new version onto Applications and choose Replace. Permissions are kept,
since every version is signed the same way.

### Build from source

You need Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and an Apple Development certificate.

```bash
brew install xcodegen
# Xcode → Settings → Accounts → your Apple ID → Manage Certificates → + → Apple Development
scripts/build.sh          # Release build, installs to /Applications/Dami.app and launches it
```

Keep the same certificate and install path, so macOS keeps the permissions across rebuilds.

Run the tests with `swift test --package-path DamiCore`.

## Permissions

| Permission | Why |
|---|---|
| Microphone | To hear you while you hold the shortcut |
| Input Monitoring | Asked for only if the shortcut doesn't start with Accessibility alone. It wasn't needed on macOS 15.3, and wasn't reported on macOS 27.0.1 |
| Accessibility | To notice the shortcut in any app, to paste with ⌘V, and to read the one character before the cursor when deciding on a space. With Learn from fixes on, also to read the text of the field it pasted into, about once a second for up to 2 minutes, to see if you fix it |

## Using it

- Hold **Right ⌘ + Right ⌥** to talk, and let go to paste. The shortcut can be changed in Settings, along with an
  option to double-tap for hands-free.
- Press Esc to cancel. A recording stops on its own after 5 minutes and is transcribed.
- **Light** mode (the default) removes fillers such as "um" and "음" and some repeated words, keeps a corrected number
  ("3, no, 4" becomes "4"), and applies your Dictionary. **Raw** pastes exactly what Whisper wrote.
- Dami lives in the menu bar (a speech bubble). Its menu has your recent dictations, the language and cleanup choices, and
  **Open Dami…** for Home, History, Dictionary and Settings.
- Settings › About shows the version. Dami doesn't check for updates; **Open Releases** opens this page's releases, and
  GitHub's Watch → Custom → Releases sends an email when a new one is out.
- Settings › General › Appearance: a theme (paper and ink), a key color, and light, dark or follow the Mac.
- After setup, a quick tour walks you through a first dictation, the menu and the main window. Take it again from
  Settings › General › Quick tour.
- If nothing was recognized in a recording of a second or more, the HUD offers **Retry**, which tries the other language. A
  recording dropped as a phrase Whisper often makes up on silence, such as "Thanks for watching", offers **Paste anyway**.

## Learning from your fixes

Dami doesn't retrain Whisper. It learns around it, from fixes you make where you're already writing, and everything it learns
by itself is listed with Undo.

- **Fix in History.** Open a dictation, choose Fix…, and save what you meant. History, search, Copy and paste again use the fix,
  with the pasted text kept below it. The pencil on a Recent item in the menu opens the same box.
- **Fixes where you pasted.** In apps whose text Accessibility can read (Notes, browser text boxes, Terminal), a fix you make to the
  pasted text within 2 minutes is saved the same way. It stops watching when you switch app or field, dictate again, or a password
  field is in use, and when a chat box empties on send it keeps what was there just before. Some apps can't be read, such as cmux
  and Google Docs.
- **What you send in Claude Code.** Off by default (Settings → Privacy). Claude Code keeps every prompt you send in `~/.claude`.
  With this on, Dami compares each dictation with the prompt sent within 15 minutes, and saves what you changed in Dami's part as
  a fix. The rest of the prompt is never stored. This covers terminals such as cmux. Checked every 5 minutes, so a fix shows up in
  History 15 to 20 minutes later.
- **Learned by itself.** A fix that replaces one to three words with words that sound alike ("다미" → "Dami") becomes a Replacement
  without asking, unless a dictation you sent or kept unchanged has the same words; then it only applies next to the word it was
  fixed beside, or not at all. Changes that sound nothing like the original are taken as a change of mind and ignored, and so are
  deletions. A change within Korean is learned once it's been seen twice, since rewording looks the same. Learned ones are listed
  in Dictionary › Suggestions › Learned; Undo removes one and it isn't learned again.
- **Suggestions.** After a fix in History that changes one to three words, Dami asks "Always fix X → Y?", with how many past
  dictations have it and which words it would touch. Approving adds a Replacement for future dictations. "Not this" isn't asked
  again. One-syllable Korean fixes aren't suggested or learned, since a rule like "세 → 네" is too likely to hit something else.
- **This is what I said.** On a dictation with saved audio, it marks the text as a correct transcript and keeps the audio past
  retention, until you unmark or delete it. These pairs are for testing accuracy later.
- **How Replacements match.** Whole words, ignoring case, in languages that put spaces between words. Korean also matches with up
  to two particles after, so a rule for "클라우드" changes "클라우드에서도" but not "클라우드펀딩". Japanese, Chinese and Thai match
  anywhere in the text, since words there aren't spaced.

## Privacy

- Speech and text stay on your Mac. The network is only used to download the speech model.
- Text history is stored unencrypted in `~/Library/Application Support/Dami/` until you delete it. By default it's
  kept forever. You can change that in Settings → Privacy, including turning history off.
- Audio is only saved if you turn that on. It's kept for 7, 30 or 90 days, a year, or forever, as you choose.
- Clipboard: pasting briefly uses the clipboard, then restores what was there. That temporary text is marked so clipboard
  history apps can skip it, if they honor the marker. When there's nowhere to paste, the text stays on the clipboard as a
  normal copy.
- Only a single "a key was pressed" flag is kept, and only in memory, to decide on a space. Which key is never recorded.
- **Learn from fixes** is on by default and can be turned off in Settings → Privacy. Of the field it reads, it keeps only the text
  it pasted and what that became, never the text around it, and nothing from password fields. Fixes are deleted with their
  dictation, and follow the history setting.
- **Learn from what you send in Claude Code** is off by default. When on, Dami reads Claude Code's session files in `~/.claude/projects`
  on this Mac, and keeps only the part of a sent prompt that was its own dictation, as a fix.
- Deleting history overwrites the deleted text in the database file. **Delete all history** also removes the backup and rewrites
  the file.
- Before the database format changes in an update, a backup copy is made next to it (`Dami.backup.sqlite`). It's deleted 7
  days later.
- A recording offered for Retry or Paste anyway stays in memory only, three at most, and is gone when the app quits.
- For checking reliability and speed, the app keeps counts of dropped dictations by day and the stage times of the last 500
  dictations, in its preferences: numbers, times, audio length and language, never text.

## Languages

| Language | Status |
|---|---|
| English | Tested on real recordings |
| Korean | Tested on real recordings |
| Japanese, Chinese, Spanish, French, German, Portuguese, Vietnamese, Hindi | **Experimental.** Their prompts haven't been tested on real voices |

Cleanup rules exist for English and Korean only. Spanish, French, German, Portuguese and Vietnamese get no rules, since
words like German "er" and Portuguese "um" are real words there.

## Known limitations

- Whisper transcribes one language at a time, so the same word can come out in either language. Mixed sentences are less
  accurate than single-language ones.
- Bluetooth microphones such as AirPods are slow to start: the headset switches to its call mode, which takes 1–2 s, and its
  sound drops to call quality while you dictate. "Starting microphone…" shows meanwhile, and the start sound plays once it hears
  you. The built-in mic avoids both (menu › Microphone). Only AirPods were tried.
- Rules are deliberately narrow, so some fillers stay ("like", "어"), and sentences aren't rewritten.
- Text appears about 1.2 s after you let go for a short dictation, longer for long ones. In Auto, about 0.4 s of that is telling
  the two languages apart; choosing one language in Settings skips it.
- In fields Accessibility can't read, such as terminals, spacing between dictations is a best guess. It can miss a space
  after 2 minutes, and moving the cursor with the mouse alone can add an extra one.
- A green check means the paste was sent. In some apps, when no text field is focused, the text may not appear. It's still in
  History and in the menu's Recent list. See [known issues](docs/known-issues.md) for how to report it.
- Vocabulary in the Dictionary only helps English dictations. For other languages, use Replacements.
- Learning from fixes where you pasted only works in apps Accessibility can read. A fix seen there is matched by position, so an
  edit that crosses the edge of the pasted text isn't saved.
- Some screens show features that aren't built yet, marked as coming later.
- So far it has been used by its author only, on two Macs. Nobody else has tried it yet.
- Not checked with VoiceOver or Increase Contrast.
- No automatic updates, since that would use the network. Download a new version and replace the app (see Install).

## License

[MIT](LICENSE). WhisperKit and GRDB are also MIT licensed.
