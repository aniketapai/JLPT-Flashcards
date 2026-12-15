# Kotobako 言葉箱

Flashcards for JLPT **N5, N4 and N3**: 3,219 vocabulary cards. It is the Flutter
version of the Vue web app in the parent folder. You can also make **collections**: named decks of
your own that you can practise on their own.

| Level | Words |
|---|---|
| N5 | 687 |
| N4 | 639 |
| N3 | 1,893 |

## Features

- **Levels**: pick N5, N4 or N3. Each level keeps its own card range.
- **Meaning or Reading**: *Meaning* asks what a word means, in either direction. *Reading* shows the word
  in kanji and asks how to read it, and skips words written in kana only. Each has its own progress.
- **Study**: tap to flip, swipe right for *Good* and left for *Again*, or use the buttons. Missed cards come
  back a few cards later. Undo, JP→EN / EN→JP / mixed, range or collection as the deck, filter by
  *last missed* or *not studied*, and shuffle.
- **Kanji levels**: every kanji is underlined by its JLPT kanji level: N5 green, N4 yellow, N3 red,
  others grey dashed.
- **Back of card**: reading, romaji, meaning, an example sentence with furigana and romaji toggles,
  and a word-by-word breakdown. Tap a word to highlight it and long-press it to hear it.
- **Dictionary**: search all levels (or one) by kanji, kana, romaji or English, then listen to a word, add it to a collection
  or study it.
- **Collections**:
  - Each one is for *Meaning* or *Reading*, and practising it asks for that. A card's bookmark adds it to the
    collection for the way you are studying.
  - Create, rename or delete a collection (delete can be undone).
  - Add words from a card's bookmark, from the Dictionary, from the word picker (search or by card-number
    range), or from the missed words of a finished session.
  - Swipe a word to remove it and drag to reorder.
  - Each collection shows a known / missed / new bar. *Practise* drills the whole collection;
    *Missed* drills only the words you got wrong last time.
- **Saved progress**: every card you grade is marked everywhere it appears: in the Dictionary, in the
  word picker and on the card. Green ✓ means last marked Good and red ✗ means
  last marked Bad.
- **Local database**: progress, settings, collections, the open session and the open tab are saved
  on the device:
  - On Android, iOS and desktop, they go in `kotobako-db.json` in the app's support folder. Each
    write is atomic and the previous save is kept as `.bak`.
  - On the web, they go in the browser's storage. That storage belongs to one address and one
    browser profile, so use `run_web.ps1` (see below).
- Light and dark themes follow the system. Japanese audio uses the phone's text-to-speech.

## Build

You need the Flutter SDK (installed at `D:\flutter`; add `D:\flutter\bin` to PATH).

```sh
flutter pub get
flutter test                 # unit + widget tests
.\run_web.ps1                # run in Chrome, keeping progress between runs
flutter build web            # -> build/web
```

Plain `flutter run -d chrome` opens a new, empty Chrome profile every time, so it starts with no
progress. `run_web.ps1` and the *Kotobako (Chrome, keeps progress)* VS Code launch config both fix
the port at 5180 (also set in `web_dev_config.yaml`) and reuse one profile in
`%LOCALAPPDATA%\Kotobako\chrome-profile`.

**Android APK.** First install Android Studio (or the command-line tools with a JDK 17–21), then run
`flutter doctor --android-licenses` and:

```sh
flutter build apk --release      # -> build/app/outputs/flutter-apk/app-release.apk
```

The release APK is signed with the debug key. That is fine for installing on your own phone, but
the Play Store needs a proper upload key.

**Windows desktop** needs Visual Studio with the C++ workload. Turn on Windows *Developer Mode*
(needed for plugin symlinks), then run `flutter build windows`.

**iOS** must be built on a Mac with Xcode.

## Icon

`tool/make_icon.ps1` draws the icon (two flashcards, 言, and a red seal) into `assets/icon/`.
`dart run flutter_launcher_icons` then makes the Android (adaptive), iOS, web and Windows icons
from it.

## Updating the deck

The data is `assets/deck.json`, copied from `../data/deck.json`. After rebuilding the deck in the
web project, copy it here again.
