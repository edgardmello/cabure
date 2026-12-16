<p align="center">
  <img src="./Resources/icon-src/cabure-icon.svg" width="128" alt="Caburé icon: two glowing amber owl eyes under white brows on a night-blue tile.">
</p>

<h1 align="center">Caburé</h1>

<p align="center">Press ⇧⌘F and find anything on your Mac — files, text inside documents and images, and your local AI conversations.</p>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./assets/readme/search-en-dark.png">
  <img src="./assets/readme/search-en-light.png" width="100%" alt="The search panel: readme is typed, eight results are ranked by relevance with the matching part in blue, and the footer shows the search took 0.2 milliseconds.">
</picture>
</p>

Caburé is a file search tool for macOS that works like Everything on Windows: it keeps its own in-memory index of every file name on your disk instead of relying on Spotlight. Press ⇧⌘F, a search field appears in the middle of the screen, and results update with every keystroke. When files are created, renamed or deleted, the index follows along in real time.

Beyond file names, it searches text inside documents and images (recognized locally with macOS Vision), connected external drives, and locally saved Claude Code, Codex and WorkBuddy conversations. All searches files and topics together; AI Topics shows conversations only.

The name comes from the caburé, a small Brazilian owl (from Tupi *kaburé*) that sees in the dark.

## Why it's fast

- **File names live in one contiguous block of memory.** Hundreds of thousands of names are stored column by column and scanned front to back, with no per-file objects.
- **Matching runs in C with NEON.** Character comparisons use Apple silicon's vector instructions in batches.
- **Each keystroke narrows the last result.** Typing one more character only searches what already matched.
- **Only changes get updated.** FSEvents reports what changed and the index is updated incrementally. After a restart, Caburé catches up from where it left off.

Measured on an Apple M5 with 24 GB of memory, using the command-line tool in this repository. Each query ran 20 times; the table shows the median.

| Index scope | Files | Indexing | Resident memory | `readme` | `wd` (pinyin) | `kind:image` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Default | 850K | 3.0 s | 45 MB | 0.6 ms | 0.3 ms | 3.9 ms |
| Whole disk | 7.5M | 27.2 s | 343 MB | 8.1 ms | 3.4 ms | 3.8 ms |

The default scope leaves out dependency folders, app and package internals, Library and system folders. You can turn each of them on in Settings. A single letter matches the most files and is the slowest case: about 11 ms in the default scope and about 58 ms for the whole disk.

## Search syntax

Ordinary text searches **file names**. To search **inside files**, use `[client]`, `["payment received"]` or `content:"payment received"`. For example, `invoice [client]` requires both a matching filename and matching contents; a filename alone cannot satisfy `[client]`. Text in images is recognized locally with macOS Vision. Enable File Content Search in Settings; the documents switch also controls image OCR. See [content search](./docs/CONTENT_SEARCH.md) for examples and extraction limits.

| Type | Meaning |
| --- | --- |
| `wd`, `wendang` | Pinyin initials or full pinyin, finds 文档 |
| `foo bar` | Contains both foo and bar |
| `foo \| bar` | Contains foo or bar |
| `readme !node_modules` | Contains readme, not inside node_modules |
| `*.png` | Wildcards match the whole name |
| `~/Desktop/ png` | Only under the Desktop |
| `ext:pdf;docx` | By extension |
| `kind:image` | By kind: folder, app, doc, image, video, audio, code, archive |
| `kind:video orientation:portrait` | Match the displayed orientation: portrait, landscape, or square |
| `kind:image ratio:4:3` | Match the exact displayed width-to-height ratio |
| `contains:kind:video orientation:portrait` | Find folders with a portrait video directly inside |
| `file:`, `folder:` | Files only, or folders only |
| `size:>10mb`, `size:1mb..5mb` | By size |
| `dm:today`, `dm:week`, `dm:2026-10-01` | By modification date |
| `regex:^IMG_\d+` | Regular expressions |

You can paste paths straight from a terminal or editor: `file://` URLs, quoted or escaped paths and paths ending in `:line:column` all work. Press ⌘/ in the search field for a syntax reference.

Media filters use the displayed dimensions after applying rotation metadata. Combine them with file names, kinds, extensions, and folder scopes using spaces. For `contains:` queries, the side preview lists the files that match the media filter inside the selected folder.

## Natural language search

Type a phrase and click the wand or press **⇧⌘Return**. Edit the resulting filters directly, or repeat the action to restore the phrase before editing. Typing alone still searches filenames.

| Phrase | Editable filters |
| --- | --- |
| `catálogo do Lightroom` | `ext:lrcat` |
| `imagens pequenas` | `kind:image size:<1mb` |
| `pastas com vídeos verticais` | `contains:kind:video orientation:portrait` |
| `vídeos para reels` | `kind:video ratio:9:16` |
| `vídeos em 4K com menos de 30 segundos` | `kind:video resolution:3840x2160 duration:<30s` |
| `fotos menores que 800 pixels` | `kind:image pixels:<800` |

