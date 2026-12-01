# Mairy: design (the Mac version of Bir Varmışım)

Date: 2026-12-01. Status: approved by Safa on 2026-12-01 (with the Design canvas "Mairy").
Will be committed to the new repo as `docs/superpowers/specs/2026-12-01-mairy-design.md`.

## What it is and why

Bir Varmışım is Safa's voice diary for their 4-year-old daughter. She can't
read yet. She taps ANLAT, tells the story of her day, listens back and taps
BİTTİ, and the day becomes a page in her diary. Today it is a web app
(bir-varmisim.vercel.app, repo `~/Documents/GitHub/bir-varmisim`) that sends
her voice to OpenAI for transcription, a title, a tidied text and a generated
gouache picture, and stores everything in Supabase.

The Mac version keeps the same diary **entirely on the Mac**. Safa's words:
"nothing (her words, voice etc) goes to OpenAI or Supabase." Instead of a
generated picture, the parent adds one (a photo, or a scan of her drawing).

Who uses it: she uses it **on her own**. A parent works behind a lock. Safa:
"no need to dumb down the app. the app should be visually aesthetically good
(like hibi) for both her and us adults."

## Goals

- She can open the app, tell her day and see/hear her pages without help.
- Her original voice is the record. It is saved before anything else happens.
- Her words become text on the Mac (Whisper, Turkish), so the parent can read,
  correct and search them.
- The parent adds a title, a picture and a private note, fixes the words,
  moves or deletes pages, and exports everything.
- It looks like a picture book, as good as Hibi, for both her and the adults.
- Built, signed, notarized, released and self-updated exactly like Hibi.

## Non-goals for 1.0

- Any generated picture, AI title or AI "reading version" (no local language
  model). Can come later.
- More than one child, sync between Macs, iPhone/iPad.
- Moderation/"held" pages and the approval switch from the web app. They
  existed to gate AI output; with no AI output there is nothing to gate.

## Anti-goals (a failure even if it works)

- Her voice, words, pictures or name leaving the Mac. The only network traffic
  allowed: the update check against GitHub Releases, downloading an update,
  and the one-time Whisper model download from Hugging Face. None of these
  carry diary content. No analytics, no crash reporting.
- A recording lost: to a crash, a cancelled transcription, an update, or a
  child pressing the wrong thing.
- A toddler-app look: bright primaries, bubble letters, cartoon mascots,
  confetti, streaks or rewards.

## Approaches considered

1. **Native SwiftUI app built like Hibi** (chosen). Same Swift Package setup,
   WhisperKit for Turkish, plain files per day, Touch ID lock, encrypted
   backups, build/sign/notarize/release scripts and GitHub-Releases updater,
   all copied from Hibi and adapted. Proven on this Mac and team; native feel.
2. Wrap the existing React app in a Mac shell (WKWebView/Tauri). Keeps the
   web screens, but still needs a native Whisper bridge, loses Hibi's tested
   recording, lock and updater code, and feels like a web page.
3. Electron. Same problems as 2, much heavier.

Copy Hibi's code into the new repo rather than sharing a library, so each app
can change without breaking the other.

## Decided with Safa

| Question | Decision |
|---|---|
| Where data goes | Nowhere. Everything local (see anti-goals) |
| Picture | Parent uploads one instead of generating |
| Who uses it | The daughter, on her own; parent area behind a lock |
| Look | As polished as Hibi, for child and adults alike; not dumbed down |
| How it's built | Native SwiftUI on Hibi's setup (approach 1) |
| Window | A normal window like Hibi's; she may quit or switch away (a take in progress is saved on quit). No locked full-screen mode |
| Mac account | She uses it on the parent's macOS account, so the lock is the parent's Touch ID/password, updates install as with Hibi, and Hibi's Whisper model can be copied |

## My calls (not asked; Safa can correct any)

