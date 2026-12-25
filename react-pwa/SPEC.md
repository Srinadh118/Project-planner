# Prompt: clone the "Project Planner" app in React (PWA) and Flutter

Paste the whole of this file into the model as one message. It is a complete specification. Do not ask questions first; build what is written here.

---

## 0. What you are building

You are rebuilding an existing web app called **Project Planner** (a single-file HTML/JS app). You must reproduce it **feature for feature and look for look** in two technologies, one after the other:

1. **Part A — React PWA** (React 18 + Vite + TypeScript, installable PWA, works offline, data stored locally).
2. **Part B — Flutter app** (Flutter 3, Android + iOS + web, data stored locally).

Project Planner is a personal project planning tool. The user starts a project, creates checklists (called **versions**: v1, v2 …), sets a **target date** for each, puts **tasks** in each checklist, ticks tasks off, sees **progress**, a **summary** dashboard, and a **history** log of everything done. Everything is offline and single-user. There is no login, no server, no backend database.

The look is deliberate and unusual: **Memphis design + pixel art + brutalism**, using only black, white, rose-600 (`#e11d48`) and greys. Do not "modernise" it, do not add rounded corners, do not add gradients, do not switch to a standard UI kit.

### Hard rules

- **Do not skip, simplify or "improve" any feature in this document.** Every button, chip, string and rule listed here must exist.
- **Do not invent features that are not here** (no accounts, no cloud sync, no collaboration, no notifications, no reminders, no drag and drop, no charts beyond the 14-day one described, no recurrence, no tags, no subtasks).
- Build **Part A completely and check it against the acceptance checklist in section 9** before starting Part B.
- When you output code, output **whole files**, with the file path on the line above each file. Never write "…rest unchanged…".
- Do not use placeholders like `// TODO: implement`. If a piece is long, still write it out fully.
- All text in the UI is **English**. The user is addressed as "you" in UI copy (never "the user").
- All dates shown to the user are **local dates**, formatted like `23 Dec` (day number + short month). All stored calendar dates are the string `YYYY-MM-DD` in the device's local timezone. Never store a calendar date as a UTC timestamp — that causes day-shift bugs. Timestamps of events are ISO-8601 UTC strings.

---

## 1. Data model (must be exactly this)

All app state is one object:

```ts
type Project = {
  id: string;            // random id, e.g. "axvptv8xpq"
  name: string;          // max 80 chars
  desc: string;          // one-line description, max 140 chars, may be ""
  status: "active" | "paused" | "done";
  createdAt: string;     // ISO UTC timestamp
};

type Version = {         // a "checklist" — the UI calls it checklist/version interchangeably
  id: string;
  projectId: string;
  name: string;          // e.g. "v1", "v2", "Driver Flow" — free text, max 40 chars
  goal: string;          // may be ""
  target: string;        // "YYYY-MM-DD" local date or ""
  status: "planned" | "active" | "shipped";
  createdAt: string;     // ISO UTC
  shippedAt: string | null; // ISO UTC when shipped
};

type Task = {
  id: string;
  projectId: string;
  versionId: string | null; // null = the task is in the project's Backlog
  title: string;         // max 160 chars
  done: boolean;
  doneAt: string | null; // ISO UTC
  due: string;           // "YYYY-MM-DD" or ""
  priority: "low" | "normal" | "high";
  createdAt: string;     // ISO UTC
};

type HistoryEntry = {
  at: string;            // ISO UTC
  kind: "project" | "version" | "task" | "ship" | "import";
  text: string;          // human sentence, see section 6
  projectId: string | null;
};

type AppState = {
  projects: Project[];
  versions: Version[];
  tasks: Task[];
  history: HistoryEntry[]; // newest first, trimmed to 800 entries
  theme: "light" | "dark";
  savedAt: string;         // ISO UTC of the last change (used to pick the newer state, see 7.3)
};
```

Ids: generate a short random id (lowercase letters + digits, 10–12 chars). If the device has `crypto.randomUUID`, that is fine too — ids are opaque.

### Derived values (compute, never store)

- `progress(taskList)` = `{ total, done, pct }` where `pct = total ? Math.round(done * 100 / total) : 0`.
- `pVersions(projectId)`: the project's versions sorted by **status rank first** — `active` (0), `planned` (1), `shipped` (2) — then by `createdAt` ascending. **The active checklist is always at the top automatically.** This ordering is used everywhere versions are listed.
- `sortedProjects()`: `active` projects first, then the rest, then by `createdAt` ascending.
- `sortOpen(tasks)`: tasks with a due date first, by `due` ascending; tasks without a due date after; ties broken by `createdAt` ascending.
- `sortDone(tasks)`: by `doneAt` descending (most recently done first).
- `daysTo(dateStr)`: whole days from today to that local date (negative when in the past).
- `relDay(dateStr)` returns exactly: `"today"`, `"tomorrow"`, `"1 day late"`, `"N days late"`, `"in N days"`.
- `fmtDate(dateStr)` returns like `"23 Dec"`; `weekday, day month year` is used for history headings.
- **No priority sorting.** Priority is only shown as a chip and used in exports. Open tasks are sorted by due date only, as above.

---

## 2. Look and feel (follow exactly)

### 2.1 Colours

Light theme (default):

| token | value | used for |
|---|---|---|
| `--ink` | `#000000` | text, all borders, shadows |
| `--paper` | `#ffffff` | page background, card backgrounds |
| `--rose` | `#e11d48` | primary buttons, progress fill, active tab, accents |
| `--rose-soft` | `#ffe4e6` | "warn" chip background |
| `--g100` | `#f4f4f5` | code/JSON boxes, "ok" chip |
| `--g200` | `#e4e4e7` | empty progress bar track |
| `--g300` | `#d4d4d8` | dashed dividers, dot-grid dots, small square markers |
| `--g500` | `#71717a` | muted text |
| `--g700` | `#3f3f46` | (rare) |
| `--on-rose` | `#ffffff` | text on rose |
| `--rose-t` | `#e11d48` | rose-coloured text on paper |
| `--bar-bg` | `#000000` | top bar background |
| `--bar-fg` | `#ffffff` | top bar text |