Resolution accepts either orientation. Pixels measure the longest side. Duration accepts seconds, minutes and hours, including ranges such as `duration:1m..2m`. Size and modification date apply to the returned item. For folders, use media filters to narrow the files inside.

In **Settings → Search → Natural Language Search**, change the small and large thresholds (defaults of 1 MB and 100 MB) or add aliases, one per line. Try `raw = cr2;nef;arw` or `imóveis = /Volumes/Drive/Imoveis`. You can also quote a folder directly in a phrase, as in `vídeos em "/Volumes/Drive/My Files"`. Test the rules with `cabure interpret "imagens pequenas"`.

For unfamiliar phrases, optionally select Ollama or LM Studio and enter an installed offline model ID. Start the corresponding local server. Review the suggested filters before selecting one. The app caches up to 64 suggestions in memory. If the server is unavailable the built-in rules still work.

## Keyboard

These are the defaults. Most can be changed in Settings; text size, Space, the side preview arrows and the tile keys are fixed.

**Search panel**

| Key | Action |
| --- | --- |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>F</kbd> | Open search (the global shortcut) |
| <kbd>Tab</kbd> / <kbd>⇧</kbd><kbd>Tab</kbd> | Move between the search field and the results |
| <kbd>⌘</kbd><kbd>L</kbd> | Back to the search field with the query selected |
| <kbd>Esc</kbd> | Close the preview or the syntax reference; twice quickly hides the panel |
| <kbd>⌘</kbd><kbd>W</kbd> | Hide the panel |
| <kbd>⌘</kbd><kbd>/</kbd> | Syntax reference |
| <kbd>⌘</kbd><kbd>K</kbd> | Actions menu |
| <kbd>⌘</kbd><kbd>E</kbd> | Saved and recent searches |
| <kbd>⌘</kbd><kbd>S</kbd> | Save the current search |
| <kbd>⌘</kbd><kbd>,</kbd> | Settings |
| <kbd>⌘</kbd><kbd>+</kbd> / <kbd>⌘</kbd><kbd>-</kbd> / <kbd>⌘</kbd><kbd>0</kbd> | Larger, smaller or default text size |

**Results**

| Key | Action |
| --- | --- |
| <kbd>↑</kbd> / <kbd>↓</kbd> | Previous or next result (<kbd>⌃</kbd><kbd>P</kbd> / <kbd>⌃</kbd><kbd>N</kbd> too with "Use ⌃N and ⌃P to Navigate Results" on in Settings) |
| <kbd>⇧</kbd><kbd>↑</kbd> / <kbd>⇧</kbd><kbd>↓</kbd> | Extend the selection |
| <kbd>⌘</kbd><kbd>↑</kbd> / <kbd>⌘</kbd><kbd>↓</kbd>, <kbd>Home</kbd> / <kbd>End</kbd> | First or last result |
| <kbd>Page</kbd><kbd>Up</kbd> / <kbd>Page</kbd><kbd>Down</kbd> | Previous or next page |
| <kbd>⌘</kbd><kbd>A</kbd> | Select all results while browsing them |
| <kbd>Return</kbd> | Open |
| <kbd>⌘</kbd><kbd>Return</kbd> | Show in Finder |
| <kbd>⌘</kbd><kbd>C</kbd> / <kbd>⌥</kbd><kbd>⌘</kbd><kbd>C</kbd> | Copy path, copy name |
| <kbd>⌘</kbd><kbd>D</kbd> | Duplicate |
| <kbd>⌃</kbd><kbd>⌘</kbd><kbd>C</kbd> / <kbd>⌃</kbd><kbd>⌘</kbd><kbd>M</kbd> | Copy or move files to… |
| <kbd>⌃</kbd><kbd>⌘</kbd><kbd>T</kbd> | Open in Terminal |
| <kbd>⌘</kbd><kbd>⌫</kbd> | Move to Trash |

**Preview**

| Key | Action |
| --- | --- |
| <kbd>Space</kbd> / <kbd>⌘</kbd><kbd>Y</kbd> | Preview (Space once you are browsing the results, with "Preview with Space" on in Settings) |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>P</kbd> | Side preview |
| <kbd>→</kbd> / <kbd>←</kbd> | Enter or leave a folder's files in the side preview |

**Filters and scripts**

| Key | Action |
| --- | --- |
| <kbd>⌘</kbd><kbd>1</kbd>…<kbd>9</kbd>, <kbd>⌘</kbd><kbd>[</kbd> / <kbd>⌘</kbd><kbd>]</kbd> | Switch kind |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd>…<kbd>9</kbd> | Apply a saved quick filter |
| <kbd>⌥</kbd> + letter / <kbd>⇧</kbd><kbd>⌥</kbd> + letter | Pick a "Search only" / "Search inside" tile in the window layout |
| <kbd>⌃</kbd><kbd>⇧</kbd><kbd>1</kbd>…<kbd>9</kbd> | Run a file script |

**File Stash**

