# Forge

A Windower addon for FFXI. Forge shows your **Artifact, Relic and Empyrean** armor for every job,
tells you the **next upgrade** for each piece, and checks which **materials you already have**.

It covers every step, from the original Lv.75 pieces all the way to Artifact +4, Relic +4 and
Empyrean +3, for all 22 jobs.

## Install

1. Put the `Forge` folder in `Windower/addons/` (clone it with GitHub Desktop, or download the zip).
   The folder must be named `Forge`.
2. In game, type `//lua load forge`.
3. Type `//forge` to open the window.

To load it every time, add `lua load forge` to `Windower/scripts/init.txt`.

## How to use it

- **Pick a job** along the top. It starts on the job you're playing.
- The grid shows your pieces: Artifact, Relic and Empyrean across, Head to Feet down.
  - **Dark**: you don't have any version of this piece yet.
  - **Blue-grey**: you have it. The box shows which version.
  - **Green**: you're holding every item you need for its next upgrade.
  - **Gold**: fully upgraded.
- **Click a piece** to see its next step: which NPC to visit, what to bring, how many of each item you
  have, and which bag each one is in.
- **Path to max** lists every step left for that piece, plus totals for the whole path.
- **Shopping list** adds up the items for the next step of every piece you own on that job.
- **Print to chat** copies what's in the box to your chat log.
- **Rescan** reads your bags again. Forge also rescans by itself while the window is open.

Use the mouse wheel to scroll the text box. Drag the title bar to move the window.
Click **?** to hide or show the help text.

## What Forge counts

- Every bag on the character you're playing: inventory, Mog Safe 1 and 2, storage, locker, satchel,
  sack, case, and wardrobes 1-8.
- Everything stored on **Storage Slips**.
- Your **other characters**, if you use **findAll**. findAll saves a list of each character's items.
  Forge reads those lists (it never changes them), so it can tell you "this item is on your mule."
  Turn this on or off with the **findAll** button or `//forge findall on|off`.
  findAll only knows a character after you've logged in on it with findAll loaded.

Forge can't see some things, and it tells you when they matter: currencies (beads, units,
Gallimaufry), Rem's Tales you've stored with Monisette, and Beastcoins stored with Sagheera.

## Commands

| Command | What it does |
|---|---|
| `//forge` | Open or close the window |
| `//forge rdm` | Open on a job |
| `//forge rdm relic body` | Jump straight to one piece (sets: `af`, `relic`, `empy`) |
| `//forge list [job]` | One-line summary per set in your chat log |
| `//forge need [job]` | Shopping list in your chat log |
| `//forge scan` | Re-read your bags and findAll files |
| `//forge findall on` / `off` | Count items on your other characters |

`//fg` works as a short form of `//forge`.

## Safety

Forge only **reads** your bags, slips and findAll's files. The only file it writes is its own
`data/settings.xml` (window position and options). It never touches your game files.

## Where the data comes from

All upgrade recipes come from [BG Wiki](https://www.bg-wiki.com). Wiki content is shared under
the wiki's Creative Commons license (CC BY-NC-SA). If something looks wrong in game, please open
an issue and say which piece it is.

To rebuild `data/upgrades.lua` after a game update:

1. Open bg-wiki.com in a browser, press F12, paste `tools/dump_wiki.js` into the console and press
   Enter. It downloads `forge-wiki-data.json`.
2. Run `python3 tools/build_data.py forge-wiki-data.json <path to Windower resources items.lua> data/upgrades.lua`.
   It checks every item name against Windower's item list and lists any it can't match.

## Tests
`linkui.lua` is a copy of the shared LinkUI window toolkit (also used by MacroBuilder, bluGuide and AutoControl).
Its version is at the top of the file.


`python3 tests/run.py tests/test_forge.lua` (needs `pip install lupa`) loads Forge with a fake
Windower, clicks through the window, and renders every piece of every job.

## Credits

Forge by Linktri. MIT License.