Dark theme (`html[data-theme="dark"]`, and equivalent in Flutter):

| token | value |
|---|---|
| `--ink` | `#f4f4f5` |
| `--paper` | `#0b0b0d` |
| `--rose` | `#e11d48` |
| `--rose-t` | `#fb7185` |
| `--rose-soft` | `#4c0519` |
| `--g100` | `#18181b` |
| `--g200` | `#27272a` |
| `--g300` | `#3f3f46` |
| `--g500` | `#a1a1aa` |
| `--g700` | `#d4d4d8` |
| `--bar-bg` | `#131316` |
| `--bar-fg` | `#fafafa` |

No other colours may appear anywhere, including in pixel art.

### 2.2 Typography

Four fonts:

- **Pixelify Sans** (variable, weight 400–700) — the **display font**: all headings `h1 h2 h3 h4`, project names, version names, percentages, stats numbers, button labels, tab labels, empty-state headings.
- **Press Start 2P** at **8px** — tiny pixel labels only: the top bar eyebrow ("PROJECT PLANNER"), stat captions, the sync indicator.
- **JetBrains Mono** — chips, JSON/Markdown boxes, meta lines, history times/times/date columns, uppercase with letter-spacing where noted.
- **System UI sans** (system-ui, -apple-system, Segoe UI, Roboto) — body text, task titles, inputs, descriptions.

Base body: 15px, line-height 1.45. All text colour is `--ink` unless muted.

In React, load the fonts with `@fontsource/pixelify-sans`, `@fontsource/press-start-2p`, `@fontsource/jetbrains-mono` (or Google Fonts, but bundle them for offline PWA use). In Flutter, bundle the TTF files as assets under `assets/fonts/` and declare them in `pubspec.yaml`.

### 2.3 Background, borders, shadows

- **Page background**: `--paper` covered with a **dot grid**: dots of `--g300`, radius 1.1px, on a 14px × 14px grid (CSS: `background-image: radial-gradient(var(--g300) 1.1px, transparent 1.1px); background-size: 14px 14px;`). In Flutter use a `CustomPainter` on the page background.
- **Everything is a block with a hard border**: `border: 2px solid var(--ink); border-radius: 0` (never rounded), and a solid offset shadow with **no blur**: `box-shadow: 5px 5px 0 var(--ink)` for cards, `3px 3px 0 var(--ink)` for small blocks, `2px 2px 0 var(--ink)` for tiny buttons/chips/checkboxes.
- **Pressed state**: every button, icon button and project card translates by the shadow size (`transform: translate(3px,3px)`) and drops its shadow, so it looks physically pressed. No hover effects on touch, no opacity fades.
- **Progress bars**: 14px tall (variant `big` 18px, variant `thin` 10px), 2px `--ink` border, `--g200` track, fill `--rose`, **square**. The fill is striped with a pixel look: `repeating-linear-gradient(90deg, rgba(0,0,0,.28) 0 2px, transparent 2px 10px)` (thin bars use 8px period). Width animates with `transition: width .3s steps(12, end)` so it steps instead of gliding.
- **Section headings**: flex row with a **12px rose square with a 2px ink border and 2px offset ink shadow** before the text (implemented as `h2::before` / `h3::before`). Heading font = display font, 20px.
- **Chips** (`.chip`): inline block, no radius, 2px `--ink` border, JetBrains Mono 10px bold uppercase, padding `3px 7px`, background `--paper`, colour `--ink`. Variants: `ver` (ink background, paper text), `bad` (rose background, white text), `warn` (rose-soft background, rose-t text), `ok` (g100), `live` (rose background, white text).

### 2.4 Layout chrome

- **Top bar**: sticky at the top, full width. Background `--bar-bg` (black in light mode), **4px rose bottom border**, subtle repeating vertical stripe texture (`repeating-linear-gradient(90deg, transparent 0 22px, rgba(255,255,255,.06) 22px 24px)`). Left side is a **button made of the whole brand block** (tapping it opens Settings — see 4.6) containing two lines: a Press Start 2P 8px rose eyebrow `PROJECT PLANNER`, and below it, in Pixelify Sans 24px bold in `--bar-fg`, the current tab name: `Projects`, `Project`, `Summary`, or `History`. Next to it, a **pixel-art gear** (12×12 pixel sprite, 3px cells, drawn in `--bar-fg`) hinting the logo opens settings. Right side: a sync indicator in Press Start 2P 8px uppercase: `SAVED` (colour `--g300`), `NOT SAVED TO DRIVE` (colour `--rose-t`) — in the React PWA show `SAVED` when the state has been written to storage and `NOT SAVED` if the write failed. Optional: an animated Memphis motif strip (see 2.5) between brand and sync on wide screens.
- **Bottom tab bar**: fixed to the bottom, 3 equal columns, background `--paper`, `3px solid --ink` top border, 2px `--ink` dividers between the tabs. Each tab: white/transparent background, grey (`--g500`) label in Pixelify Sans 14px bold, a 20px line icon above it, padding ~12px. The **selected tab** is filled `--rose` with white icon and text. Tabs, left to right: **Projects** (an outline square/stack icon), **Summary** (an outline bar-chart icon), **History** (an outline clock icon). On the Project detail page the **Projects** tab stays selected.
- Content column: centred, max width **760px**, 16px side padding. Bottom padding 92px so the tab bar never covers content.
- **Modals**: bottom sheets on mobile (full width up to 560px, anchored to the bottom, 2px ink border, no radius, `box-shadow: 0 -6px 0 var(--ink)`), centred dialog on screens ≥640px with `box-shadow: 8px 8px 0 var(--ink)`. Backdrop `rgba(0,0,0,.55)`. Header row: title (display font 20px) + a close `X` button (2px ink border, JetBrains Mono, turns rose on press) with a `3px solid --ink` rule under the header. Sheet body scrolls; max height 90vh. Pressing `Escape` closes. All form labels inside sheets: JetBrains Mono 10px bold uppercase `--g500`, with 5px gap above the input.

### 2.5 Memphis + pixel-art decoration