| Key | Action |
| --- | --- |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>S</kbd> | Add the selection to the stash |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>S</kbd> | Show or hide the stash |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>⌫</kbd> | Remove the selected items from the stash |
| <kbd>⌥</kbd><kbd>⇧</kbd><kbd>⌘</kbd><kbd>⌫</kbd> | Clear the stash |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>D</kbd> | Paste the files in the previous app |

You can also drag results into other apps. Select several results with ⇧-click, ⌘-click, ⇧↑ / ⇧↓, or ⌘A while browsing results, then drag them into a Finder folder to move them all at once (hold ⌥ to copy instead). Open, Show in Finder, Copy Path and Move to Trash act on the whole selection.

While a preview is open the keyboard stays on the results, even after you click the preview: the arrows change the file being previewed, and Space, ⌘Y or Esc close it. Tab, ⌘L or typing a letter go back to the search field and close the floating preview; the side preview stays open.


## Build and install

Requires Apple silicon, macOS 14 and Swift 5.10 or later (Xcode 15.3 or newer).

```sh
git clone https://github.com/edgardmello/cabure.git
cd cabure
swift test
scripts/build-app.sh   # builds build/Caburé.app (--release uses the release bundle id)
./build.sh install     # builds, quits, replaces the installed app and reopens it
./build.sh raycast     # installs the matching Raycast extension
./build.sh clean       # removes generated output, preserving Swift caches
scripts/clean.sh --dry-run  # previews cleanup
scripts/clean.sh --full     # also removes Swift caches
scripts/make-icon.sh   # renders Resources/icon-src/cabure-icon.svg into AppIcon.icns (needs librsvg)
```

Local builds use the bundle id `com.edgardmello.local.cabure` and keep their data in `~/Library/Application Support/Cabure Local`; release builds (`scripts/package.sh`) use `com.edgardmello.cabure` and `Cabure`, so both can be installed side by side.

Coming from Oil Find: on first launch Caburé copies the Oil Find settings and `~/Library/Application Support/Oil Find` into its own locations and leaves the originals untouched. `./build.sh install` quits Oil Find and moves `/Applications/Oil Find.app` to the Trash once Caburé has launched. Because the app has a new identity, grant Full Disk Access and Launch at Login again.

Use a stable code-signing identity to keep macOS permissions across rebuilds. List available identities with `security find-identity -v -p codesigning`. Run `scripts/create-signing-cert.sh` once to create the `Cabure Self-Signed` identity, or put the fingerprint of another trusted code-signing certificate on a single line in the git-ignored `.env.cabure-sign-identity` file, or set `CABURE_LOCAL_SIGN_IDENTITY` when running `scripts/build-app.sh`. Installation checks the new app against the installed app's designated requirement before quitting or replacing it, and a mismatch cancels it. Keep the certificate and bundle identifier unchanged to preserve existing permissions. The installer preserves settings and indexes and uses AppKit to quit without requesting Automation permission.

Optional: grant Full Disk Access to also search mail attachments and other apps' data. Caburé works fine without it.

To uninstall, run `scripts/uninstall.sh`.

## Privacy

- File-name search reads names, sizes and modification dates. Content search reads documents and images on your Mac and keeps the results there. AI topic search reads locally saved titles and conversation text from Claude Code, Codex and WorkBuddy, without uploading them.
- The index stays on your Mac in `~/Library/Application Support/Cabure Local/` (`Cabure/` for release builds).
- Search history (searches whose results you opened, revealed, copied or dragged) is kept in the app's preferences on your Mac. Turn it off or clear it under Settings › Saved Filters › Recent Searches.
- Natural language search uses built-in rules by default. When enabled, explicit requests that need a model send the phrase (including any typed path) to Ollama on 127.0.0.1 port 11434 or LM Studio on port 1234. Caburé sends no index or file contents. Use an offline model because the server controls how it processes requests.

## Current limits

- Apple silicon and macOS 14 or later only.
- Network volumes aren't supported.
- AI topic search covers locally saved Claude Code, Claude desktop Code sessions, Codex and WorkBuddy conversations. Regular Claude web chats, WorkBuddy cloud content not saved locally, archived or deleted WorkBuddy sessions, temporary WorkBuddy Quick Asks and WorkBuddy subagent sessions are excluded.

## Project layout

| Folder | Contents |
| --- | --- |
| `Sources/CCabure` | C: batched directory reads, name comparison, search scoring |
| `Sources/CabureCore` | Scanning, indexing, queries, live updates, persistence |
| `Sources/CabureUI` | The AppKit app and Settings |
| `Sources/CabureApp` | The app's entry point |
| `Sources/cabure` | The `cabure` command-line tool, for benchmarks and troubleshooting |
| `Pro/` | Content search inside documents and images |
| `raycast` | The Raycast extension |
| `Resources/icon-src` | The icon source |

See [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md) for the index design and [AGENTS.md](./AGENTS.md) for development conventions.

## Credits and license

Caburé started as a fork of [Oil Find](https://github.com/oil-oil/oil-find) by Lin Zhihuang and is now developed independently. Thanks to the original project for the indexing engine and the app it grew from.

The code is licensed under [MIT](./LICENSE); the original copyright notice is kept there.
