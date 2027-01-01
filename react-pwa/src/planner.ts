export type SyncFields = { id: string; updated_at?: string; deleted_at?: string | null; dirty?: boolean }
export type PlannerProject = SyncFields & { name: string; desc: string; status: 'active' | 'paused' | 'done'; createdAt: string }
export type PlannerVersion = SyncFields & { projectId: string; name: string; goal: string; target: string; status: 'planning' | 'active' | 'inactive'; createdAt: string; shippedAt: string | null }
export type PlannerTask = SyncFields & { projectId: string; versionId: string | null; title: string; done: boolean; doneAt: string | null; due: string; priority: 'low' | 'normal' | 'high'; createdAt: string }
export type PlannerHistory = SyncFields & { at: string; kind: string; text: string; projectId: string | null }
export type PlannerSettings = { theme: 'light' | 'dark' }
export type PlannerStore = { projects: PlannerProject[]; versions: PlannerVersion[]; tasks: PlannerTask[]; history: PlannerHistory[]; theme: 'light' | 'dark'; settings?: PlannerSettings; savedAt: string }
export type EnvelopeKind = 'planner.backup' | 'planner.project' | 'planner.version' | 'planner.tasks'
export type Envelope = { kind: EnvelopeKind; v: 1; exportedAt: string; [key: string]: unknown }

const iso = (value: unknown, fallback: string) => typeof value === 'string' && Number.isFinite(Date.parse(value)) ? new Date(value).toISOString() : fallback
const sync = <T extends { id?: unknown }>(row: T, fallbackId: string, at: string, imported = false): T & SyncFields => ({
  ...row,
  id: typeof row.id === 'string' && row.id ? row.id : fallbackId,
  updated_at: iso((row as SyncFields).updated_at, at),
  deleted_at: imported ? null : ((row as SyncFields).deleted_at === undefined ? null : ((row as SyncFields).deleted_at ?? null)),
  dirty: imported || (row as SyncFields).dirty === true,
})

export function normalizeStore(value: unknown, at = new Date().toISOString()): { store: PlannerStore; changed: boolean } {
  const input = value && typeof value === 'object' ? value as Partial<PlannerStore> : {}
  let changed = false
  const normalize = <T extends { id?: unknown }>(rows: unknown, prefix: string) => (Array.isArray(rows) ? rows : []).map((row, index) => {
    const source = row && typeof row === 'object' ? row as T : {} as T
    const result = sync(source, `${prefix}-${index}-${at}`, at)
    const sourceSync = source as T & Partial<SyncFields>
        if (typeof sourceSync.id !== 'string' || !sourceSync.updated_at || sourceSync.deleted_at === undefined || typeof sourceSync.dirty !== 'boolean') changed = true
    return result
  })
  const projects = normalize<PlannerProject>(input.projects, 'project') as PlannerProject[]
  const versions = normalize<PlannerVersion>(input.versions, 'version').map(version => {
    const legacy = version as PlannerVersion & { active?: boolean }
    const rawStatus = String((legacy as PlannerVersion & { status?: string }).status ?? '')
        const status = legacy.active !== undefined ? (legacy.active ? 'active' : 'inactive') : rawStatus === 'shipped' ? 'inactive' : rawStatus === 'planned' ? 'planning' : (['planning', 'active', 'inactive'].includes(rawStatus) ? rawStatus : 'planning')
    if (legacy.active !== undefined || status !== legacy.status) changed = true
    const { active: _active, ...clean } = legacy
    return { ...clean, status } as PlannerVersion
  }) as PlannerVersion[]
  const tasks = normalize<PlannerTask>(input.tasks, 'task') as PlannerTask[]
  const history = normalize<PlannerHistory>(input.history, 'history') as PlannerHistory[]
  const theme = input.settings?.theme === 'dark' || input.theme === 'dark' ? 'dark' : 'light'
  const store: PlannerStore = { projects, versions, tasks, history: history.slice(0, 800), theme, settings: { theme }, savedAt: typeof input.savedAt === 'string' ? input.savedAt : '' }
  if (!Array.isArray(input.projects) || !Array.isArray(input.versions) || !Array.isArray(input.tasks) || !Array.isArray(input.history) || !input.settings || input.settings.theme !== theme) changed = true
  return { store, changed }
}

const content = (row: Record<string, unknown>) => { const { updated_at: _u, dirty: _dirty, sync_error: _syncError, ...rest } = row; return rest }
export function stampLocalChanges(next: PlannerStore, previous: PlannerStore, at = new Date().toISOString()): PlannerStore {
  for (const table of ['projects', 'versions', 'tasks', 'history'] as const) {
    const oldRows = previous[table] as unknown as Array<Record<string, unknown>>
    const rows = next[table] as unknown as Array<Record<string, unknown>>
    for (const row of rows) {
      const old = oldRows.find(item => item.id === row.id)
      if (!old || JSON.stringify(content(old)) !== JSON.stringify(content(row))) {
        row.updated_at = at
        row.deleted_at = row.deleted_at ?? null
        row.dirty = true
      } else {
        row.updated_at = row.updated_at || old.updated_at || at
        row.deleted_at = row.deleted_at ?? old.deleted_at ?? null
        row.dirty = row.dirty === true || old.dirty === true
      }
    }
  }
  next.settings = { theme: next.theme }
  return next
}