- **Header motif** in the project detail hero card: an SVG strip about 300×34px, right-aligned, sitting at the bottom of the hero card. It contains, left to right: a **black 4-point squiggle** (a wavy line ~90px), a **rose step zig-zag** (a staircase polyline), a **rose outlined circle** (stroke 3, radius ~9), a **rose outlined triangle**, a **black dot trio**, and a small **confetti of rose squares**. Pure strokes/fills, no gradients.
- **Pixel art** is drawn as a grid of squares generated from string arrays (each row a string, `.` = blank, `#` = filled; other letters allow a second colour). Needed sprites: a **gear** 12×12 (top bar), a **trophy** ~16×16 (empty state: no projects), a **clipboard** ~16×16 (empty state: no history). Render at 3px per cell in the top bar and 6px per cell in empty states, with `image-rendering: pixelated` (or crisp squares in Flutter). Colour: `--bar-fg` in the top bar, `--ink` in empty states with rose highlights allowed.
- **Checkbox** is a 24×24 square, 2px ink border, 2px offset ink shadow, and when done it is filled rose with a white chunky check mark (SVG stroke width 3.2, round caps).
- **Stat cards**: 4 in a row (2×2 below 540px), 2px border, 3px offset shadow, number in Pixelify Sans 28px, caption in Press Start 2P 9px uppercase `--g500`. A 6×6 px square sits in the top-right corner: grey normally, rose when the variant is `warn`, ink when `bad` (and the number becomes `--rose-t`).
- **Empty states**: centred, pixel sprite, a 26px display-font heading, a `--g500` sentence (max 340px wide), and a big rose button.
- **Theme switch** in Settings: a rectangular toggle (no radius, 2px ink border) with a square knob that slides; `aria-pressed` maintained. It flips the palette immediately and persists `theme`.

---

## 3. Navigation and screens

There are four views: **Projects** (list), **Project detail** (one project), **Summary**, **History**. Settings is a modal reachable from every view by tapping the logo in the top bar.

Routing (React PWA): use hash routes so it works on any static host — `#/` = Projects, `#/p/:projectId` = Project detail, `#/summary`, `#/history`. The back button of the project detail returns to `#/`. On a cold load, honour the hash if present. Scroll to top on view change. In Flutter use named routes (`/projects`, `/project/:id`, `/summary`, `/history`) with the same behaviour.

After **every** mutation: update state, persist it (section 7), and re-render the current view while **keeping the scroll position** (do not jump to the top). Closing a modal does not change the view.

---

## 4. Every view, every button

### 4.1 Projects view (`#/`)

Top to bottom:

1. **Stats strip** — four stat cards:
   - **Active projects**: count of projects with `status === "active"`.
   - **Tasks done**: `done/total` across all tasks (the `/total` part rendered smaller and in `--g500`).
   - **Due this week**: count of tasks not done whose `due` is today … 7 days ahead. Card gets variant `warn` when > 0.
   - **Overdue**: count of tasks not done whose `due` is in the past. Card gets variant `bad` when > 0.
2. **Section header** `Projects` with, on the right, two buttons: a ghost tiny **Import** (opens the Import modal in "add projects" mode, no project context) and a primary **+ New project**.
3. If there are no projects: empty state — trophy pixel sprite, heading **"No projects yet"**, text *"Start with something you are building. Break v1 into tasks, set a target date for it, and tick things off as you go."*, and a big button **+ Start a project**.
4. Otherwise a vertical stack of **project cards** (gap 14px). Each card is a tappable block that opens the project detail:

   - Row: project **name** (display 21px bold) and optional **description** (`--g500`, 13px) on the left; a **percentage badge** on the right — display font 26px, ink background, paper text, padding 4px 8px, showing overall project percentage.
   - Full-width **progress bar** of overall project progress.
   - Meta row (chips, 12px text, wraps):
     - the **current** version: the first `active` version, else the first `planned` version; shown as a `ver` chip with its name; if it has a `target`, a date chip (`fmtDate`) and a muted `relDay` text next to it. Date chip variant: `bad` when overdue, `warn` when due within 3 days (including today), default otherwise. If there are versions but no active/planned one, a plain chip `All versions shipped`. If no versions at all, a plain chip `No version yet`.
     - muted text `done/total tasks`.
     - when the project has overdue tasks: a `bad` chip `N overdue`.
     - when the project status is not active: a plain chip with the status word (`paused` / `done`).
   - Pressing the card translates it 3px down-right and removes the shadow.

### 4.2 Project detail (`#/p/:id`)

If the project does not exist: an empty state headed **"Project not found"**, text *"It may have been deleted."*, and a button **Back to projects**.

Otherwise, top to bottom:

1. **Head row**: a square 38×38 back button `←` (2px ink border, 2px offset shadow), the project **name** (display 24px) with optional description under it, and a 38×38 square `⋯` icon button on the right that opens **Project settings** (4.5).
2. **Hero card** (2px border, 5px offset shadow, padding 14, contains the Memphis SVG motif bottom-right):
   - Top row: mono uppercase muted label `OVERALL PROGRESS` on the left, and the big percentage on the right in display font **40px**.
   - A `big` progress bar of overall project progress.
   - A meta line (mono, 10.5px uppercase, muted, gaps wrap): `K of N done`, `K finished this week` (tasks with `doneAt` within the last 7 days), `K overdue` in `bad` colour when > 0, and `now: <active version name> · <relDay>` when there is an active version (with its target).
