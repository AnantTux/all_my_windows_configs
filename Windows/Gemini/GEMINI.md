# E-Book Collection Guidelines & Readest Synchronization Rules

## 1. Readest Synchronization & Cache Invalidation Protocol

Whenever modifying, updating covers, re-indexing tables of contents (TOC), organizing, or syncing books with Readest:
1. **Never Ask for Permission to Sync**:
   - Resyncing and restarting Readest is routine maintenance requested by the user. Execute synchronization and app restart automatically without prompting the user.

2. **Sync Scope: Modified-Only by Default (Explicit Full Library Rebuild Only)**:
   - **Default Behavior (Targeted Fast-Patch for Modified Books)**:
     * When modifying, adding, or fixing individual books or covers, **NEVER run a full library sync** (`sync_readest.py --all --thumbs` or scanning all 590+ books).
     * Instead, ALWAYS execute the **Targeted Single-Book Fast Patch (< 2 Seconds)**. Only sync the specific book being modified.
   - **Explicit Full Library Rebuild Only**:
     * Run `python "C:\Users\kaura\Downloads\E-Book Collection\__Scripts__\sync_readest.py" --all --thumbs` **ONLY if the user explicitly requests a whole-library rebuild/resync** (e.g. "resync entire library", "rebuild all thumbnails", "clean entire library").
   - **Single Restart Guarantee (Zero Repetitive Open/Close Cycling)**:
     * Terminate `Readest.exe` and child WebView2 processes **exactly ONCE** immediately prior to atomic file deployment.
     * Deploy physical files, roaming assets, thumbnail cache, and `library.json` in < 1 second.
     * Relaunch `Readest.exe` **exactly ONCE** as an independent desktop process (via Windows Task Scheduler `schtasks /run /tn Readest_Runner` or detached launcher).
     * NEVER repeatedly open and close Readest during command executions or status verifications.
   - **Zero Lingering Background Tasks (Strict Ban on Daemon Spinners)**:
     * NEVER run Readest as a background daemon task (`IsDaemon: true`) in the AI chat UI. Long-running GUI apps must run natively on the desktop, not as hanging agent tasks.
     * Spawning commands must exit synchronously in < 1 second, leaving **0 background tasks running** in the assistant interface.
   - **The Atomic Fast-Patch Engine (< 2 Seconds Downtime) Protocol**:
     1. **Offline In-Memory Pre-Staging**: Standardize EPUBs on disk, prepare artwork, extract word counts, and calculate pages (`totalPages = max(1, round(wordCount / 215))`).
     2. **JSON Format Precaution**: `library.json` is a JSON Array `[ {...}, {...} ]` of book dictionaries, NOT an object. Load it with `json.load(f)`.
     3. **Preserve User Progress**: Always preserve `progress: [currentPage, totalPages]` if `currentPage > 1`.
     4. **Process Termination First (Selective `psutil` Filter)**: Terminate `Readest.exe` and ONLY `msedgewebview2.exe` child processes whose command line (`--user-data-dir`) points to Readest's `com.bilingify.readest\EBWebView` immediately before modifying `library.json` (never blanket-kill `msedgewebview2.exe`, which shuts down Teams, Outlook, Beetroot, and Windows Widgets; Readest writes in-memory state to disk on exit and will overwrite external changes if killed late).
     5. **Atomic Asset Deployment & `fast_content_hash`**:
        - Copy `.epub` into `%APPDATA%\com.bilingify.readest\Readest\Books\<hash>\` (detect changes via `mtime + size + fast_content_hash`, not size alone; remove any stray alternate `.epub` and update `Readest\Books\library.json` + mirror `Readest\library.json` atomically).
        - Merge `{"title": title, "author": author, "hash": hash, "group": groupName}` into `config.json` **without overwriting** existing Readest state (`progress`, `location`, `xpointer`, `booknotes`, `viewSettings`, `schemaVersion`).
        - Delete stale `nav.json` so sidebar table of contents drawer re-indexes immediately.
        - Write `cover.png` in roaming directory.
        - Save 512px height Lanczos thumbnails in `%LOCALAPPDATA%\com.bilingify.readest\cover-thumbnails\v1\` as `<hash>.jpg`, `<hash>-legacy.jpg`, and `<hash>-<coverHash>.jpg` (`quality=95`, purging stale `<hash>-*.jpg` variants).
     6. **Atomic Database Commit**: Write the updated array back to `library.json` (`Books\library.json` and `Readest\library.json`) with `.bak` safety backup. For cloud progress resets, use bounded timestamp bumps (`+300,000 ms` / +5 min default via [`reset_group_progress.py`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/reset_group_progress.py), capped at `<= 24h`)—never multi-month `+10,000,000,000 ms` locks.
     7. **Complete Cache Purge**: Remove WebView2 directories `Cache`, `Code Cache`, `GPUCache`, `DawnGraphiteCache`, `DawnWebGPUCache` in `%LOCALAPPDATA%\com.bilingify.readest\EBWebView\Default\`, and remove `EBWebView\lockfile`.
     8. **Detached Desktop Relaunch**: Trigger Windows Task Scheduler `schtasks /run /tn Readest_Runner`. Exits in < 1 second, leaving 0 background tasks.
   - **Every synchronization (whether targeted fast patch or explicit full rebuild) must automatically**:
     1. **Process Termination First**: Stop any running `Readest.exe` and Readest-scoped `msedgewebview2.exe` (`EBWebView` `--user-data-dir` match) BEFORE modifying `library.json` or any files (Readest flushes in-memory cache to disk on shutdown and will overwrite file changes if terminated after editing).
     2. Update the `.epub` in `%APPDATA%\com.bilingify.readest\Readest\Books\<hash>\`.
     3. Remove stale `nav.json` files so new `toc.ncx` / `nav.xhtml` structures immediately render in the sidebar.
     4. Update `cover.png` in the book folder.
     5. **Critical Cache Invalidation**: Overwrite/flush all cached thumbnail images (`<hash>.jpg`, `<hash>-legacy.jpg`, and variant filenames) in `%LOCALAPPDATA%\com.bilingify.readest\cover-thumbnails\v1\` with the new cover artwork resized to matching dimensions (512px height via Lanczos).
     6. **Full Cache Purge**: Clear WebView2 disk & GPU caches completely in `%LOCALAPPDATA%\com.bilingify.readest\EBWebView\Default\`:
        - `Cache`
        - `Code Cache`
        - `GPUCache`
        - `DawnGraphiteCache`
        - `DawnWebGPUCache`
     7. Release/delete `%LOCALAPPDATA%\com.bilingify.readest\EBWebView\lockfile` if present.
     8. Relaunch `Readest.exe` (`C:\Program Files\Readest\Readest.exe`) with working directory set to `C:\Program Files\Readest` to prevent error `0xc0000142`.
     9. **Preserve User Data**: Strictly preserve all user reading progress (`progress: [current, total]`), bookmarks, and finished statuses in `library.json`. Never reset `current` if `> 1`.
     10. **Ghost Duplicate Purge**: Ensure `library.json` has zero ghost duplicates (entries missing `filePath` or pointing to nonexistent roaming directories). Before removing any legacy entries, merge any furthest reading progress into the active physical file entry.

---

## 2. Readest Book Registration & Full Metadata Schema Protocol

Readest's UI details modal reads book information from TWO synchronized layers:
1. The nested `metadata` dictionary (`b["metadata"]`) inside `%APPDATA%\com.bilingify.readest\Readest\Books\library.json` (`localBooksDir`).
2. The internal Dublin Core metadata (`<dc:description>`, `<dc:publisher>`, `<dc:date>`, `<dc:subject>`) inside the physical roaming EPUB (`%APPDATA%\com.bilingify.readest\Readest\Books\<hash>\<filename>.epub`).

Placing fields only at root `b[...]` OR writing to the wrong directory (e.g. `Readest\library.json` instead of `Readest\Books\library.json`) causes Readest to display "No description available" and "Unknown" for Publisher, Published, Identifier, Subjects, and Series.

### Critical Database Path Standard (Dual-Commit Protocol):
- Readest's actual live database is:
  `%APPDATA%\com.bilingify.readest\Readest\Books\library.json`
- Always commit updates to **BOTH** locations simultaneously to guarantee 100% synchronization:
  * `C:\Users\kaura\AppData\Roaming\com.bilingify.readest\Readest\Books\library.json`
  * `C:\Users\kaura\AppData\Roaming\com.bilingify.readest\Readest\library.json`

### Physical Roaming EPUB & Dublin Core Standard:
- Every physical `.epub` file (both in `C:\Users\kaura\Downloads\E-Book Collection` and in `%APPDATA%\com.bilingify.readest\Readest\Books\<hash>\<filename>.epub`) MUST contain internal `<dc:description>`, `<dc:publisher>`, `<dc:date>`, and `<dc:subject>` tags in its OPF package file.
- **Zero Stray Alternate Filenames**: In each roaming `<hash>\` directory, ensure ONLY ONE `.epub` file exists, matching the exact filename from `filePath`. Delete any stray `book.epub` or temporary copies.
- **Timestamp Immunity**: When copying updated EPUBs to roaming, never rely solely on file modified time (`mtime`); compare file size (`os.path.getsize`) to detect internal OPF changes immediately.

Whenever books are added or organized:
1. **Mandatory Full Metadata Schema in `library.json`**:
   - Generate a stable unique 32-character hex hash (`uuid4().hex` or MD5 of title/file path).
   - Compute word count and calculate pages (`totalPages = max(1, round(wordCount / 215))`).
   - Populate BOTH root keys and nested `b["metadata"]` fields completely:
     ```json
     {
       "hash": "<32_char_hex>",
       "title": "01 - Book Title",
       "author": "Author Name",
       "groupName": "Author/Series Name",
       "groupId": "<7_char_md5_of_groupName>",
       "filePath": "C:\\path\\to\\01 - Book Title.epub",
       "format": "EPUB",
       "primaryLanguage": "en",
       "progress": [1, totalPages],
       "tags": ["Author Name", "Series Name", "Genre 1", "Genre 2", "Publisher"],
       "description": "Full synopsis...",
       "publisher": "Official Publisher",
       "published": "YYYY-MM-DD",
       "metadata": {
         "title": "01 - Book Title",
         "author": "Author Name",
         "wordCount": wc,
         "language": "en",
         "description": "Full synopsis...",
         "publisher": "Official Publisher",
         "published": "YYYY-MM-DD",
         "identifier": "978xxxxxxxxxx",
         "isbn": "978xxxxxxxxxx",
         "series": "Series Name",
         "seriesIndex": 1,
         "subject": ["Genre 1", "Genre 2", "Official Category"]
       }
     }
     ```
   - For standalone novels (not part of any series), set `series: null` and `seriesIndex: null`.

2. **Strict Tag & Metadata Isolation (Zero Tag Contamination)**:
   - NEVER inject shared default tags (e.g. `Stephen King`, `Horror`, `Coming of Age`, or `Standalone Novels`) into non-King books or across different series/authors.
   - All tags, subjects, and blurbs must be verified against official publisher / Goodreads metadata for that exact book.


3. **Novellas, Side Stories & Companion Fiction Shelf Isolation (`LIB-01` / Windows Path Hygiene)**:
   - For all series novellas, companion fiction, short story collections, and decimal bridging entries (`01.5`, `02.5`, etc.):
     * **On-Disk Path**: `[Author Name] / [Series Name] / Novellas and Side Stories / [Book Title].epub` *(existing `Novellas & Side Stories` shelves remain intact; prefer `and` over `&` and concise filenames on newly created folders to keep total path well below Windows `MAX_PATH` 260 characters)*.
     * **Readest Grouping**: Populate both root `groupName` and `groupId` cleanly (`"[Author Name]/[Series Name]/Novellas & Side Stories"` to match existing shelves, or `"Novellas and Side Stories"` for new folders), and set canonical numeric `seriesIndex` (`1.5`, `2.5`) inside EPUB metadata so reading order stays deterministic without ambiguous dual encoding.

3. **Create Roaming Book Directory**:
   - Folder: `%APPDATA%\com.bilingify.readest\Readest\Books\<hash>\`
   - Copy `.epub` into folder (remove any stray alternate `.epub` filenames).
   - Merge `{"title": title, "author": author, "hash": hash, "group": groupName}` into `config.json` while preserving existing Readest state (`location`, `xpointer`, `progress`, `booknotes`, `viewSettings`).
   - Extract and save `cover.png`.

4. **Generate Shelf Thumbnails**:
   - Save `<hash>.jpg`, `<hash>-legacy.jpg`, and `<hash>-<coverHash>.jpg` in `%LOCALAPPDATA%\com.bilingify.readest\cover-thumbnails\v1\` resized to 512px height via Lanczos (`wc/215` page count is fallback-only when Readest progress is unset/<= 1).

---

## 3. EPUB Technical Standards, Aspect Ratio & Interior Cleansing

1. **Digital Full HD Covers (`COV-1` / Tier A & Tier B Precedence)**:
   - **NO Paperback Scans**: Strictly ban mass-market vintage paperback scans with barcode boxes, printed prices, yellowed margins, creases, scan halftone, or "Book One of..." header banners.
   - **Tier A (Official Digital Retail Masters Only)**: Official publisher eBook retail editions (Tor.com digital covers for Wheel of Time, HarperVoyager digital masters for Isaac Asimov, Scribner digital retail for Stephen King, etc.). Minimum `1400x2100` (sRGB, zero CMYK/alpha, crisp ~2:3 aspect ratio) with uniform series trade dress.
   - **Tier B Exception (Custom Parameterized Trade Dress)**: Custom LOTM / fanfiction / Guardbro custom covers are strictly Tier B fallback permitted ONLY when no official retail HD cover exists, anchored to authentic retail edition lineage (`PRO-LOTM` / `PRO-FANFIC`). Zero unapproved AI art elsewhere.

2. **Aspect Ratio Lock (`xMidYMid meet`)**:
   - In all SVG / XHTML cover wrappers, replace `preserveAspectRatio="none"` (and single-quote variant) with `preserveAspectRatio="xMidYMid meet"`.
   - Never allow `preserveAspectRatio="none"`; it causes covers to stretch into wide rectangles when reading column width is adjusted.

3. **Duplicate / Obsolete Opening Cover Page Pruning**:
   - Inspect opening 1–3 XHTML documents listed in the EPUB `<spine>` (e.g. `text/part0000.html`, `index_split_000.html`).
   - If an opening page consists solely of an old, duplicate, or low-resolution cover image, prune its `<itemref>` from `<spine>` so the book opens cleanly to genuine reading material.
   - **Strict Data Loss Prevention & `GOV-04` Precedence**: NEVER delete or prune authentic maps, world charts, frontispieces, character lists, or author notes.
   - **Official Light Novels Exemption (`GOV-04`)**: Official digital light novels (Yen Press, J-Novel Club, Seven Seas) feature full-color pin-up foldouts and character sheets; NEVER touch, recompress, upscale, or strip frontmatter/artwork on `GOV-04` immune books (`GOV-04` strictly overrides `ILL-1` and `VIS-04`).

4. **High-Definition Interior Maps & Illustrations (`POLICY ILL-1`)**:
   - Inspect non-immune internal maps and illustrations (`22_illustration_hd_standardizer.py` Step 1 read-only audit -> `ILLUSTRATION_AUDIT.csv`). Never leave blurry low-res maps (< 800px) on eligible non-immune books.
   - **NEVER use Lanczos resampling to upscale blurry artwork**; prioritize official publisher retail HD masters first. When no HD source exists on eligible non-immune books, apply denoised Real-ESRGAN (`realesrgan-ncnn-vulkan`, `realesrgan-x4plus-anime` / `-x4plus`) + optional `0.3` unsharp mask strictly gated by `>= 1.5x` Laplacian sharpness variance gain and color delta `< 18.0`, with `<book>_originals/` backup and automatic rollback. Always honor `GOV-04` artwork immunity first.

5. **Backmatter Ad & Teaser Chapter Purging (`POLICY MAT-1` / "The Dead Weight Cleanse")**:
   - Inspect backmatter XHTML documents in the EPUB `<spine>` and `<ncx>` / `<nav>`.
   - Strip affiliate/retail tracking links (`amazon.com`, `amzn.to`, store badges) and prune `<itemref>` + manifest/TOC (renumbering `toc.ncx` `playOrder` sequentially `1..N`):
     - Unrelated book teaser previews (e.g. `teaser001.xhtml`, `preview.xhtml`).
     - Publisher newsletter sign-up cards (`newsletter.xhtml`, `orbitnewsletter.xhtml`, `newsletterSignup.html`).
     - Commercial promo ad-cards (`adcard.xhtml`, `ad-card.xhtml`, `GlobalBackad.html`).
     - Corporate "about the publisher" flyers (`aboutpublisherpage.html`, `aboutthepublisher.xhtml`).
   - **Retail Story & Bio Preservation (`MAT-1` / `GOV-03`)**: NEVER prune authentic author bios ("About the Author"), bibliography ("Also by"), acknowledgments, afterwords, postscripts, glossaries, appendices, dramatis personae, or in-universe story interludes (e.g. *Death's End* excerpts from "A Past Outside of Time" or *Dune* appendices).

6. **Native EPUB3 Pop-up Footnote Enhancement (`epub:type="noteref"` + `doc-backlink`)**:
   - For all books containing footnotes or endnotes:
     - Inject `xmlns:epub="http://www.idpf.org/2007/ops"` on root `<html ...>` tags if not present.
     - Add `epub:type="noteref"` to footnote anchor links (`<a ... href="...#fn...">`) and preserve/add `role="doc-backlink"` on return links so readers without pop-ups keep working backlinks.
     - Add `epub:type="footnote"` to note container paragraphs/asides (`<aside epub:type="footnote" id="...">` or `<p epub:type="footnote" id="...">`).
   - Guarantees that Readest (and Foliate) renders seamless in-place pop-up modals instead of jarring page jumps.

7. **Lossless-First Asset Diet (`VIS-04`) for Heavyweight Non-Immune Epics**:
   - **Precedence**: Always check **Layer 0 `GOV-04`** artwork immunity FIRST (`IMMUNE_SKIPPED`) and stamp OPF idempotency (`<meta name="vis04-asset-diet" .../>`) so no book is reprocessed twice:
     - PNGs: Recompress using truly lossless `PNG(optimize=True)`.
     - JPEGs: Default to lossless Huffman-table / strip-APPn optimization (never blind lossy `85Q` re-encoding). Opt-in lossy recompression (`--allow-lossy`) is permitted ONLY when estimated source JPEG quality is `>= 91`, and always skips if bytes do not shrink.
     - Back up untouched originals into `<book>_originals/` with changelog.

8. **Canon Completeness & Decimals/Novellas Integrity**:
   - Preserve chronological and canon reading order across series with exact decimal-point numbering for bridging novellas (e.g., `06.5 - Secret History`, `02.5 - Edgedancer`, `03.5 - Dawnshard`).
   - Track canon series completeness against official author bibliographies.

9. **XML Namespace, `lxml` & W3C EPUBCheck Integrity (`STR-01`)**:
   - Parse and serialize OPF/XHTML/NCX with **`lxml.etree`** (preserving declared XML prefixes cleanly; never `xml.etree.ElementTree`, which corrupts prefixes to `ns0:` or fails on `&nbsp;`).
   - When upgrading to EPUB 3.0, convert legacy EPUB 2 `opf:role` / `opf:file-as` attributes into valid EPUB 3 `<meta refines="#..." property="role|file-as">...</meta>` elements instead of dropping author roles/sort names; keep `xmlns:opf="http://www.idpf.org/2007/opf"` strictly when remaining EPUB 2.0 and an `opf:` prefix is used.
   - Validate externally with W3C EPUBCheck 5.4.0 (`21_epubcheck_validator.py`) alongside internal hygiene checks; `mimetype` (`application/epub+zip`) must ALWAYS be the first ZIP entry uncompressed (`ZIP_STORED`), all others `ZIP_DEFLATED`, and `zipfile.ZipFile.testzip() == None`.

10. **Dark Mode "White Box" CSS Hygiene & Element Shielding**:
    - Audit CSS stylesheets (`style.css`, `<style>` blocks, and inline `style="..."` attributes).
    - Neutralize hardcoded white backgrounds (`background-color: #fff` / `#ffffff` / `white`) and hardcoded black text (`color: #000` / `#000000` / `black`) on body, html, div, p, span, and container elements to `transparent` / `inherit`.
    - **Mandatory Shields**: Strictly skip/shield `cover.xhtml` (`#000000` canvas), `titlepage` wrappers, `<pre>` / `<code>` blocks, callout containers, and `@font-face` rules so Dark Mode fixes never break covers, code blocks, or intentional box styling.

