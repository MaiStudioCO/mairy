# Mairy

A voice diary for a young child, on the Mac. She taps **ANLAT**, tells her day, listens back and taps **BİTTİ** — the day becomes a page in her diary. A grown-up, behind Touch ID, adds a title and a picture, reads and corrects the words, and keeps everything safe.

Everything stays on this Mac: her voice, her words, the pictures. No account, no cloud, no analytics.

Mairy is the offline Mac version of *Bir Varmışım*. Its interface is in Turkish.

- **Her side** (what the app opens to) — Bugün, recording (up to 5 minutes a take), listen back, her diary page with her own voice, Günlüğüm (all pages by month). Nothing she does deletes anything for good.
- **Grown-ups' side** (the key icon, then Touch ID or the Mac's password; locks itself after 10 quiet minutes) — pages with search, a page editor (title, picture, each take and its words, a correction, a private note, change date, delete), *Silinenler* (takes she removed, restorable), settings.
- **Voice to text** — on this Mac with Whisper ([WhisperKit](https://github.com/argmaxinc/WhisperKit)), in Turkish. Turn it on in Ayarlar; the model (646 MB, or 216 MB for the faster one) is copied from Hibi if Hibi already has it, otherwise downloaded once into `~/Library/Application Support/Mairy/Models`.
- **Pictures** — drag a photo or a scan of her drawing onto a page. It is shrunk to 2400 px and stripped of location and camera data.
- **Encrypted backups** to a folder or drive you choose, and **export** of the whole diary as a .zip (same layout as the Bir Varmışım web app's export).

The only internet traffic: checking GitHub for updates, downloading an update, and downloading the Whisper model once.

---

## Kurulum / Install

**[Mairy’yi indir / Download Mairy](https://github.com/MaiStudioCO/mairy/releases/latest/download/Mairy.dmg)** — dosyayı açın ve **Mairy**’yi **Applications** (Uygulamalar) klasörüne sürükleyin. Open the file and drag **Mairy** onto **Applications**.

After that Mairy updates itself: Büyükler › Ayarlar shows when a new version is ready (**Güncelle ve yeniden aç**).

Prefer Terminal? This does the same in one line:

```bash
curl -fsSL https://raw.githubusercontent.com/MaiStudioCO/mairy/main/install.sh | bash
```

The diary lives in `~/Library/Application Support/Mairy` (one folder per day: `page.json`, `ses-1.m4a`, `resim.jpg`) and is never touched by installing or updating.

## Develop

Requirements: macOS 14+, Xcode 16+ (command-line tools are enough).

```bash
swift build && swift test           # compile and run the tests
scripts/build.sh                    # makes build/Mairy.app (universal, signed)
```

Try it on a throwaway diary filled with fictional pages instead of a real one:

```bash
MAIRY_DATA_DIR=/tmp/mairy-dev MAIRY_SAMPLES=$PWD/Samples build/Mairy.app/Contents/MacOS/Mairy
```

Add `MAIRY_SNAPSHOT_DIR=/tmp/shots` to have Mairy walk through its screens, save a PNG of each and quit (`MAIRY_SNAPSHOT_ONLY=01-today,05-page` for some). The design these are checked against is in `design/` (copies of the "Mairy" Design canvas) and `docs/superpowers/specs/`.

### Ship an update

Commit your changes, then:

```bash
scripts/release.sh 1.0.1 "Ne değişti, tek cümleyle"
```

This bumps `VERSION`, builds and signs `Mairy.app` with Developer ID, has Apple notarize it, tags, pushes, and publishes a GitHub Release with `Mairy.dmg` (the download link) and `Mairy.zip` (used by the in-app updater). Installed copies check GitHub every few hours.

Signing and notarizing use the team's *Developer ID Application* certificate and the `hibi-notary` keychain profile (shared with Hibi). The updater only installs updates signed by the same Apple team (`MAIRY_TEAM_ID` in `scripts/config.sh`). Always release from the same Mac/certificate: a stable identity keeps the microphone permission and the keychain-stored backup password across updates.

### Layout

```
Sources/Mairy/
  DiaryStore.swift      plain-file storage: pages, takes, Silinenler, profile
  Audio.swift           recorder (5-minute takes, straight to disk) and player
  Transcriber.swift     on-device Turkish Whisper; ModelDownloader.swift fetches models
  PictureImporter.swift picture import (downscale, orient, strip metadata)
  Exporter.swift        whole-diary .zip
  ParentLock.swift      Touch ID / password and the 10-minute lock
  Backup.swift          encrypted backups (AES-GCM, PBKDF2 key from your password)
  Updater.swift         GitHub Releases self-update
  Views/Child/          her screens      Views/Parent/  the grown-ups' screens
Resources/              fonts (Fraunces, Nunito Sans — SIL OFL), gouache art, app icon, entitlements
Samples/                fictional pages for screenshots
scripts/                build, release, icon, sample voices
```

Art: the gouache drawings come from the Bir Varmışım asset pipeline. `scripts/clear-art-white.swift` makes their white paper transparent; `swift scripts/make-icon.swift` builds the icon from `Resources/icon-art.png`.