3. **Checklist section** — header `Checklist` with a muted `N tasks` count on the right.
   - **Add-task form** (a bordered block, 3px shadow, margin-bottom 16): a text input with placeholder `Add a task…` (maxlength 160, autofocus NOT set), then a row of: a **checklist select** (default `Backlog` option with value `""`, then every non-shipped version of the project, **the active version preselected**, listed in section 2's version order), a **date input** (`type=date`, empty by default), and a primary **Add** button. Submitting (Enter in the text field or pressing Add) adds a task to the chosen version (or Backlog when `""`), clears the text and date, keeps the select value, logs history (`task`, see section 6) and **keeps focus in the text field** so several tasks can be typed in a row. Empty text does nothing. New tasks get `done:false, priority:"normal"`.
   - Then, one **checklist group** per version (in version order). Each group: 2px border, 3px shadow, padding 12–14, margin-bottom 16; a shipped group renders at `opacity .72` with a grey shadow. Its header is a row: a **11×11 status square** (2px ink border; rose when active, grey when planned, ink when shipped), the version **name** (display 18px) followed by a muted small `done/total` count, and — right aligned — the target chip `fmtDate · relDay` (same colour rules), or, when shipped, an `ok` chip `Shipped <fmtDate(shippedAt)>`; if the version is not shipped and has no target, no chip is shown. If the version has a goal, it appears under the header in `--g500` 13px. Under that: a `thin` progress bar of that version's tasks, and a mono uppercase pace line (see below). Then the **tasks**. A version with no tasks shows the muted line `No tasks yet — add one above.`
   - Then, if the project has any tasks with `versionId === null`, a group titled **Backlog** followed by its task count, with a grey status square, no bar, no pace line and the muted note `not in a version` on the right of the header, listing those tasks.
   - If there are no versions and no backlog tasks: a muted line `No versions or tasks yet — add a version first, then break it into tasks.`

   **Pace line** (mono 11px uppercase, `--g500`), only for versions that are not shipped, have a target, and have >0 open tasks:
   - past target: `<K> task(s) left · <N> day(s) past target`
   - target is today: `<K> task(s) left · due today`
   - future: `<K> task(s) left · <N> day(s) to go`, and if `K / (N+1) >= 0.2` append ` · about <x.x>/day` (one decimal, computed as `K / (N+1)`).
   - `<K>` is pluralised correctly (`1 task` / `2 tasks`).

   **Task row** (the heart of the app). A row of: checkbox, main text block, copy button. Rows have a 2px **dashed** `--g300` top divider (none for the first row). Padding 10px 2px. Tapping the row (outside the two buttons) opens **Edit task** (4.5). The two square buttons:
   - **Checkbox toggle** — flips `done`. When marking done set `doneAt = now`, log history, **and copy the task title to the clipboard automatically**. When un-ticking set `doneAt = null` and do not copy. A finished task's title becomes `--g500` with a line-through; its checkbox is rose with a white check.
   - **Copy button** — copies the task title to the clipboard; the button turns rose with a check for 1.2s, then returns to the copy glyph (two overlapping squares, stroke width 2.4).
   - Task text: title at 14px, weight 500, word-break. After the title, inline meta chips: for an open task with a due date, a chip `fmtDate · relDay` (`bad` when overdue, `warn` when due today or tomorrow, plain otherwise); for a low-priority task a plain chip `LOW`; for a high-priority task a `hi` chip `HIGH`. Done tasks show no due chip; instead, under the title, a mono muted line `done 21 Dec` when they have a `doneAt`.
   - **Done tasks are collapsed**: inside each group, open tasks are listed first in `sortOpen` order; finished tasks sit under a disclosure whose summary reads `<N> done` (mono 11px uppercase `--g500`, bold, with a `> ` prefix when closed and `v ` when open, separated from the rows above by a 2px dashed divider). The disclosure is **open only when the group has no open tasks**, otherwise closed; the user can toggle it. Done rows inside it look the same as other task rows (checkbox stays active so a task can be reopened).
4. **Versions & targets section** — header `Versions & targets` with a ghost tiny `+ Version` button on the right. If there are no versions: muted text `No versions yet. Add v1 with a target date to aim at.` Otherwise one **version card** per version (version order): name (display 17px) + a **status chip** (`active` = `live` chip with the word ACTIVE, `planned` = plain chip PLANNED, `shipped` = `ok` chip SHIPPED) on the left, target chip + `relDay` on the right (or `SHIPPED <date>` when shipped); goal line if any; `thin` progress bar; pace line; then a footer row with `done/total tasks · pct%` on the left and, right-aligned, these tiny ghost buttons in this order:
   - **Set active** (only when `planned`) → sets this version `active` and demotes the project's current active version to `planned`; logs `version` history.
   - **Ship** (when not shipped) → opens the Ship modal (4.5).
   - **MD ↓** → opens the checklist Markdown panel (4.5).
   - **Edit** → opens Edit version.
   Shipped version cards render at `opacity .72`, grey shadow.
5. **Recent activity** — only if the project has history entries: header `Recent activity`, then a bordered list of up to the **newest 8** entries for this project, each row: date (mono, `fmtDate` of the entry) and the text. No project chip here.
6. 16px bottom spacer.

### 4.3 Summary view (`#/summary`)

1. **Stats strip**: `Overall done` (percentage of all tasks across all projects, as the big number), `Tasks finished` (`done/total`), `This week` (tasks with `doneAt` in the last 7 days), `Overdue` (variant `bad` when > 0).
2. **Last 14 days** — header with muted caption `tasks finished`. A bordered chart, 130px tall, 14 equal columns (one per day, oldest on the left, today on the right). Each column: a bar area with `--g200` full-height track and a rose fill proportional to that day's finished-task count relative to the busiest day in the window (minimum bar height 3px when the count > 0; an empty day shows just the track), striped horizontally with `repeating-linear-gradient(0deg, rgba(0,0,0,.22) 0 2px, transparent 2px 7px)`; under it the day-of-month number in mono 9px `--g500`. A count of tasks finished = tasks with `doneAt` on that local date.
3. **Due soon** — header with caption `next 7 days + overdue`. All open tasks with a due date that is today or earlier than 7 days ahead, sorted by due ascending, **max 15**, as a bordered list. Each row: checkbox (toggles done, auto-copies title, same as checklist), title, then chips: a date chip `fmtDate · relDay` (`bad` if overdue, `warn` if due today/tomorrow — here the warn threshold is 2 days, not 3) and a plain chip `<project name> · <version name or Backlog>`. Tapping the row opens Edit task. Empty: muted `Nothing due in the next week.`
4. **Targets ahead** — header with caption `version deadlines`. All versions that are not shipped and have a target, sorted by target ascending. Bordered list; each row (tapping opens that project): version name in display font + muted project name; below, `done/total tasks · pct%`; on the right a date chip `fmtDate · relDay` (`bad` when overdue, `warn` when due within 3 days). Empty: muted `No version targets with dates yet.`
5. **By project** — only if there are projects. Bordered list; each row (tapping opens the project): project name (display 16px) and `done/total · pct%` on the right, then a 10px progress bar.
6. 16px bottom spacer.

### 4.4 History view (`#/history`)

Empty: clipboard pixel sprite, heading **"No history yet"**, text *"Everything you finish, ship or change will show up here."*

Otherwise, entries are **grouped by local date**, newest day first, and inside a day in the stored order (newest first). Each day is a section whose heading is `Today`, `Yesterday`, or `Wed, 24 Dec 2026` style, with a muted count of entries on the right. Rows: time on the left (`10:14 AM` style, mono 10.5px, fixed ~64px column), the entry text, and — when the entry has a projectId that still exists — the project name right-aligned in mono 10px uppercase, ellipsised, max 34% width. Rows separated by 2px dashed `--g300`.

### 4.5 Modals

All modals follow 2.4. Buttons at the bottom are right-aligned with `gap 8px` and wrap. In flow forms the **primary action is the last (rightmost)** and labelled exactly as below.

**New project** ("New project"): fields Project name (required, maxlength 80; if empty, focus it and do nothing), Description (maxlength 140), First checklist name (optional, default placeholder `v1`), Target date of that checklist (optional date). Buttons: `Create project`. On create: make the project `active`, and if a checklist name was typed, create a version with that name, `status: "active"`, the chosen target, empty goal; log both `project` and (when made) `version` history entries; close and navigate to the new project's detail.

**Project settings** ("Project settings", from `⋯`): Project name, Description, Status select (Active / Paused / Done), then buttons: `Delete` (ghost, rose text, on the left), `Export JSON`, `Export .md`, `Import JSON` (middle, ghost), then spacer, `Cancel` (ghost) and `Save` (primary). `Save` writes name/desc/status (trim name; if empty do nothing) and closes. `Delete` first shows a confirm modal: title "Delete <name>?", text *"Its checklists, tasks and history for that project go too. This cannot be undone."*, buttons `Cancel` (ghost) and `Delete` (danger), and on confirm removes the project, its versions, its tasks, and its history entries.

**New checklist** ("New checklist", from `+ Version`; takes a project id): Checklist name (required; pre-filled with the **suggested next name**: look at existing version names for a leading `v` + number, take `floor(max) + 1`, so names become `v1`, `v2`, `v3`; if no numeric names exist use `v<count+1>`), Goal (textarea, 2 rows, maxlength 300, optional), Target date (optional). The new version's status is `active` **only if the project has no active version**, otherwise `planned`. Log a `version` history entry `Set target for <name> — <fmtDate>` when a target was given, else `Added checklist <name>`.

**Edit checklist** ("Edit checklist"): same three fields plus a status select (Planned / Active / Shipped; changing to Active runs the same demote rule as Set active) and, at the bottom, buttons `Delete` (ghost rose, left) · spacer · `Cancel` · `Save`. Delete confirm: "Delete <name>?", *"Its K task(s) go too. This cannot be undone."*, `Cancel` / `Delete`. Deleting a version also deletes its tasks (including done ones) and logs it.

**Ship checklist** (title "Ship <name>?"): body text depends on open tasks: if there are open tasks, *"K task(s) still open. Shipping marks <name> as done and makes <next> active."* (omit the "and makes …" clause when the project has no other `planned` version); if none are open, *"All tasks done — nice. Shipping marks <name> as done and makes <next> active."*. `next` = the first other version of the project with status `planned`, in version order. Buttons stacked full width, in this order:
   1. when open tasks and `next` exists: primary `Ship & move open tasks to <next>`
   2. when open tasks: `Ship & move open tasks to Backlog` (ghost only when button 1 is present)
   3. `Ship <name>` (primary when there are no open tasks, else ghost)
   4. `Cancel` (ghost)
   Effects: the version becomes `shipped`, `shippedAt = now`; in mode `next` its open tasks get `versionId = next.id`, in mode `backlog` they get `versionId = null`, in mode `keep` they stay on the shipped version; `next`, if still planned, becomes `active`; log a `ship` entry `Shipped <name>` plus, when tasks moved, a `task` entry `Moved K open task(s) to <next name | Backlog>`.

**Edit task** (tapping a task row or a Due-soon row): Title (required), Checklist select (first option `Backlog` value `""` then all non-shipped versions, current one selected), Due date, Priority select (Low / Normal / High). Buttons: `Delete` (ghost rose, left) · spacer · `Cancel` · `Save`. Deleting asks via confirm "Delete task?", *"This task is removed from the checklist."*, then removes it and logs `Deleted task “<title>”`.

**Export project JSON** (title "Export <name>"): text *"The whole project in one file — versions, targets, checklist and backlog. Copy it or download it, then hand it back to me to edit or extend."*; a read-only monospace `<textarea>` (14 rows, `--g100` background, no radius, 2px ink border) holding pretty-printed JSON (2-space indent) of the single-project export format (section 8); buttons `Download .json` (ghost, left) · spacer · `Close` (ghost) · `Copy JSON` (primary; the label becomes `Copied` for 1.6s after success).

**Import JSON** (title "Import project"; from the project's settings and from the Projects header): text *"Paste JSON or pick a .json file — a project, a list, or a bundle exported here. A project with the same name updates the existing one."*; a file input (`accept=".json,application/json"`) that reads the file into the textarea, a `<textarea class="jsonbox">` (14 rows, editable, placeholder `{ "name": "My app", "versions": [ { "name": "v1", "target": "2027-01-15", "tasks": [ { "title": "Login" } ] } ] }`), an inline error line in rose (empty until an error), and buttons: `Import as new project` — label exactly that when the modal has a project context and it will update that project when the names match (when opened from the Projects header with no context the button just says `Import`) — and `Cancel` (ghost). Invalid JSON or a missing project name shows a clear error in the error line and does not import: e.g. `Could not read that JSON: Unexpected token …` or `JSON must be a project object or a list of projects.` or `A project needs a "name".`

   **Import semantics** (must be exact):
   - The input may be: one project object, an array of project objects, or a **bundle** `{ "projects": [ … ] }`.
   - Each project's name is matched **case-insensitively, trimmed**, against existing projects. **If a project with that name exists, the import replaces its versions, tasks (and desc/status if given) — it never creates a duplicate project, never duplicates checklists.** History is kept and the import is logged. Otherwise a new project is created. This rule applies to "add" and "replace" modes alike; the "replace this project" button (`id`) simply prefers that project when the names match.
   - Versions in the import are matched to the existing project by name (case-insensitive) and replaced; version status is taken from the file if given (`planned|active|shipped`), else the first version becomes `active` and the rest `planned`. Only one version of a project may be active: after import, if several are active keep the first active and demote the others to `planned`.
   - Tasks accepted as plain strings or objects `{ title, due, priority, done }`. `done: true` gets `doneAt = now`.
   - The import's `backlog: [...]` (and any task with `"version": null`) becomes tasks with `versionId: null`.
   - Also accept a top-level `tasks: [...]` array; each may carry `"version": "v2"` (matched by name or numeric prefix) to attach to a version, otherwise it goes to Backlog.
   - Also accept `versions` as an **object keyed by version name**: `{ "v1": { "goal": "…", "target": "…", "tasks": [ … ] } }`.
   - New ids are generated for everything imported. Validate and coerce: priority must be one of low/normal/high else `normal`; status values must be valid; dates must match `YYYY-MM-DD` else `""`.
   - After import: one history entry of kind `import`: `Updated “<name>” — V checklist(s), T task(s)` for an update, or `Imported “<name>” — V checklist(s), T task(s)` for a new project; close the modal and re-render.

**Checklist Markdown panel** (title "Export .md", opened by the **MD ↓** button on a checklist card): a header line `<project name> / <checklist name>` (project name bold, a muted separator), then a muted line: `<done>/<total> tasks done · <pct>% · file <filename>` where `<filename>` is `<safe project name> - <safe checklist name>.md` (safe = replace `/ \ : * ? " < > |` and whitespace runs with `-`, trim). Then a read-only textarea with the checklist Markdown (section 8.3). Buttons: `Download .md` (ghost, left) · spacer · `Close` (ghost) · `Copy Markdown` (primary, label becomes `Copied` for 1.6s). This is the exact file the user hands to an AI agent; the header must make it obvious which checklist it is.

**Settings** (title "Settings", opened by tapping the logo in the top bar — on every view):
   - **Dark mode** row: bold `Dark mode`, small muted line `Light ink on black paper.`, and a rectangular switch on the right. Toggling applies `dark`/`light` immediately, persists it, and stays in the modal.
   - **Export** section: header `Export` with ghost tiny `All` and `None` buttons on the right; a bordered list of **all current projects** (checkbox checked by default, project name bold, then muted `· done/total tasks · N version(s)`); then a row of buttons: `Download JSON` (primary), `Copy JSON` (ghost), `Download .md` (ghost); then a hint line that shows the outcome: `Downloaded <filename>`, `Copied N project(s) as JSON.`, or `Tick at least one project first.`
     - Download JSON: one project ticked → a single project object, filename `<safe project name>.json`; several → a JSON array of project objects, filename `project-planner-<YYYY-MM-DD>.json`. Pretty-printed, 2-space indent.
     - Download .md: one project → `<safe name>.md`; several → `project-planner-<YYYY-MM-DD>.md`, projects separated by `\n\n---\n\n`. Format in 8.2.
     - If the download cannot be started, copy the text to the clipboard and say so in the hint (`Download blocked — JSON copied instead.` / `… Markdown copied instead.`).
     - **The list must always be built from current state**, so deleted/renamed projects and removed checklists never appear, and there are never duplicate rows for the same project.
   - **Import** section: header `Import`; text *"Paste JSON or pick a .json file — one project, a list, or a bundle exported above."*; a file input (`accept=".json,application/json"`, reads into the textarea) with a muted `or paste below` beside it; a 6-row textarea (same class as above); an error line; then a row: a select with options `Add projects (same name updates)` (value `new`) and `Replace same-name projects` (value `replace`), and a primary `Import` button. Behaviour as in the Import modal above (match by name; a list may contain many projects; log one summary `import` entry when a list is imported: `Imported N project(s)` plus `(R replaced)` when any were updated). On success, clear nothing but show the hint `Imported N project(s)` in the error line styled as success (or simply re-render the project list); errors show in rose.

### 4.6 Copy that must be used verbatim

Buttons: `+ New project`, `+ Start a project`, `Import`, `+ Version`, `Add`, `Set active`, `Ship`, `MD ↓`, `Edit`, `Export JSON`, `Export .md`, `Import JSON`, `Cancel`, `Save`, `Delete`, `Download .json`, `Copy JSON`, `Download .md`, `Copy Markdown`, `Close`, `Import as new project`, `All`, `None`.

Titles: `New project`, `Project settings`, `New checklist`, `Edit checklist`, `Ship <name>?`, `Edit task`, `Export <name>`, `Import project`, `Export .md`, `Settings`, `Delete <name>?`, `Delete task?`.

Empty states: `No projects yet`, `No history yet`, `Project not found`, `No versions yet. Add v1 with a target date to aim at.`, `Nothing due in the next week.`, `No version targets with dates yet.`, `No versions or tasks yet — add a version first, then break it into tasks.`

Placeholders: `Add a task…`, the version name field placeholder `v1`, the import textarea placeholder above.

---

## 5. History logging (exact formats)

Every mutation appends to the front of `history` (newest first) and trims the list to 800 entries. `projectId` is set unless the action is global. Formats:

| kind | when | text |
|---|---|---|
| `project` | project created | `Started project “<name>”` |
| `version` | version created with target | `Set target for <version> — <fmtDate>` |
| `version` | version created without target | `Added checklist <name>` |
| `version` | set active | `Made <name> active` |
| `version` | edited | `Updated checklist <name>` |
| `version` | deleted | `Deleted checklist <name>` |
| `task` | added | `Added task “<title>” to <version or Backlog>` |
| `task` | ticked | `Finished “<title>” · <version or Backlog>` |
| `task` | unticked | `Reopened “<title>” · <version or Backlog>` |
| `task` | edited | `Updated task “<title>”` |
| `task` | deleted | `Deleted task “<title>”` |
| `task` | tasks moved on ship | `Moved K open task(s) to <next version or Backlog>` |
| `ship` | version shipped | `Shipped <name>` |
| `import` | single project | `Imported “<name>” — V checklist(s), T task(s)` / `Updated “<name>” — …` |
| `import` | list/bulk | `Imported N project(s)` (append ` (R replaced)` if any updated) |

Curly quotes `“ ”` are used in log text; use them exactly.

---

## 6. Dates and time zones

- `todayStr()` = local date as `YYYY-MM-DD`. `daysTo(d)` compares local midnight of today with local midnight of `d`. Never use UTC dates for calendar comparisons.
- Due-date chips thresholds: **overdue `< 0` → `bad`; `<= 3` → `warn`** in project cards, checklist groups, version cards and Targets ahead; in **Due soon** the warn threshold is `<= 2`.
- The 14-day chart and "this week" counts are based on `doneAt` timestamps compared with `Date.now() - 7*864e5` (a rolling 7×24h window), grouped into local days for the chart.

---

## 7. Storage and offline (PWA)

### 7.1 React PWA requirements

- Vite + React + TypeScript. `vite-plugin-pwa` (Workbox) or a hand-written service worker + `manifest.webmanifest`: name **Project Planner**, short_name **Planner**, display `standalone`, theme_color `#000000`, background_color `#ffffff`, icons 192 and 512 (generate a simple rose/in paper icon: a black square with a white checklist and rose tick, hard pixel edges).
- The app must work fully offline after first load.
- State is stored under the key `projectplanner.v1` (JSON of `AppState`) in `localStorage` (or IndexedDB if you prefer — but one store, written atomically). Write on every mutation, debounced ~300ms, and flush on `visibilitychange`/`pagehide`.
- `theme` is applied as `document.documentElement.dataset.theme` before first paint (inline script in `index.html` reading the stored theme) so there is no white flash in dark mode.
- Show the sync indicator in the top bar as `SAVED` / `NOT SAVED`.
- **No network calls at runtime.**

### 7.2 Flutter requirements

- Flutter 3, `shared_preferences` (or `path_provider` + a JSON file) for the whole `AppState`; same key semantics. No server.
- State management: a simple `ChangeNotifier`/`Provider` or Riverpod — your choice, but keep one source of truth matching `AppState`.
- Clipboard via `Clipboard.setData`; file download/share via `share_plus` or `file_selector`/`file_saver`; file picking via `file_picker`. Paste-import via a text field must work on all platforms.
- Responsive: phone portrait is the primary target; on tablets/web centre the content at max width 760 logical pixels on the dot-grid background.
- Android/iOS app icons from the same design; system status/navigation bar colours should match the top/bottom bar (dark in light theme, near-black in dark theme).
- The fonts must be bundled assets (Pixelify Sans, Press Start 2P, JetBrains Mono) and used via `TextStyle(fontFamily: …)`.
- The dot grid, offset shadows (`BoxShadow(color: ink, offset: Offset(5,5), blurRadius: 0)`), hard borders (`Border.all(color: ink, width: 2)`) and pixel sprites are all drawn manually: `CustomPainter` for the background dots, the Memphis strip and the pixel sprites (a small widget that takes `List<String>` and a cell size and draws `Container`s), and `BoxDecoration(borderRadius: BorderRadius.zero)` everywhere.

### 7.3 Newer-state rule

Because the original stored the same state in a file plus a local copy, the PWA/Flutter version only needs the local copy — but keep `savedAt` on every write and make the loader tolerant: if stored JSON is missing or fails to parse, start from an empty `AppState` (`{projects: [], versions: [], tasks: [], history: [], theme: "light"}`), never crash. Normalise loaded data: fill missing arrays, coerce missing `status`, `priority`, `due`, `doneAt` to valid defaults, drop versions/tasks whose project no longer exists.

---

## 8. Export formats (exact)

### 8.1 Project JSON (single project)

```json
{
  "name": "Smart Attendance",
  "desc": "School attendance app",
  "status": "active",
  "versions": [
    {
      "name": "v1",
      "goal": "First usable release",
      "target": "2027-01-15",
      "status": "active",
      "tasks": [
        { "title": "Login screen", "due": "2027-01-05", "priority": "high", "done": false, "doneAt": "2027-01-02T10:00:00.000Z" },
        { "title": "Student list", "due": "", "priority": "normal", "done": true, "doneAt": "2027-01-03T09:30:00.000Z" }
      ]
    }
  ],
  "backlog": [ { "title": "Dark mode", "due": "", "priority": "low", "done": false, "doneAt": null } ]
}
```

Rules: `versions` in version order (active → planned → shipped, then created). Within each version, tasks are exported **open first in `sortOpen` order, then done in `sortDone` order** (no grouping — one flat `tasks` array). This is the inverse of the importer, so exporting then importing is lossless. Omit `backlog` when empty. Omit `goal`/`target` when empty. Always include `title`, and include `due`, `priority`, `done`, `doneAt` for every task (as in the example). Task objects exported from a **bulk** export (`{ "projects": [...] }`) use a compact form `{ "title", "due", "priority" }` for open tasks with a due/priority worth keeping, and `{ "title", "done": true }` for done tasks — but the single-project export above is the full form. (Either is accepted by the importer; keep the bulk export readable.)

Bulk export from Settings: one project → the single object above; several → a JSON **array** of them. Import accepts both plus `{ "projects": [...] }`.

### 8.2 project Markdown (settings "Download .md")

```markdown
# <Project name>

> <description if any>

- Status: **active**
- Progress: **88%** (66/75 tasks)

## v1 · active

**Goal:** First usable release

**Target:** 15 Jan (in 25 days)

**Progress:** 66/75 tasks · 88%

- [ ] Login screen _(due 5 Jan, high priority)_
- [x] Student list _(done 3 Jan)_

## Backlog

- [ ] Dark mode _(high priority)_
```

Details: a version heading is `## <name>` plus ` · shipped` / ` · active` / ` · planned`. Omit the Goal/Target lines when empty. `_No tasks yet._` when a version has no tasks. Task line: `- [x] ` or `- [ ] ` + title, then for a done task with `doneAt` ` _(done <fmtDate(doneAt)>)_`; for an open task with a due date ` _(due <fmtDate(due)> · <relDay(due)>)_`; and for an open task with high priority append `` `high` `` (in backticks, after the italic part). Versions include open then done tasks in the orders above, flat.

### 8.3 checklist Markdown (the MD ↓ panel and per-checklist file) — this is the AI-agent file

```markdown
# <Project name> — <Checklist name>

- Project: **<Project name>** — <description if any>
- Checklist: **<Checklist name>** · <status>
- Goal: <goal if any>
- Target date: 15 Jan (in 25 days)      ← omit when none; omit the parenthetical when shipped
- Progress: 66/75 done (88%) · 9 remaining

## Open tasks (9)

- [ ] Login screen _(due 5 Jan, high priority)_
- [ ] Student list

## Done tasks (66)

- [x] Skeleton screens _(done 3 Jan)_
```

Rules: the title uses an em dash `—` between project and checklist. `remaining` = open count. Open tasks in `sortOpen` order; done tasks in `sortDone` order, shown **only when there is at least one done task** (the `## Open tasks (N)` section always appears, with `_None — all done._` if there are no open tasks, or `_No tasks yet._` when the checklist has no tasks at all). Per task line: `- [x] ` or `- [ ] ` + title + optional ` _(…)_` where the parts are `done <fmtDate(doneAt)>` for a done task with a completion time **or** `due <fmtDate(due)>` for an open task with a due date, then `high priority` when priority is high, joined by `, `; no suffix at all when no parts. Every file ends with a newline.

---

## 9. Acceptance checklist — verify every line before you report done

**Data & rules**
- [ ] Creating a project with a first checklist name makes that checklist `active`; creating a second checklist makes it `planned`.
- [ ] Setting a planned checklist active demotes the previously active one to `planned`; only one is ever active per project.
- [ ] Versions always list active first, then planned, then shipped, then by creation time — in the checklist, in Versions & targets, in the add-task select (which also hides shipped), and in exports.
- [ ] Progress percentages use `Math.round(done*100/total)`; empty = 0 and never `NaN`.
- [ ] Open tasks sort by due date (undated last), then creation; done tasks sort by most recently finished.
- [ ] `relDay` produces exactly `today`, `tomorrow`, `1 day late`, `N days late`, `in N days`.
- [ ] Ticking a task copies its title to the clipboard and logs `Finished “…”`; unticking does not copy and logs `Reopened “…”`.
- [ ] The copy button on a task row copies the title and shows a rose tick for ~1.2s.
- [ ] Shipping offers "move open tasks to next planned version" / "to Backlog" / keep, updates the next planned version to active, logs `Shipped …` and the move entry.
- [ ] Deleting a project removes its versions, tasks and history rows; deleting a checklist removes its tasks; deleting a task logs it.

**Views**
- [ ] Projects: four stats, Import and + New project, project cards with pct badge, bar, current-version chip, target chip + relDay, done/total, overdue chip.
- [ ] Project detail: back, `⋯`, hero with 40px pct, bar, meta line, Memphis strip; add-task form with Backlog default and active checklist preselected; per-checklist groups with status square, goal, thin bar, pace line; collapsible `DONE (n)`; backlog group when present; Versions & targets cards with Set active / Ship / MD ↓ / Edit; Recent activity (8 max).
- [ ] Summary: stats, 14-day chart with 14 columns and day numbers, Due soon (max 15, warn at ≤2 days), Targets ahead sorted by date, By project rows.
- [ ] History: day groups with Today/Yesterday labels, time, text, project chip; empty state.
- [ ] Settings opens from the logo on every view; dark mode flips instantly and persists; the project list in Export shows only current projects and no duplicates; All/None; Download JSON / Copy JSON / Download .md; Import textarea + file + mode select + error line.

**Settings & export**
- [ ] Export selection of one project → single object, filename `<name>.json`; several → array, filename `project-planner-<date>.json`.
- [ ] MD formats match 8.2 and 8.3 character for character (em dash in the checklist title, curly quotes only in history).
- [ ] MD ↓ opens a panel naming project and checklist, with Download .md and Copy Markdown.
- [ ] Import accepts one project, an array, a bundle, string tasks, object tasks with done/due/priority, `backlog`, top-level `tasks` with `"version"`, and object-keyed `versions`; bad JSON shows an inline error and imports nothing; **a project name that already exists is updated, never duplicated**; checklists with the same name are replaced, not duplicated.

**Design**
- [ ] No border-radius anywhere; 2px ink borders; hard offset ink shadows; pressed buttons translate and drop the shadow.
- [ ] Dot-grid background; black top bar with 4px rose bottom border, pixel gear, eyebrow in Press Start 2P, title in Pixelify Sans; bottom 3-tab bar with rose active tab.
- [ ] Only the four font families and only the specified colours.
- [ ] Memphis motif in the hero; pixel trophy/clipboard in empty states; striped square progress bars; square status markers.
- [ ] Dark theme uses the specified dark tokens throughout, including the dot grid, chips, bars and modals.
- [ ] Works at 360px wide (no horizontal scroll) and looks correct at 1200px (content centred at 760px).

**Platforms**
- [ ] React PWA installs, runs offline, and reloads with all data intact and the theme applied before paint.
- [ ] Flutter app builds and runs on Android; data survives restart; clipboard, download/share and file import work; fonts are bundled.

---

## 10. How to answer

1. First restate the data model and the list of screens in ≤10 bullets so I can see you understood.
2. **Part A — React PWA**: give the full file tree, then every file in full (package.json, vite config, index.html, manifest/service worker setup, theme CSS with all tokens, all components, state module, storage module, export/import/markdown utilities, icons). Use a single stylesheet with the CSS tokens from section 2 rather than a CSS framework.
3. **Part B — Flutter**: full file tree, pubspec.yaml, every dart file in full (models, store, storage, theme/tokens, pixel sprite painter, dot-grid painter, Memphis painter, all screens, all sheets, export/import/markdown utilities).
4. Finally, tick off the acceptance checklist from section 9 one line at a time, and say honestly which lines you could not verify.
5. Do not summarise the code instead of writing it. Do not use ellipses. If the answer is long, continue in the next message and say "continuing".
