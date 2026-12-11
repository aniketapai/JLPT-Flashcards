# JLPT Flashcards

Flashcards for the JLPT N5, N4 and N3 vocabulary and kanji. Every word has an example sentence with
furigana, romaji and a word-by-word breakdown. You can make your own collections and search a dictionary.

The project has two front ends:

| | Where | Stack |
|---|---|---|
| **Website** | this folder | Vue 3 + Vite |
| **App: Kotobako 言葉箱** | [`kotobako/`](kotobako/) | Flutter (Android, iOS, web) |

## Website

```sh
npm install
npm run dev      # http://localhost:5173
npm run build    # -> dist/
```

Progress, settings, collections and the open session are saved to `userdata/kotobako-db.json` by the
dev and preview servers, so they survive restarts, a different port and a different browser. When the
built site is served some other way, it saves to browser storage instead. `userdata/` is not committed.

Every word or kanji you have graded is marked wherever it appears. Green ✓ means you last marked it
Good, and red ✗ means you last marked it Bad. Kanji are underlined by their JLPT kanji level: N5 green,
N4 yellow, N3 red.

Keyboard: `Space` flips a card, `→` / `←` grade it Good / Bad, `/` opens the dictionary and `?`
shows every shortcut.

### Deck data

`data/deck.json` is built by `npm run build:deck` (`tools/build-deck.mjs`) from Anki `.apkg` decks
and the example sentences in `data/examples/`. The `.apkg` files are not in the repository. After
changing a sentence file, run `node tools/check-examples.mjs <level> <words.tsv>`. After rebuilding
the deck, copy `data/deck.json` to `kotobako/assets/deck.json`.

## App

See [`kotobako/README.md`](kotobako/README.md) for building and running it. On the web, run it with
`kotobako/run_web.ps1` so your progress is kept between runs.