**Identity**
- App name **Mairy** (Safa's choice; Finder, Dock, menu bar, window title). Executable/target `Mairy`. "Bir Varmışım" is not used as a name in the app.
- Bundle id `co.maistudio.mairy`. Never changes after 1.0.
- New public repo `MaiStudioCO/mairy`, local folder `~/Documents/GitHub/mairy`.
  The repo is created and pushed only with Safa's OK.
- Version starts at 1.0.0. Release assets `Mairy.dmg` and `Mairy.zip`.
- Icon: built from the pipeline's gouache `icon-art.png`
  (`~/Desktop/the-pipeline/projects/bir-varmisim/out/gen/`).
- UI language: Turkish only, using the web app's wording wherever it still applies.

**Look**
- Tokens from the web design: paper #F7F2E8, page #FFFDF7, ink #343B32,
  muted #746B5E, line #DED7C9, leaf #526B52 (deep #3E523E), sage #A9B79B,
  ochre #C69A54, clay #B76149.
- Fonts bundled (SIL OFL): Fraunces for titles, dates and her words; Nunito
  Sans for controls, including the short wide-tracked capital labels (ANLAT,
  BİTTİ, GÜNLÜĞÜM) with Turkish casing (İ, not I).
- The pipeline's gouache art (today-hero, spot drawings) is used for the app's
  own decoration and empty states. The sample pictures are used only for
  snapshot/sample data.
- Motion as in the web spec: slow breathing around the mic, a ring that follows
  real mic level while recording, a gentle page fade. Respects Reduce Motion.
- Reference layouts: the Design canvas (copies in
  `~/Documents/GitHub/bir-varmisim/design/*.dc.html`, especially TodayDesktop,
  DiaryDesktop, LibraryDesktop, ParentStudio) and the web app's
  `src/screens`. A Mac window replaces the phone frame; the child screens use
  the desktop artboards' book-like centred composition.

**Child side** (what the app opens to)
- **Bugün**: date, the gouache drawing, "Bugün neler oldu?", the big ANLAT
  mic, a quiet GÜNLÜĞÜM link. If today already has a page: a small card of it,
  "Bugünümü dinle" and "Bir şey daha anlat". Space bar also starts/stops.
- **Kayıt**: "SENİ DİNLİYORUM", level ring, pause, BİTİR, an unobtrusive VAZGEÇ.
  Up to 5 minutes a take; at 4:30 a gentle sign, at 5:00 it stops and saves.
  No silence auto-stop.
- **Dinle**: big play/pause and waveform, BİTTİ and BİR ŞEY DAHA; deleting the
  take needs a confirm. The take is already on disk at this point.
- **Nothing she does deletes for good.** VAZGEÇ or deleting a take moves it to
  `Silinenler/` in the data folder; the parent side lists these with play,
  restore and "kalıcı olarak sil". A page whose last take is removed (and has
  no picture, title or note) disappears from her diary until a take is
  restored.
- **After BİTTİ**: a short "SESİN GÜVENDE" moment, then the page. No waiting
  screen; transcription runs in the background and the child never sees it.
- **Günlük sayfası**: date in Fraunces italic, title (or the date if none),
  the picture (or a paper placeholder with a gouache spot), play button for
  her voice (all takes in order), her words in Fraunces (corrected text if
  any, else Whisper's), previous/next day arrows.
- **Günlüğüm**: picture-first grid grouped by month, age shown ("4 yaşında"),
  empty state invites the first story. No missed-day markers.
- The child side never shows: delete page, notes, settings, export.
- One page per calendar day (local time zone). More takes append to it.

**Parent side** ("Büyükler")
- Reached from a small key icon in a corner of the child side (as on the web).
  Unlock with Touch ID or the Mac's password (same `LAContext` call as Hibi).
  Stays unlocked until "Çocuk moduna dön" or 10 minutes idle.
- Layout like Hibi: a sidebar (Sayfalar, Ayarlar), the same paper look.
- **Sayfalar**: list/grid by month, search over titles, words (machine and
  corrected) and notes.
- **Page view**: title field; picture well (drag a file in, or choose one;
  replace or remove); each take with play, duration, Whisper's text and
  "yeniden yazıya dök"; one corrected-text box for the page (the machine text
  is kept separately and never overwritten); private note (never shown on the
  child side); move to another date (refused if that date has a page);
  delete a take; delete the page (confirm).
- **Ayarlar**: child's name and birth date (for "4 yaşında"); voice-to-text
  model (on/off, which size, download progress, where it's stored);
  encrypted backups to a chosen folder (from Hibi); export; updates and
  version.

**Storage** (plain files, readable without the app)
```
~/Library/Application Support/Mairy/
  profile.json                         name, birth date
  Diary/2026/11/2026-11-28/
    page.json
    ses-1.m4a, ses-2.m4a …             AAC mono, as Hibi records
    resim.jpg                          the uploaded picture
  Models/                              Whisper model
```
- `page.json`: date, title, recordings (file, seq, recordedAt, durationMs,
  waveform levels, machineText, textLanguage, textStatus), correctedText,
  parentNote, picture (file, addedAt), created, modified. ISO-8601 dates,
  pretty JSON, written atomically.
- `MAIRY_DATA_DIR` overrides the folder for tests and development, like
  `HIBI_DATA_DIR`. Only one copy of the app runs at a time unless it is set.
- Uploaded pictures: re-encoded as JPEG, longest side at most 2400 px,
  orientation applied, location and other metadata stripped.

**Voice to text**
- WhisperKit, language forced to Turkish, same model choice as Hibi
  (646 MB, or 216 MB smaller). Off until the parent turns it on in Ayarlar,
  which downloads the model once. If Hibi's model is already on this Mac
  (`~/Library/Application Support/Hibi/Models`), offer to copy it instead of
  downloading.
- A take is transcribed after BİTTİ, in the background, one at a time. Takes
  not yet transcribed (model off, app quit) are picked up at next launch.
  A failed or empty result leaves the voice untouched and shows in the
  parent's page view with a retry.

**Export**
- "Tüm günlüğü dışa aktar": a zip in the web app's format (one folder per day
  with `ses-N.m4a`, `resim.jpg`, `yazi.txt`, plus `gunluk.json` with the same
  field names), so archives from both apps read the same. Parent notes
  included only when ticked.

**Import from the web app: not in 1.0.** The web app holds only a few test
pages, and audio recorded in Chrome is WebM/Opus, which macOS can't play
without bundling an extra decoder. If real pages ever need moving, an importer
for the export zip can be added later.

**Updates and single instance**: Hibi's `Updater.swift` (checks this app's
GitHub Releases, verifies team 7XWWL64VJP, swaps the bundle, relaunches) and
its "second copy hands off and quits".

**Build and release**: Hibi's `scripts/build.sh` (arm64 and x86_64 built
separately with `--build-system native`, lipo-merged), `release.sh` (Developer
ID "Mai Studio OU (7XWWL64VJP)", notary profile `hibi-notary`, staple, DMG +
ZIP, GitHub Release), `install.sh`, `config.sh` with this app's values.
Entitlements: microphone; hardened runtime as Hibi.

**Checks**
- Unit tests: page JSON round trip, day keys, append/delete take, move date,
  corrected text never overwrites machine text, picture downscale and
  metadata strip, export zip contents and `gunluk.json` shape, "pending
  transcription" pickup, lock timeout.
- `MAIRY_SNAPSHOT_DIR` tour (from Hibi's SnapshotTour) over fictional sample
  pages using the pipeline's sample pictures and synthetic audio, capturing
  every child and parent screen without clicking.
- Never real diary data in tests.

## Left to the builder

View structure, exact animation timings, waveform drawing, how the key icon is
drawn, test layout, sample-page content (fictional).

## Open after 1.0 (not built)

Local AI title / reading version, generated or drawn-in-app pictures,
importing web pages, more than one child.
