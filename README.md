# JLPT Flashcards

Flashcards for the JLPT N5, N4 and N3 vocabulary. Every word has an example sentence with
furigana, romaji and a word-by-word breakdown. You can make your own collections and search a dictionary.

Words are studied in two ways: **Meaning** (JP → EN, EN → JP or mixed) and **Reading** (see the kanji, recall how
it is read). Each keeps its own progress.
Every collection is for one of the two: ☆ (`B`) adds the card to the collection for the way you are studying, and
practising a collection asks for that.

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

Every word you have graded is marked wherever it appears. Green ✓ means you last marked it
Good, and red ✗ means you last marked it Bad. Kanji are underlined by their JLPT kanji level: N5 green,
N4 yellow, N3 red.

Keyboard: `Space` flips a card, `→` / `←` grade it Good / Bad, `/` opens the dictionary and `?`
shows every shortcut.

### Menu deck

**Menu** sits next to N5, N4 and N3: about 2,850 words for reading Japanese menus, in 35 sections (Handwritten, Izakaya,
Yakitori, Sushi, Ramen, Sake & Shochu, Allergies and so on). Pick a section above the range slider.

The words are in `data/menu/NN.txt` and the sample menu lines in `data/menu/lines.txt`. The format is described in
`tools/build-menu.mjs`. To add a word, write its line without an id, run `node tools/build-menu.mjs --ids`, then
rebuild the deck. Never change an existing id, because progress is saved under it.

### Deck data

`data/deck.json` is built by `npm run build:deck` (`tools/build-deck.mjs`) from Anki `.apkg` decks
and the example sentences in `data/examples/`. The `.apkg` files are not in the repository. After
changing a sentence file, run `node tools/check-examples.mjs <level> <words.tsv>`. After rebuilding
the deck, copy `data/deck.json` to `kotobako/assets/deck.json`.

### Romaji

The build writes romaji with a space between words (`suwatte kudasai`, `tonkotsu raamen`). Verb endings and compounds
are split by rule in `tools/romaji.mjs`; anything else is listed in `data/romaji-spaces.txt`.

## App

See [`kotobako/README.md`](kotobako/README.md) for building and running it. On the web, run it with
`kotobako/run_web.ps1` so your progress is kept between runs.