const withSync = (row: Record<string, unknown>) => Object.fromEntries(Object.entries(row).filter(([key, value]) => key !== 'dirty' && value !== undefined))
const exportRows = <T extends object>(rows: T[]) => rows.map(row => withSync(row as Record<string, unknown>))
export const envelope = (kind: EnvelopeKind, payload: Record<string, unknown>, exportedAt = new Date().toISOString()): Envelope => ({ kind, v: 1, exportedAt, ...payload })
export const taskExport = (task: PlannerTask) => withSync({ id: task.id, projectId: task.projectId, versionId: task.versionId, title: task.title, done: task.done, doneAt: task.doneAt, due: task.due, priority: task.priority, createdAt: task.createdAt, updated_at: task.updated_at, deleted_at: task.deleted_at, dirty: task.dirty })
export function projectExport(project: PlannerProject, versions: PlannerVersion[], tasks: PlannerTask[]) {
  const ownVersions = versions.filter(v => v.projectId === project.id && !v.deleted_at)
  const ownTasks = tasks.filter(t => t.projectId === project.id && !t.deleted_at)
  return withSync({ id: project.id, name: project.name, desc: project.desc || '', status: project.status, createdAt: project.createdAt, updated_at: project.updated_at, deleted_at: project.deleted_at, dirty: project.dirty, versions: ownVersions.map(v => withSync({ id: v.id, projectId: v.projectId, name: v.name, goal: v.goal, target: v.target, status: v.status, createdAt: v.createdAt, shippedAt: v.shippedAt, updated_at: v.updated_at, deleted_at: v.deleted_at, dirty: v.dirty, tasks: ownTasks.filter(t => t.versionId === v.id).map(taskExport) })), ...(ownTasks.some(t => !t.versionId) ? { backlog: ownTasks.filter(t => !t.versionId).map(taskExport) } : {}) })
}
export function detectImport(value: unknown): { kind: EnvelopeKind | 'legacy.project' | 'legacy.projects' | 'legacy.bundle' | 'legacy.version' | 'legacy.versions' | 'legacy.tasks' | 'unknown'; payload: unknown } {
  if (Array.isArray(value)) return { kind: value.every(x => typeof x === 'string' || (x && typeof x === 'object' && 'title' in x)) ? 'legacy.tasks' : 'legacy.projects', payload: value }
  if (!value || typeof value !== 'object') return { kind: 'unknown', payload: value }
  const x = value as Record<string, unknown>
  if (x.kind === 'planner.project' && Array.isArray(x.projects)) return { kind: 'planner.project', payload: x.projects }
  if (x.kind === 'planner.version' && Array.isArray(x.versions)) return { kind: 'planner.version', payload: x.versions }
  if (x.kind === 'planner.tasks' && Array.isArray(x.tasks)) return { kind: 'planner.tasks', payload: x.tasks }
  if (x.kind === 'planner.backup' && Array.isArray(x.projects) && Array.isArray(x.versions) && Array.isArray(x.tasks)) return { kind: 'planner.backup', payload: value }
  if (Array.isArray(x.projects) && Array.isArray(x.versions) && Array.isArray(x.tasks)) return { kind: x.kind === 'planner.backup' ? 'planner.backup' : x.kind === 'planner.project' ? 'planner.project' : 'legacy.bundle', payload: value }
  if (Array.isArray(x.versions) && (x.kind === 'planner.project' || typeof x.name === 'string')) return { kind: x.kind === 'planner.project' ? 'planner.project' : 'legacy.project', payload: value }
  if (Array.isArray(x.versions) && x.kind === 'planner.version') return { kind: 'planner.version', payload: value }
  if (Array.isArray(x.versions)) return { kind: 'legacy.versions', payload: x.versions }
  if (Array.isArray(x.tasks) && x.kind === 'planner.tasks') return { kind: 'planner.tasks', payload: value }
  if (typeof x.name === 'string' && ('goal' in x || 'target' in x || 'shippedAt' in x)) return { kind: 'legacy.version', payload: value }
  if (Array.isArray(x.tasks)) return { kind: 'planner.tasks', payload: x.tasks }
  return { kind: 'unknown', payload: value }
}
export const backupExport = (store: PlannerStore) => envelope('planner.backup', { settings: { theme: store.theme }, projects: exportRows(store.projects), versions: exportRows(store.versions), tasks: exportRows(store.tasks), history: exportRows(store.history) })
export const taskListExport = (tasks: PlannerTask[], projectId: string, versionId: string | null) => envelope('planner.tasks', { projectId, versionId, tasks: tasks.filter(t => t.projectId === projectId && t.versionId === versionId && !t.deleted_at).map(taskExport) })
export function importTasks(existing: PlannerTask[], incoming: unknown[], projectId: string, versionId: string | null, at: string, uid: () => string) {
  let updated = 0, added = 0
  const tasks = [...existing]
  for (const raw of incoming) {
    const item = typeof raw === 'string' ? { title: raw } : raw as Record<string, unknown>
    if (!item || typeof item !== 'object') continue
    const title = String(item.title ?? item.name ?? '').trim()
    if (!title) continue
    const old = typeof item.id === 'string' ? tasks.find(t => t.id === item.id) : undefined
    const task: PlannerTask = { ...sync({ id: old?.id || (typeof item.id === 'string' ? item.id : uid()) }, old?.id || (typeof item.id === 'string' ? item.id : uid()), at, true), projectId, versionId, title, done: old ? Boolean(item.done ?? old.done) : Boolean(item.done), doneAt: item.doneAt !== undefined ? (item.doneAt as string | null) : old?.doneAt ?? null, due: String(item.due ?? old?.due ?? ''), priority: (['low', 'normal', 'high'].includes(String(item.priority ?? old?.priority)) ? item.priority ?? old?.priority : 'normal') as PlannerTask['priority'], createdAt: String(item.createdAt ?? old?.createdAt ?? at) }
    if (old) { Object.assign(old, task) ; updated++ } else { tasks.push(task); added++ }
  }
  return { tasks, updated, added }
}
export function transferTask(tasks: PlannerTask[], taskId: string, projectId: string, versionId: string | null, mode: 'copy' | 'move', uid: () => string, at = new Date().toISOString()) {
  const source = tasks.find(t => t.id === taskId)
  if (!source) return { tasks, task: undefined }
  if (mode === 'move') {
    const next = tasks.map(t => t.id === taskId ? { ...t, projectId, versionId, updated_at: at, dirty: true } : t)
    return { tasks: next, task: next.find(t => t.id === taskId) }
  }
  const task: PlannerTask = { ...source, id: uid(), projectId, versionId, done: false, doneAt: null, updated_at: at, deleted_at: null, dirty: true }
  return { tasks: [...tasks, task], task }
}
export function mergeBackup(local: PlannerStore, raw: unknown, replace: boolean, at: string) {
  const x = raw as Partial<PlannerStore> & { settings?: { theme?: 'light' | 'dark' } }
  const base = replace ? { ...local, projects: [], versions: [], tasks: [], history: [] } : { ...local, projects: [...local.projects], versions: [...local.versions], tasks: [...local.tasks], history: [...local.history] }
  const upsert = <T extends { id: string }>(target: T[], incoming: T[] = []) => { for (const item of incoming) { const i = target.findIndex(v => v.id === item.id); const next = sync(item, item.id, at, true); if (i < 0) target.push(next as T); else target[i] = next as T } }
  upsert(base.projects, x.projects); upsert(base.versions, x.versions); upsert(base.tasks, x.tasks)
  for (const entry of x.history || []) { const next = sync(entry, entry.id || `history-${at}`, at, true) as PlannerHistory; const i = base.history.findIndex(h => h.at === entry.at && h.text === entry.text); if (i < 0) base.history.push(next); else base.history[i] = next }
  if (x.settings?.theme === 'light' || x.settings?.theme === 'dark') base.theme = x.settings.theme
  base.settings = { theme: base.theme }; base.savedAt = at
  return base
}
export function importVersions(existing: PlannerVersion[], incoming: Record<string, unknown>[], projectId: string, at: string, uid: () => string) {
  const versions = [...existing]; let updated = 0, added = 0, tasks = 0
  for (const item of incoming) {
    const old = versions.find(v => v.id === item.id) || versions.find(v => v.projectId === projectId && v.name.toLowerCase() === String(item.name ?? '').toLowerCase())
    const id = old?.id || (typeof item.id === 'string' ? item.id : uid())
    const version: PlannerVersion = { ...sync({ id }, id, at, true), projectId, name: String(item.name ?? 'Untitled'), goal: String(item.goal ?? ''), target: String(item.target ?? ''), status: item.active === true ? 'active' : item.active === false ? 'planning' : (['planning', 'active', 'inactive'].includes(String(item.status)) ? item.status : old?.status ?? 'planning') as PlannerVersion['status'], createdAt: old?.createdAt || at, shippedAt: (item.shippedAt as string | null) ?? null }
    if (old) { Object.assign(old, version); updated++ } else { versions.push(version); added++ }
    if (Array.isArray(item.tasks)) tasks += item.tasks.length
  }
  return { versions, updated, added, tasks }
}