11. **Profile-Gated Paragraph-Aware Typographical Polish (`TXT-02`)**:
    - Gated by profile (`PRO-FANFIC` / `PRO-WEBNOVEL` enabled; disabled on clean commercial retail unless opted in):
      - Process at paragraph/block level (never isolated text nodes) so quotes spanning `<i>`, `<em>`, and `<span>` tags pair accurately.
      - Handle leading contractions (`’em`, `’tis`, `’90s`), Unicode NFC normalization, double hyphens (`--` → `—`), and `...` → `…`.
      - Skip documents that already contain typographical curly quotes, and NEVER alter HTML tags, attributes, `<pre>`, `<code>`, or URLs.

12. **Internal Cover Embedding, Reading Spine Guarantee & Fast-Patch Protocol (`COV-2`)**:
    - **Physical Internal Cover Guarantee (`COV-1`)**:
      - Every EPUB MUST physically bundle its primary retail cover at canonical `images/cover.jpg` (or `.jpeg`/`.png`) declared in OPF `<manifest>` (`id="cover-image"`, `properties="cover-image"`) and `<metadata>` (`<meta name="cover" content="cover-image"/>`), sRGB without alpha/CMYK.
    - **Dedicated Reading Spine Cover Opening Page (`cover.xhtml`)**:
      - Every EPUB MUST have an opening cover XHTML page declared as the **very first item in `<spine>`** (`<itemref idref="cover-page" linear="yes"/>` at index 0), with `properties="svg"` on EPUB 3 `<manifest>` items containing inline `<svg>`.
      - Page wrapper uses `<svg ... viewBox="0 0 1400 2100" preserveAspectRatio="xMidYMid meet">` on shielded `#000000` background.
    - **Comparative Cover Placeholder & Quality Gate (`COV-2` — Replacing Naive 80% White Check)**:
      - Reject HarperCollins-style plain text placeholders (`9780007322602.png`) and downgraded replacements using **comparative multi-metric scoring**: resolution, Shannon entropy, edge sharpness (Laplacian variance), perceptual dHash distance, white-pixel ratio, and aspect ratio, comparing candidate vs existing cover so minimalist/bright retail covers (e.g., Penguin Classics) are NEVER false-rejected.
    - **Targeted Single-Book Fast Patch (< 2 Seconds) Protocol**:
      - **Strict Full-Sync Prohibition**: NEVER run a full library sync (`sync_readest.py --all --thumbs` or scanning all 590+ books) unless the user explicitly asks for a whole-library rebuild.
      - **Phase 1 — Offline Pre-Staging**:
        * Rebuild the EPUB archive with the new Full HD cover and verify with `zipfile.ZipFile.testzip() == None`.
        * Prepare `cover.png` and 512px height Lanczos thumbnail (`<hash>.jpg`, `<hash>-legacy.jpg`, `<hash>-<content_md5>.jpg`).
        * Prepare `library.json` updates in memory (new `coverHash`, `coverUpdatedAt`, `updatedAt`), strictly preserving user reading progress (`progress: [current, total]`).
      - **Phase 2 — Atomic Single-Restart Deployment (< 1 Second)**:
        * Terminate `Readest.exe` and child WebView2 processes **exactly once**.
        * Deploy physical EPUB and covers to collection.
        * Deploy EPUB and `cover.png` to `%APPDATA%\com.bilingify.readest\Readest\Books\<hash>\` and delete stale `nav.json`.
        * Overwrite all thumbnail variants in `%LOCALAPPDATA%\com.bilingify.readest\cover-thumbnails\v1\`.
        * Save updated `library.json`.
        * Clear WebView2 disk & GPU caches and release `lockfile`.
        * Relaunch `Readest.exe` **exactly once** detached via Task Scheduler (`schtasks /run /tn Readest_Runner`).
      - **Zero Repetitive Restart & Zero Lingering Tasks Guarantee**:
        * Never launch and kill Readest in a loop during tool or verification steps.
        * Never leave background daemon tasks running in the chat UI (`IsDaemon: true` banned for desktop apps).
        * Total reader downtime must remain strictly under 2 seconds, leaving 0 active background tasks.



13. **Universal E-Reader Series Metadata (`calibre:series` & EPUB 3 Collections)**:
    - In EPUB OPF files (`content.opf`), embed cross-platform hardware series tags in `<metadata>` for all books belonging to a series:
      ```xml
      <meta name="calibre:series" content="Series Name"/>
      <meta name="calibre:series_index" content="1"/>
      ```
    - For EPUB 3 files, additionally declare IDPF collection metadata:
      ```xml
      <meta property="belongs-to-collection" id="calibre-series">Series Name</meta>
      <meta refines="#calibre-series" property="collection-type">series</meta>
      <meta refines="#calibre-series" property="group-position">1</meta>
      ```
    - Guarantees that Kobo, Kindle, Onyx Boox, Apple Books, and Calibre natively group and sequence volumes without relying on external databases. For standalone novels, ensure series tags are omitted.

14. **Font Override Freedom & Aesthetic Typography Protection**:
    - Preserve all publisher custom `@font-face` declarations, embedded font files (`.otf`/`.ttf`), ornate drop caps, runic glyphs, and decorative heading styles.
    - Neutralize rigid `!important` locks on `font-family`, `font-size`, and `line-height` across CSS stylesheets, `<style>` tags, and inline style attributes, and optionally normalize fixed `px` font sizes (`--normalize-px`) to `em`/`%` while preserving media/layout px values.
    - Guarantees that the book opens in the publisher's authentic aesthetic font by default, while allowing reading apps (Readest, Foliate, Kobo) to smoothly resize text or apply user font preferences (Bookerly, OpenDyslexic, Literata) on command.

15. **EPUB 3 & EPUB 2 Landmarks Navigation (`<nav epub:type="landmarks">` & OPF `<guide>`)**:
    - Every EPUB OPF must declare a clean `<guide>` block defining `cover`, `toc`, and `type="text"` ("Begin Reading"):
      ```xml
      <guide>
        <reference type="cover" title="Cover" href="cover.xhtml"/>
        <reference type="toc" title="Table of Contents" href="toc.ncx"/>
        <reference type="text" title="Begin Reading" href="chapter01.xhtml"/>
      </guide>
      ```
    - For EPUB 3 files, inject a matching `<nav epub:type="landmarks" hidden="">` in `nav.xhtml` declaring `bodymatter`, `cover`, and `toc` (plus sequential `playOrder="1..N"` in `toc.ncx`).
    - Enables e-readers to surface a 1-tap "Start Reading" action that skips directly past frontmatter legalese straight to Chapter 1.

16. **Physical Dead-Weight Cleanse & Orphaned Artifact Scrubbing (`POLICY MAT-1`)**:
    - **Commercial Marketing & Affiliate Link Elimination**:
      - Unwrap store/tracking affiliate links (`amazon.com`, `amzn.to`, store badges) while preserving clean plain text.
      - Purge teaser preview chapters of unrelated books (`teaser001.xhtml`, `preview.xhtml`, `excerpt.html`).
      - Purge publisher newsletter sign-up cards (`orbitnewsletter.xhtml`, `newsletterSignup.xhtml`).
      - Purge commercial promo ad-cards (`adcard.xhtml`, `GlobalBackad.html`) and corporate flyers.
    - **Physical File & Manifest Deletion**:
      - When an unreferenced opening wrapper (like duplicate covers or distorted glitch pages) or commercial promo card is pruned, physically remove its `<item>` entry from `<manifest>`, `<spine>`, `<guide>`, `nav.xhtml`, and `toc.ncx` (renumbering `playOrder="1..N"`), and omit the file from the repacked ZIP archive.
      - Safely delete orphaned marketing images only when 100% unreferenced in all remaining chapters, CSS, and font/SVG refs.
    - **Strict Story & Retail Bio Preservation (`GOV-03` / `MAT-1`)**:
      - NEVER delete authentic author bios ("About the Author"), bibliographies ("Also by"), author afterwords, acknowledgments, postscripts, glossaries, appendices, dramatis personae, author notes, or in-universe story interludes.
      - NEVER delete copyright, colophon, title, or dedication pages.
      - NEVER delete maps, world charts, interior illustrations, character guides, or light novel color pin-ups.
      - If an image is referenced anywhere in remaining story chapters (even as a minor chapter divider or ornament), it MUST BE KEPT.

    - **Strict Preservation of Light Novels & Fanfiction Artwork (`GOV-04` Precedence Over `ILL-1` & `VIS-04`)**:
      - `GOV-04` unconditionally overrides `VIS-03` (`POLICY ILL-1`) and `VIS-04` (Asset Diet).
      - NEVER touch, modify, alter, rename, delete, recompress, upscale, or reorganize any illustrations, pin-ups, character sheets, or art plates belonging to `GOV-04`-protected titles or `PRO-LN`/`PRO-FANFIC` profiles, including:
        * *Legend of the Galactic Heroes* (Yoshiki Tanaka)
        * *Re:Zero* (Tappei Nagatsuki)
        * *Ascendance of a Bookworm* (Miya Kazuki)
        * *Omniscient Reader's Viewpoint* (singNsong)
        * All Fanfictions (e.g. Harry Potter fanfics, Guardbro, etc.)
        * ANY other Light Novel series or companion artwork in `C:\Users\kaura\Downloads\E-Book Collection\__Illustration__` and across the library.


---

17. **Windows File Explorer Thumbnail Shell Compatibility & Dual-Platform Cover Standards (`readest_thumbnail.dll`)**:
    - **Root Cause Prevention**:
      - Windows File Explorer uses `readest_thumbnail.dll` to render EPUB thumbnails directly in folder windows.
      - Unlike Readest's UI (which reads shelf thumbnails from `%LOCALAPPDATA%\com.bilingify.readest\cover-thumbnails\v1\`), Explorer extracts the thumbnail dynamically from the physical `.epub` file using string-matching heuristics on `content.opf`.
      - When an EPUB's cover image has an arbitrary filename (e.g. `9780765365286.jpg`), or reversed XML attributes, `readest_thumbnail.dll` fails to recognize the declared cover and falls back to:
        1. Searching for any internal file containing `cover` or `front` in its filename (e.g. `images/front.jpg` stone title plate).
        2. Falling back to the largest byte-size image in the entire archive (e.g. picking high-res internal maps, author portraits, or character art instead of the cover).
    - **Mandatory Dual-Platform Packaging Standard**:
      - Whenever bundling, updating, or repairing an EPUB cover:
        1. **Canonical Filename**: The primary cover image file inside the EPUB archive MUST be stored as `images/cover.jpg` (or `cover.jpg` / `cover.jpeg` / `cover.png`).
        2. **Canonical Manifest Item**: OPF `<manifest>` MUST declare:
           `<item id="cover-image" href="images/cover.jpg" media-type="image/jpeg" properties="cover-image"/>`
        3. **Canonical Metadata Declaration**: OPF `<metadata>` MUST declare:
           `<meta name="cover" content="cover-image"/>`
        4. **Reading Spine Alignment**: The opening `cover.xhtml` at index 0 of `<spine>` MUST reference this identical `images/cover.jpg`.
    - **Result Guarantee**:
      - Guarantees 100% synchronization: Windows File Explorer thumbnails, Readest shelf cards, and the first page of the reading view always render the exact same official Full HD cover master, with zero fallback to maps or illustrations.

---

18. **Chapter Boundary Cleanse & Reflow Viewport Spillover Prevention (`POLICY BLANK-1`)**:
    - **Trailing Blank Artifact Purge**:
      - Automatically prune trailing empty paragraphs (`<p\b[^>]*>[\s\xa0]*(?:&nbsp;[\s\xa0]*|<br\s*/?>[\s\xa0]*)*</p>`) and trailing `<br/>` tags right before `(?:</(?:div|section)>\s*)*</body>` at the tails of chapter documents.
      - Eliminates phantom blank pages generated by reflow engines (Google Play Books, Apple Books, Readest) when trailing container margins overflow onto a new viewport.
    - **Responsive Tail Illustration Shielding**:
      - For full-page illustrations or stacked plates at chapter/document ends (such as the Jerry Uelsmann plates in *'Salem's Lot*), wrap them in responsive CSS `.ill-wrap` and `.ill-full` (`max-width: 95%; max-height: 90vh; height: auto; width: auto;`) to prevent container margins from pushing onto phantom blank pages in reflow e-readers.

---

19. **Typographical Quotes, Contraction Inversion & Spacing Boundary Hygiene (`POLICY TXT-06`)**:
    - **Inverted Contraction Apostrophes**:
      - Convert backwards opening single curly quotes on leading contractions (`‘em`, `‘cause`, `‘til`, `‘bout`, `‘round`, `‘90s`, `‘80s`, etc.) to proper closing apostrophes (`’em`, `’cause`, `’til`, `’90s`).
    - **Inline Tag Spacing Boundary Hygiene**:
      - Trapped whitespace inside `<i>`, `<em>`, `<b>`, `<strong>` tags (`<i>word </i>next`) MUST be shifted outside the tag (`<i>word</i> next`), preserving word boundaries and single spaces so words are never joined together (`thecar`).
    - **Prose Em-Dash Conversion**:
      - Convert raw typewriter double-hyphens (`--`) in story text nodes to true typographical em-dashes (`—`), while strictly shielding HTML attributes, BEM `--modifier` CSS classes, and catalog numbers.

---

20. **Reader Font Switching Freedom & Stylesheet Neutralization (`POLICY TXT-07`)**:
    - **Proprietary Font Override Neutralization**:
      - In CSS stylesheets and `<style>` blocks, neutralize proprietary desktop font locks (`font-family: "Garamond"`, `font-family: "Times New Roman"`, etc.) on body/html/paragraph/div classes by setting `font-family: inherit;`.
    - **Mandatory Shields**:
      - Strictly preserve `@font-face` definitions, monospace code blocks (`pre`, `code`, `kbd`, `samp`), and cover styling so user font selections in Readest (Bookerly, Literata, Atkinson Hyperlegible, OpenDyslexic) render cleanly without publisher overrides.

---

21. **Windows Explorer Thumbnail Provider Registration (`POLICY THUMB-01`)**:
    - **COM Shell Extension Requirement**:
      - Windows File Explorer renders `.epub`, `.mobi`, `.azw3`, `.azw`, and `.fb2` book cover thumbnails via Readest's 64-bit shell extension `readest_thumbnail.dll` (`CLSID: {A1B2C3D4-E5F6-7890-ABCD-EF1234567890}`).
    - **Empty ShellEx Value Failure Mode**:
      - If Windows updates or external software clears the default value under `ShellEx\{e357fccd-a995-4576-b01f-234630154e96}`, Explorer fails to find the thumbnail provider and falls back to generic open-book square icons (while previously cached books falsely appear to still work).
    - **Automated Self-Healing Registration**:
      - Ensure `HKCU\Software\Classes\<ext>\ShellEx\{e357fccd-a995-4576-b01f-234630154e96}` is set to `{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}` across `.epub`, `.mobi`, `.azw3`, `.azw`, and `.fb2`.
      - Broadcast `SHCNE_ASSOCCHANGED` (`0x08000000`) so File Explorer refreshes its shell image factories without requiring system reboot.

---

## 4. Git Version Control & Automated Catalog Tracking Protocol

Whenever an AI agent modifies, adds, reorganizes, audits, or standardizes books, scripts, or guidelines in `C:\Users\kaura\Downloads\E-Book Collection`:

1. **Mandatory Catalog Update (`library_catalog.json`)**:
   - Immediately after completing any changes to EPUB files, metadata, or scripts, the AI agent MUST automatically regenerate the master catalog manifest:
     ```bash
     python "C:\Users\kaura\Downloads\E-Book Collection\__Scripts__\12_generate_catalog.py"
     ```
   - This keeps `library_catalog.json` strictly in sync with all physical books, recording titles, authors, series, volume indices, word counts, profiles (`PRO-*`), `gov04_immune`, `identifier`, `cleaner_policies`, and landmarks status.

2. **Automated Git Tracking & Commit Protocol**:
   - The AI agent must automatically review diffs, stage changes, and commit them to Git:
     ```bash
     cd "C:\Users\kaura\Downloads\E-Book Collection"
     git add .
     git commit -m "Descriptive summary (e.g. Add [Author/Book], update metadata/catalog)"
     ```
   - The `.gitignore` file automatically excludes binary `*.epub` and `*.zip` files, keeping the `.git` database ultra-lightweight (~170 KB) while ensuring 100% of the code, archivist rules, and library manifest are permanently version-controlled.
   - Running `git diff library_catalog.json` allows the user and future AI agents to view clean, granular text diffs of every book added, retitled, or re-indexed.

3. **Pre-Modification Snapshot Requirement**:
   - Before executing library-wide batch modifications, the AI agent MUST archive a quick snapshot backup (e.g. `backup_*.zip`) to guarantee absolute data protection.


---

## 19. AI Playground Intake & Standardization Protocol (Mandatory Agent Rule)

Whenever the user places new books into `__AI_Playground__` or invokes intake (e.g. `"Process Playground"` or `"Ingest and fully standardize __AI_Playground__"`):

### Phase 1 — Digital Full HD Cover Download (Non-Fanfic Only) & User Verification Gate (Strict)
1. **Never immediately embed or modify covers without confirmation**:
   - Inspect every staged EPUB present in `__AI_Playground__`, assign its `PRO-*` profile, check `GOV-04` immunity, and group any multi-version duplicates (singular cover mandate).
   - **Exclude Fanfiction (`PRO-FANFIC`) from Automated Cover Downloads**: Do **NOT** automatically search for or download covers for fanfiction titles—the user downloads fanfic covers themselves into `__AI_Playground__\covers\`.
   - For non-fanfiction books needing a Full HD cover, download **one (1)** official, authentic digital Full HD retail master cover per unique work (minimum 1400x2100, clean 2:3 ratio, sRGB, zero scan artifacts, zero unapproved AI art) into:
     `C:\Users\kaura\Downloads\E-Book Collection\__AI_Playground__\covers\`
2. **Mandatory User Verification Gate**:
   - Present the downloaded non-fanfic retail covers (and note any fanfiction titles waiting for user-supplied covers) to the user for review.
   - **STOP AND WAIT FOR USER AFFIRMATIVE** before modifying any EPUBs or moving files.

### Phase 2 — Complete Profile-Gated Pipeline & Organization (Only After User Affirmative)
Once the user confirms the covers:
1. **Per-Book Graduation (`graduate_ai_playground_books.py`)**:
   - Process books **one by one** (`--dry-run` first, then apply) via [`graduate_ai_playground_books.py`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/graduate_ai_playground_books.py) / [`__Scripts__\pipeline_master.py`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/pipeline_master.py), honoring **Layer 0 `GOV-04`** artwork immunity FIRST (`GOV-04` overrides `ILL-1` and `VIS-04`):
     * Embed the confirmed Full HD cover at canonical `images/cover.jpg` and generate `cover.xhtml` at spine index 0 (`preserveAspectRatio="xMidYMid meet"`, `properties="svg"` when EPUB 3) via `18_standardize_all_covers.py` + `COV-2` (`14`).
     * Purge commercial dead weight and tracking links (`POLICY MAT-1`, `04` / `epub_cleaner`) while preserving author bios ("About the Author"), bibliographies ("Also by"), afterwords, appendices, and illustrations.
     * Neutralize hardcoded white backgrounds/black text while shielding `cover.xhtml`, `titlepage`, `<pre>`/`<code>`, callouts, and `@font-face` (`07`).
     * Upgrade pop-up footnotes (`05`, `epub:type="noteref"` + `doc-backlink`) and apply profile-gated paragraph-aware punctuation polish + NFC (`08 --profile-gated`).
     * Run lossless-first `06_lossless_asset_diet.py` (skipping `GOV-04` immune titles) and `22_illustration_hd_standardizer.py --audit-only` (optional `--apply` on non-immune blurry art).
     * Normalize EPUB 3.0 XML via `lxml` (`19_standards_polish_refiner.py`: `<meta refines>`, `dc:identifier` lock, `[HYGIENE]` `data-amzn-*` strip), renumber `toc.ncx` `playOrder="1..N"`, and verify "The Chain Level" checklist with W3C EPUBCheck 5.4.0 (`STR-01`).
2. **`completeness_auditor` Verification**:
   - Run `__Scripts__\completeness_auditor` + `__Scripts__\20_master_forensic_auditor.py` + `__Scripts__\21_epubcheck_validator.py` to confirm TOC targets, sequential `playOrder="1..N"`, chapter continuity, and W3C EPUBCheck 0-error status (`0 fatals, 0 errors` separated from `[HYGIENE]` lint).
3. **Canonical Collection Organization (`LIB-01`)**:
   - Relocate the finalized EPUB from `__AI_Playground__` to its canonical shelf:
     `E-Book Collection\[Author Name]\[Series Name]\[Title].epub`
     *(Respecting Windows `MAX_PATH < 260` chars and clean decimal `seriesIndex` numbering without conflicting dual encodings).*
4. **Targeted Readest Fast-Patch (< 2s Downtime)**:
   - Compute word counts and fallback total pages (`wc/215` only when Readest progress/total is unset; preserve recorded pagination and any progress `> 1`).
   - Deploy roaming files (`fast_content_hash` change detection), `cover.png`, and 512px height Lanczos thumbnails.
   - Terminate `Readest.exe` and Readest-only `msedgewebview2.exe` (`psutil` `--user-data-dir` filter) once, dual-commit full metadata schema atomically to `Books\library.json` and `Readest\library.json`, clear WebView2 caches, and relaunch Readest detached via Task Scheduler.


---

## 20. System Index & Master Path Pointers (For Agent Automation)

Whenever an agent is instructed to organize, clean, audit, or standardize books:

- **Staging Directory**: `C:\Users\kaura\Downloads\E-Book Collection\__AI_Playground__\`
- **Cover Review Staging Folder**: `C:\Users\kaura\Downloads\E-Book Collection\__AI_Playground__\covers\`
- **Master Automation & Layer Architecture (`0_GOV`–`7_OPS`)**: `C:\Users\kaura\Downloads\E-Book Collection\__Scripts__\`
  * Overview & Layer Index: [`__Scripts__\README.md`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/README.md)
  * Policy Profiles (`PRO-*`): [`__Scripts__\profiles\README.md`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/profiles/README.md)
- **EPUB Cleaner Engine**: `C:\Users\kaura\Downloads\E-Book Collection\__Scripts__\epub_cleaner\batch_clean_library.py`
  *(Documentation: [`__Scripts__\epub_cleaner\README.md`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/epub_cleaner/README.md))*
- **EPUB Completeness Auditor Engine**: `C:\Users\kaura\Downloads\E-Book Collection\__Scripts__\completeness_auditor\run_full_library_audit.py`
- **Collection Notes & Detailed MD Guides**: `C:\Users\kaura\Downloads\E-Book Collection\__Notes__\`
  * System Directives: [`__Notes__\GEMINI.md`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Notes__/GEMINI.md)
  * Readest Progress & Reset Guide: [`__Notes__\readest progress modfiicagtion and reset.md`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Notes__/readest%20progress%20modfiicagtion%20and%20reset.md)
  * Kindle Purge Protocol: [`__Notes__\kindle book purge.md`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Notes__/kindle%20book%20purge.md)
  * Complete Library Catalog: [`__Notes__\BOOK_CATALOG.md`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Notes__/BOOK_CATALOG.md)
- **Kindle Management Tool**: `C:\Users\kaura\Downloads\E-Book Collection\__Scripts__\kindle\kindle_book_manager.py`
- **Readest App & Database Locations**:
  * Active Database: `%APPDATA%\com.bilingify.readest\Readest\Books\library.json` (plus mirror `Readest\library.json`)
  * Books Roaming: `%APPDATA%\com.bilingify.readest\Readest\Books\<hash>\`
  * Thumbnails: `%LOCALAPPDATA%\com.bilingify.readest\cover-thumbnails\v1\`
  * Task Scheduler Launcher: `schtasks /run /tn Readest_Runner`


---

## 21. Cover Replacement, Thumbnail & Dedicated Opening Page Rules (Strict)

Whenever updating or replacing a book cover:

1. **The Updated Cover is the Sole Master**:
   - The user-approved digital Full HD cover is the **single, exclusive cover** for that book.
   - Embed it as the primary cover in OPF (`<meta name="cover" content="..."/>` and `<item properties="cover-image" .../>`).

2. **Dedicated First Reading Page Guarantee (`cover.xhtml` at Spine Index 0)**:
   - Every EPUB MUST have an opening cover XHTML page declared as the **very first item in `<spine>`** (`<itemref idref="cover-page" linear="yes"/>` at index 0).
   - Wrapper must use `<svg viewBox="0 0 1400 2100" preserveAspectRatio="xMidYMid meet">` with `background-color: #000000;`.
   - Guarantees e-readers (Readest, Foliate, Kobo) open directly to the cover instead of jumping to chapter 1.

