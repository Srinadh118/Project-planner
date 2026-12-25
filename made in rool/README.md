# Project Planner

All data lives in `planner.json`.

```json
{
  "projects": [
    { "id": "abc123", "name": "Smart Attendance", "desc": "School attendance app",
      "status": "active", "createdAt": "2026-12-21T18:00:00.000Z" }
  ],
  "versions": [
    { "id": "v1abc", "projectId": "abc123", "name": "v1.0", "goal": "First usable release",
      "target": "2027-01-15", "status": "active", "shippedAt": null,
      "createdAt": "2026-12-21T18:00:00.000Z" }
  ],
  "tasks": [
    { "id": "t1xyz", "projectId": "abc123", "versionId": "v1abc",
      "title": "Login screen", "done": false, "doneAt": null,
      "due": "2027-01-05", "priority": "normal", "createdAt": "2026-12-21T18:01:00.000Z" }
  ],
  "history": [
    { "at": "2026-12-21T18:01:00.000Z", "kind": "task",
      "text": "Added task “Login screen” to v1.0", "projectId": "abc123" }
  ],
  "theme": "light"
}
```

- `projects[].status`: `active`, `paused` or `done`.
- `versions[].status`: `planned`, `active` or `shipped`. `target` is a local date `YYYY-MM-DD`. `shippedAt` is an ISO time once shipped.
- `tasks[].versionId` may be `null` — those tasks sit in the Backlog. `due` is a local date or `""`. `priority` is `low`, `normal` or `high`. `doneAt` is an ISO time when finished.
- `history` is newest first, trimmed to 800 entries. `kind` is one of `project`, `version`, `task`, `ship`, `import`.
- `theme` is `light` or `dark`, set by the toggle in Settings.

The page reads the file with `fetch("planner.json")` and saves it back with `PUT`. Every state also carries `savedAt` (ISO time of the last change), and a copy is kept in `localStorage`. On load the newer of the file and the local copy wins: if a save to the drive failed (the header shows **Not saved to drive**), local work is kept and written back, so nothing is lost on reload. A failed save is retried for a while on its own.

## Export / import a project as JSON

In a project's settings (⋯ → Export JSON) you get the project as one small file, or the Projects header's **Import JSON** button takes one in — as a new project, or replacing the project you are in.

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
        { "title": "Login screen", "due": "2027-01-05", "priority": "high" },
        { "title": "Student list", "done": true }
      ]
    },
    { "name": "v2", "goal": "Reports", "target": "2027-02-20", "tasks": ["CSV export"] }
  ],
  "backlog": [ { "title": "Dark mode", "priority": "low" } ]
}
```

- A task can be a plain string, or an object with `title`, `due`, `priority`, `done`.
- Ids, order numbers and timestamps are filled in on import; `status` on a version is optional (the first version becomes `active`).
- Importing a project whose name already exists replaces its versions and tasks rather than adding a duplicate project.
- Top-level `tasks` are accepted too — give one a `"version": "v2"` (name or number) to attach it to a version, or leave it off for Backlog.
- `versions` also accepts an object keyed by version name, e.g. `{ "v1": { "target": "2027-01-15", "tasks": [...] } }`.


## Settings (tap the logo)

Tapping the Project Planner logo in the header opens Settings.

- **Dark mode** — flips the palette: light ink on black paper, same rose and greys. Stored as `theme` in `planner.json` (and mirrored in `localStorage` so the first paint is right).
- **Export** — tick one or all projects, then **Download JSON** (one project = one project object; several = an array of project objects), **Copy JSON**, or **Download .md**.
- **Import** — paste or pick a `.json` file. Accepts one project, a list of projects, or a bundle exported above. A project is matched by its name: importing a name that already exists updates that project, it never makes a second copy of it. *Replace same-name projects* does the same, matched against the name in the file.

Each checklist card has an **MD ↓** button: it opens a panel showing that checklist by name (project / checklist, task count and the file name), with the Markdown in a box and two ways to take it — **Download .md** or **Copy Markdown** to the clipboard. That is the file to hand to an AI agent.

The settings Markdown export is one file per selection: a heading per project, a section per version with goal, target and progress, and `- [ ]` / `- [x]` task lines with due dates.
