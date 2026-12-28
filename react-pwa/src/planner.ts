export type PlannerProject = { id: string; name: string; desc: string; status: 'active' | 'paused' | 'done'; createdAt: string }
export type PlannerVersion = { id: string; projectId: string; name: string; goal: string; target: string; status: 'planned' | 'active' | 'shipped'; createdAt: string; shippedAt: string | null }
export type PlannerTask = { id: string; projectId: string; versionId: string | null; title: string; done: boolean; doneAt: string | null; due: string; priority: 'low' | 'normal' | 'high'; createdAt: string }
export type PlannerHistory = { at: string; kind: string; text: string; projectId: string | null }
export type PlannerStore = { projects: PlannerProject[]; versions: PlannerVersion[]; tasks: PlannerTask[]; history: PlannerHistory[]; theme: 'light' | 'dark'; savedAt: string }
export type EnvelopeKind = 'planner.backup' | 'planner.project' | 'planner.version' | 'planner.tasks'
export type Envelope = { kind: EnvelopeKind; v: 1; exportedAt: string; [key: string]: unknown }
export const envelope = (kind: EnvelopeKind, payload: Record<string, unknown>, exportedAt = new Date().toISOString()): Envelope => ({ kind, v: 1, exportedAt, ...payload })
export const taskExport = (task: PlannerTask) => ({ id: task.id, projectId: task.projectId, versionId: task.versionId, title: task.title, done: task.done, doneAt: task.doneAt, due: task.due, priority: task.priority, createdAt: task.createdAt })
export function projectExport(project: PlannerProject, versions: PlannerVersion[], tasks: PlannerTask[]) {
  const ownVersions = versions.filter(v => v.projectId === project.id)
  const ownTasks = tasks.filter(t => t.projectId === project.id)
  return { id: project.id, name: project.name, desc: project.desc || '', status: project.status, createdAt: project.createdAt, versions: ownVersions.map(v => ({ id: v.id, projectId: v.projectId, name: v.name, goal: v.goal, target: v.target, status: v.status, createdAt: v.createdAt, shippedAt: v.shippedAt, tasks: ownTasks.filter(t => t.versionId === v.id).map(taskExport) })), ...(ownTasks.some(t => !t.versionId) ? { backlog: ownTasks.filter(t => !t.versionId).map(taskExport) } : {}) }
}
export function detectImport(value: unknown): { kind: EnvelopeKind | 'legacy.project' | 'legacy.projects' | 'legacy.bundle' | 'legacy.version' | 'legacy.versions' | 'legacy.tasks' | 'unknown'; payload: unknown } {
  if (Array.isArray(value)) return { kind: value.every(x => typeof x === 'string' || (x && typeof x === 'object' && 'title' in x)) ? 'legacy.tasks' : 'legacy.projects', payload: value }
  if (!value || typeof value !== 'object') return { kind: 'unknown', payload: value }
  const x = value as Record<string, unknown>
  if (x.kind === 'planner.project' && Array.isArray(x.projects)) return { kind: 'planner.project', payload: x.projects }
  if (x.kind === 'planner.version' && Array.isArray(x.versions)) return { kind: 'planner.version', payload: x.versions }
  if (x.kind === 'planner.tasks' && Array.isArray(x.tasks)) return { kind: 'planner.tasks', payload: x.tasks }
  if (x.kind === 'planner.backup' && Array.isArray(x.projects) && Array.isArray(x.versions) && Array.isArray(x.tasks)) return { kind: 'planner.backup', payload: value }
  if (Array.isArray(x.projects) && Array.isArray(x.versions) && Array.isArray(x.tasks)) {
    return { kind: x.kind === 'planner.backup' ? 'planner.backup' : x.kind === 'planner.project' ? 'planner.project' : 'legacy.bundle', payload: value }
  }
  if (Array.isArray(x.versions) && (x.kind === 'planner.project' || typeof x.name === 'string')) return { kind: x.kind === 'planner.project' ? 'planner.project' : 'legacy.project', payload: value }
  if (Array.isArray(x.versions) && x.kind === 'planner.version') return { kind: 'planner.version', payload: value }
  if (Array.isArray(x.versions)) return { kind: 'legacy.versions', payload: x.versions }
  if (Array.isArray(x.tasks) && x.kind === 'planner.tasks') return { kind: 'planner.tasks', payload: value }
  if (typeof x.name === 'string' && ('goal' in x || 'target' in x || 'shippedAt' in x)) return { kind: 'legacy.version', payload: value }
  if (Array.isArray(x.tasks)) return { kind: 'planner.tasks', payload: x.tasks }
  return { kind: 'unknown', payload: value }
}
export const backupExport = (store: PlannerStore) => envelope('planner.backup', { settings: { theme: store.theme }, projects: store.projects, versions: store.versions, tasks: store.tasks, history: store.history })
export const taskListExport = (tasks: PlannerTask[], projectId: string, versionId: string | null) => envelope('planner.tasks', { projectId, versionId, tasks: tasks.filter(t => t.projectId === projectId && t.versionId === versionId).map(taskExport) })
export function importTasks(existing: PlannerTask[], incoming: unknown[], projectId: string, versionId: string | null, now: string, uid: () => string) {
  let updated = 0, added = 0
  const tasks = [...existing]
  for (const raw of incoming) {
    const item = typeof raw === 'string' ? { title: raw } : raw as Record<string, unknown>
    if (!item || typeof item !== 'object') continue
    const title = String(item.title ?? item.name ?? '').trim()
    if (!title) continue
    const old = typeof item.id === 'string' ? tasks.find(t => t.id === item.id) : undefined
    const task: PlannerTask = { id: old?.id || (typeof item.id === 'string' ? item.id : uid()), projectId, versionId, title, done: old ? Boolean(item.done ?? old.done) : Boolean(item.done), doneAt: item.doneAt !== undefined ? (item.doneAt as string | null) : old?.doneAt ?? null, due: String(item.due ?? old?.due ?? ''), priority: (['low','normal','high'].includes(String(item.priority ?? old?.priority)) ? item.priority ?? old?.priority : 'normal') as PlannerTask['priority'], createdAt: String(item.createdAt ?? old?.createdAt ?? now) }
    if (old) { Object.assign(old, task); updated++ } else { tasks.push(task); added++ }
  }
  return { tasks, updated, added }
}
export function transferTask(tasks: PlannerTask[], taskId: string, projectId: string, versionId: string | null, mode: 'copy' | 'move', uid: () => string) {
  const source = tasks.find(t => t.id === taskId)
  if (!source) return { tasks, task: undefined }
  if (mode === 'move') {
    const next = tasks.map(t => t.id === taskId ? { ...t, projectId, versionId } : t)
    return { tasks: next, task: next.find(t => t.id === taskId) }
  }
  const task: PlannerTask = { ...source, id: uid(), projectId, versionId, done: false, doneAt: null }
  return { tasks: [...tasks, task], task }
}
export function mergeBackup(local: PlannerStore, raw: unknown, replace: boolean, now: string) {
  const x = raw as Partial<PlannerStore> & { settings?: { theme?: 'light' | 'dark' } }
  const base = replace ? { ...local, projects: [], versions: [], tasks: [], history: [] } : { ...local, projects: [...local.projects], versions: [...local.versions], tasks: [...local.tasks], history: [...local.history] }
  const upsert = <T extends { id: string }>(target: T[], incoming: T[] = []) => { for (const item of incoming) { const i = target.findIndex(v => v.id === item.id); if (i < 0) target.push(item); else target[i] = item } }
  upsert(base.projects, x.projects); upsert(base.versions, x.versions); upsert(base.tasks, x.tasks)
  for (const entry of x.history || []) { const i = base.history.findIndex(h => h.at === entry.at && h.text === entry.text); if (i < 0) base.history.push(entry); else base.history[i] = entry }
  if (x.settings?.theme === 'light' || x.settings?.theme === 'dark') base.theme = x.settings.theme
  base.savedAt = now
  return base
}
export function importVersions(existing: PlannerVersion[], incoming: Record<string, unknown>[], projectId: string, now: string, uid: () => string) {
  const versions = [...existing]; let updated = 0, added = 0, tasks = 0
  for (const item of incoming) {
    const old = versions.find(v => v.id === item.id) || versions.find(v => v.projectId === projectId && v.name.toLowerCase() === String(item.name ?? '').toLowerCase())
    const version: PlannerVersion = { id: old?.id || uid(), projectId, name: String(item.name ?? 'Untitled'), goal: String(item.goal ?? ''), target: String(item.target ?? ''), status: (['planned','active','shipped'].includes(String(item.status)) ? item.status : old?.status ?? 'planned') as PlannerVersion['status'], createdAt: old?.createdAt || now, shippedAt: (item.shippedAt as string | null) ?? null }
    if (old) { Object.assign(old, version); updated++ } else { versions.push(version); added++ }
    if (Array.isArray(item.tasks)) tasks += item.tasks.length
  }
  return { versions, updated, added, tasks }
}