3. **Complete Purge of Old, Obsolete & Redundant Covers**:
   - Completely remove and delete all previous, obsolete, low-res, or duplicate cover images and opening pages from the EPUB (manifest, spine, and internal ZIP archive).
   - Prune unreferenced promo scans and collage covers so only the approved updated cover exists.
   - Strictly preserve all authentic interior artwork, maps, and light novel color pin-ups.

4. **Complete Overwrite of All Shelf Thumbnails**:
   - Overwrite all thumbnail variants in `%LOCALAPPDATA%\com.bilingify.readest\cover-thumbnails\v1\`:
     * `<hash>.jpg` (512px height Lanczos, 95% quality)
     * `<hash>-legacy.jpg`
     * `<hash>-<coverHash>.jpg` (all hashed variant filenames)
   - Replace `cover.png` in `%APPDATA%\com.bilingify.readest\Readest\Books\<hash>\`.
   - Update `coverUpdatedAt` and `coverHash` in `library.json` to force immediate WebView cache invalidation.
   - Zero old or redundant thumbnails may remain on disk.


---

## 22. Multi-Version Duplicate Intake Policy (Singular Cover & Best-Version Rule)

When multiple versions of the same book are added to `__AI_Playground__` from different sources or release groups:

1. **Singular Cover Download Mandate**:
   - Detect that multiple files correspond to the same underlying title/work.
   - Download **only ONE (1)** definitive, singular Full HD retail master cover into `__AI_Playground__\covers\`.
   - Never download redundant or duplicate covers for the same title.

2. **"Best Version Wins" Selection on Organization**:
   - During Phase 2 organization, inspect all candidate versions of the title.
   - Compare asset integrity, formatting modernness (clean EPUB 3 vs rough conversion), illustration fidelity, and internal structure.
   - Select the **single superior version** to receive the approved Full HD cover, pass through [`__Scripts__\epub_cleaner`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/epub_cleaner/README.md) and `__Scripts__\completeness_auditor`, and move to the canonical shelf.
   - Discard or quarantine inferior duplicate copies to ensure zero shelf duplicates.

---

## 23. 8-Layer Policy Architecture, Profiles (`PRO-*`) & Hardened Rules Summary

All collection automation in [`__Scripts__\README.md`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/README.md) and [`__Scripts__\profiles\README.md`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/profiles/README.md) follows a strict 8-layer hierarchy where **lower layers unconditionally override higher layers** (`Layer 0 > Layer 1 > ... > Layer 7`):

| Layer | Prefix | Domain & Key Precedence Rules |
|---|---|---|
| **0 Governance** | `GOV-` | `GOV-01` backups & dry-run first; `GOV-02` [`__AI_Playground__`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__AI_Playground__/README.md) human gate; `GOV-03` preservation whitelist; **`GOV-04` Artwork Immunity** (unconditionally overrides `ILL-1` & `VIS-04`). |
| **1 Structure** | `STR-` | `lxml.etree` serialization (zero `ns0:`), EPUB 2 -> 3 `<meta refines>` conversion, `mimetype` at byte 0 (`ZIP_STORED`), sequential `toc.ncx` `playOrder="1..N"`, external **W3C EPUBCheck 5.4.0** (`21_epubcheck_validator.py`) separated from `[HYGIENE]` lint (`20_master_forensic_auditor.py`). |
| **2 Text & CSS** | `TXT-` | `POLICY MAT-1` backmatter/affiliate cleanup (retaining author bios/bibliographies), profile-gated paragraph smart quotes (`TXT-02`), protected Dark Mode CSS hygiene (`TXT-04`), pop-up footnotes (`noteref` + `doc-backlink`), watermark removal (`PRO-WEBNOVEL`). |
| **3 Visuals** | `VIS-` | **`POLICY COV-1`** (`1400×2100` sRGB Tier A Retail vs Tier B trade-dress exception), **`POLICY COV-2`** comparative cover quality gate, `cover.xhtml` spine-0 SVG wrapper, **`POLICY ILL-1`** denoised Real-ESRGAN (`>= 1.5x` Laplacian gain, delta `< 18.0`, no Lanczos on blurry art), **`VIS-04`** lossless-first asset diet with OPF idempotency. |
| **4 Library Metadata** | `LIB-` | Canonical folder hygiene (`MAX_PATH < 260`), explicit decimal `seriesIndex`, single-winner deduplication, rich [`12_generate_catalog.py`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/12_generate_catalog.py) manifest (`profile`, `gov04_immune`, `identifier`, `cleaner_policies`). |
| **5 Sync** | `SYNC-` | Targeted fast-patch `<2s` ([`fast_patch_readest.py`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/fast_patch_readest.py)), `psutil` Readest-only WebView2 termination (`--user-data-dir`), `mtime + size + fast_content_hash`, fallback-only `wc/215`, dual-commit `Books\library.json` + `Readest\library.json` with `.bak`. |
| **6 Profiles** | `PRO-` | `PRO-FANFIC` (custom covers, smart quotes, `GOV-04` art immunity), `PRO-LN` (`GOV-04` pin-up immunity, frontmatter shield), `PRO-LOTM` (Tier B parameterized trade dress + Chapter-1 cleanup), `PRO-WEBNOVEL` (smart quotes, watermark/stub scrubbing), plus declarative per-book exceptions in [`__Scripts__\profiles\book_overrides.json`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/profiles/book_overrides.json) (`force_profile`, `gov04_immune`, `skip_policies`, `preserve_custom_layout`) so local agents never hardcode book hacks into pipeline scripts. |
| **7 Runbooks** | `OPS-` | `OPS-01` bounded progress reset (`+300,000 ms` default, `<= 24h` cap via [`reset_group_progress.py`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/reset_group_progress.py)), `OPS-02` Kindle purge, `OPS-03` Audiobooks (separate domain). |

---

## 24. Anti-Drift Contract, Singular 3-File Backup, Script Reuse & Obsidian Engineering Logs (Mandatory All Chats)

1. **Re-use `__Scripts__\` First & Never Hardcode Per-Book Exceptions in Scripts (`book_overrides.json` + `test_policy_contracts.py`)**:
   - Always route standard audits, cleaning, cover embedding, CSS hygiene, footnote upgrades, `lxml` EPUB 3 normalization, and W3C EPUBCheck 5.4.0 through existing modules in `C:\Users\kaura\Downloads\E-Book Collection\__Scripts__\`.
   - When an individual book needs special handling (skipping `BLANK-1`/`TXT-06`/`MAT-1`, forcing a `PRO-*` profile, or granting `GOV-04` artwork immunity), **NEVER modify core pipeline scripts (`01`–`22`) with ad-hoc `if "Book Title"` checks**. Add a declarative entry to [`__Scripts__\profiles\book_overrides.json`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/profiles/book_overrides.json) instead (and verify with `python -m unittest discover -s "__Scripts__/tests"` so [`test_policy_contracts.py`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/tests/test_policy_contracts.py) enforces `lxml.etree` usage, `epub_core` delegation, `GEMINI.md` parity, and valid override schema).
   - Write thin scratch scripts only for bespoke one-off repairs or read-only diagnostics, and fold genuinely reusable engine fixes permanently back into [`epub_core.py`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/epub_core.py) + `__Scripts__\tests\`.
2. **Mandatory Obsidian Vault Logging (`D:\Obsidian\07 - Logs for E-books\`)**:
   - Whenever writing custom scripts, repairing individual edge-case books, diagnosing system/DLL/reader bugs, running major intake/reorg batches, or updating scripts/backups, document the technical rationale, per-book recipes, and code patterns in Obsidian format (YAML frontmatter, `[[wikilinks]]`, callouts, and `## Log` section) inside [`D:\Obsidian\07 - Logs for E-books\`](file:///D:/Obsidian/07%20-%20Logs%20for%20E-books/00%20-%20E-Books%20Engineering%20%26%20Operations%20Index.md) without needing a reminder from the user.
3. **Mandatory Git Commit & Singular 3-File Backup Update (`__Backups__\`)**:
   - At the end of every approved edit, book graduation, rename, or script/doc change, commit cleanly via [`git_commit_and_log.py`](file:///C:/Users/kaura/Downloads/E-Book%20Collection/__Scripts__/git_commit_and_log.py) and update/verify the singular 3-file backup (`library_books_backup.zip`, `library_code_and_docs_backup.zip`, `backup_manifest.json` — never leave duplicate mirror folders or extra archives in `__Backups__\`):
     ```powershell
     python "C:\Users\kaura\Downloads\E-Book Collection\__Scripts__\git_commit_and_log.py" -m "<short summary>" --backup
     ```
     *(Or run `manage_backups.py --update --reason "<short summary>"` and `manage_backups.py --verify` separately.)*

