import type { PlannerStore } from './planner'

export type SyncTable = 'projects' | 'versions' | 'tasks' | 'history'
export type SyncRow = Record<string, unknown>
export type AuthSession = { token: string; exp: number; sub: string; email?: string }
export type SyncResult = { store: PlannerStore; serverTime: string; pushed: number; pulled: number }
export type StorageLike = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>
export type FetchLike = typeof fetch

const AUTH_KEY = 'projectplanner.auth.v1'
const cursorKey = (sub: string) => `projectplanner.sync.${sub}`
const syncErrorsKey = (sub: string) => `projectplanner.sync_error.${sub}`
const tables: SyncTable[] = ['projects', 'versions', 'tasks', 'history']
const epoch = '1970-01-01T00:00:00.000Z'

const storage = (): StorageLike => window.localStorage
const clean = (row: Record<string, unknown>) => Object.fromEntries(Object.entries(row).filter(([key]) => key !== 'dirty' && key !== 'sync_error' && key !== 'undefined'))

export function toServerRow(table: SyncTable, row: SyncRow): SyncRow {
  if (table === 'projects') return clean({ id: row.id, user_id: undefined, name: row.name, desc: row.desc, status: row.status, created_at: row.createdAt, updated_at: row.updated_at, deleted_at: row.deleted_at })
  if (table === 'versions') return clean({ id: row.id, user_id: undefined, project_id: row.projectId, name: row.name, goal: row.goal, target: row.target, status: row.status, shipped_at: row.shippedAt, created_at: row.createdAt, updated_at: row.updated_at, deleted_at: row.deleted_at })
  if (table === 'tasks') return clean({ id: row.id, user_id: undefined, project_id: row.projectId, version_id: row.versionId, title: row.title, done: row.done, done_at: row.doneAt, due: row.due, priority: row.priority, created_at: row.createdAt, position: row.position, updated_at: row.updated_at, deleted_at: row.deleted_at })
  return clean({ id: row.id, user_id: undefined, project_id: row.projectId, at: row.at, kind: row.kind, text: row.text, deleted_at: row.deleted_at, updated_at: row.updated_at })
}

export function fromServerRow(table: SyncTable, row: SyncRow): SyncRow {
  const base = { ...row, dirty: false }
  if (table === 'projects') return { ...base, createdAt: row.created_at, updated_at: row.updated_at, deleted_at: row.deleted_at ?? null }
  if (table === 'versions') return { ...base, projectId: row.project_id, shippedAt: row.shipped_at ?? null, createdAt: row.created_at ?? row.updated_at, updated_at: row.updated_at, deleted_at: row.deleted_at ?? null }
  if (table === 'tasks') return { ...base, projectId: row.project_id, versionId: row.version_id ?? null, doneAt: row.done_at ?? null, createdAt: row.created_at, updated_at: row.updated_at, deleted_at: row.deleted_at ?? null }
  return { ...base, projectId: row.project_id ?? null, updated_at: row.updated_at, deleted_at: row.deleted_at ?? null }
}

function decodePayload(token: string): Record<string, unknown> {
  const part = token.split('.')[1]
  if (!part) throw new Error('Invalid Google ID token')
  const value = atob(part.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(part.length / 4) * 4, '='))
  return JSON.parse(value) as Record<string, unknown>
}

export function sessionFromToken(token: string): AuthSession {
  const payload = decodePayload(token)
  const exp = Number(payload.exp)
  const sub = String(payload.sub || '')
  if (!sub || !Number.isFinite(exp) || exp * 1000 <= Date.now()) throw new Error('Google token has no valid or active identity')
  return { token, exp, sub, email: typeof payload.email === 'string' ? payload.email : undefined }
}

export function readSession(store: StorageLike = storage()): AuthSession | null {
  try {
    const value = JSON.parse(store.getItem(AUTH_KEY) || 'null') as AuthSession | null
    return value && value.token && value.exp * 1000 > Date.now() ? value : null
  } catch { return null }
}

export function saveSession(token: string, store: StorageLike = storage()): AuthSession {
  const session = sessionFromToken(token)
  store.setItem(AUTH_KEY, JSON.stringify(session))
  return session
}

export function clearSession(store: StorageLike = storage()): void {
  store.removeItem(AUTH_KEY)
}


function getCursor(sub: string, store: StorageLike): string {
  return store.getItem(cursorKey(sub)) || epoch
}
function setCursor(sub: string, value: string, store: StorageLike): void {
  store.setItem(cursorKey(sub), value)
}

type SyncRejected = Error & { status?: number; table?: SyncTable; id?: string }

async function json<T>(response: Response): Promise<T> {
  if (!response.ok) {
    let body: { error?: unknown; table?: unknown; id?: unknown } = {}
    try { body = await response.json() as typeof body } catch { /* Preserve the HTTP status when the body is not JSON. */ }
    const error = new Error(`${response.status}${typeof body.error === 'string' && body.error ? `: ${body.error}` : ''}`) as SyncRejected
    error.status = response.status
    if (response.status === 403 && typeof body.table === 'string' && tables.includes(body.table as SyncTable) && typeof body.id === 'string') {
      error.table = body.table as SyncTable
      error.id = body.id
      error.message = `${error.table} ${error.id} not accepted`
    }
    throw error
  }
  return response.json() as Promise<T>
}

function rowsOf(store: PlannerStore, table: SyncTable): SyncRow[] {
  return store[table] as unknown as SyncRow[]
}

function rejectedRows(sub: string, saved: StorageLike): Set<string> {
  try { return new Set(JSON.parse(saved.getItem(syncErrorsKey(sub)) || '[]') as string[]) } catch { return new Set() }
}

function saveRejectedRows(sub: string, saved: StorageLike, rejected: Set<string>): void {
  saved.setItem(syncErrorsKey(sub), JSON.stringify([...rejected]))
}

export function clearSyncErrors(sub: string, saved: StorageLike = storage()): void {
  saved.removeItem(syncErrorsKey(sub))
}

function mergeEcho(store: PlannerStore, table: SyncTable, rows: SyncRow[]): number {
  let count = 0
  const local = rowsOf(store, table)
  for (const raw of rows) {
    const echoed = fromServerRow(table, raw)
    const row = local.find(item => item.id === echoed.id)
    if (row && row.updated_at === echoed.updated_at) {
      row.dirty = false
      count++
    }
  }
  return count
}

function mergePull(store: PlannerStore, table: SyncTable, rows: SyncRow[]): number {
  let count = 0
  const local = rowsOf(store, table)
  for (const raw of rows) {
    const incoming = fromServerRow(table, raw)
    const index = local.findIndex(item => item.id === incoming.id)
    if (index >= 0 && local[index].dirty) continue
    if (index >= 0) local[index] = incoming
    else local.push(incoming)
    count++
  }
  return count
}

export async function syncStore(
  input: PlannerStore,
  session: AuthSession,
  baseUrl: string,
  options: { fetch?: FetchLike; storage?: StorageLike } = {},
): Promise<SyncResult> {
  const request = options.fetch ?? fetch
  const store = structuredClone(input) as PlannerStore
  const saved = options.storage ?? storage()
  const headers = { Authorization: `Bearer ${session.token}`, 'Content-Type': 'application/json' }
  const rejected = rejectedRows(session.sub, saved)
  let pushed = 0
  const pending = (table: SyncTable) => rowsOf(store, table).filter(row => row.dirty && !row.sync_error && !rejected.has(`${table}:${String(row.id)}`))
  const parentIds = new Set<string>()
  for (const table of ['versions', 'tasks', 'history'] as const) {
    for (const row of pending(table)) if (typeof row.projectId === 'string') parentIds.add(row.projectId)
  }
  const projectRows = rowsOf(store, 'projects').filter(row =>
    !rejected.has(`projects:${String(row.id)}`) && (row.dirty || parentIds.has(String(row.id))),
  )
  const rowsToPush: Record<SyncTable, SyncRow[]> = {
    projects: projectRows,
    versions: pending('versions'),
    tasks: pending('tasks'),
    history: pending('history'),
  }

  for (const table of tables) {
    const rows = rowsToPush[table]
    for (let offset = 0; offset < rows.length; offset += 200) {
      const chunk = rows.slice(offset, offset + 200)
      const response = await request(`${baseUrl}/api/sync`, {
        method: 'POST',
        headers,
        body: JSON.stringify({ changes: {
          projects: table === 'projects' ? chunk.map(row => toServerRow(table, row)) : [],
          versions: table === 'versions' ? chunk.map(row => toServerRow(table, row)) : [],
          tasks: table === 'tasks' ? chunk.map(row => toServerRow(table, row)) : [],
          history: table === 'history' ? chunk.map(row => toServerRow(table, row)) : [],
        } }),
      })
      try {
        const payload = await json<{ projects?: SyncRow[]; versions?: SyncRow[]; tasks?: SyncRow[]; history?: SyncRow[] }>(response)
        pushed += mergeEcho(store, table, payload[table] || [])
      } catch (error) {
        const rejectedError = error as SyncRejected
        if (rejectedError.status === 403 && rejectedError.table && rejectedError.id) {
          rejected.add(`${rejectedError.table}:${rejectedError.id}`)
          saveRejectedRows(session.sub, saved, rejected)
        }
        throw error
      }
    }
  }

  const since = getCursor(session.sub, saved)
  const pullResponse = await request(`${baseUrl}/api/sync?since=${encodeURIComponent(since)}`, { headers: { Authorization: `Bearer ${session.token}` } })
  const pulledPayload = await json<{ serverTime: string; projects?: SyncRow[]; versions?: SyncRow[]; tasks?: SyncRow[]; history?: SyncRow[] }>(pullResponse)
  let pulled = 0
  for (const table of tables) pulled += mergePull(store, table, pulledPayload[table] || [])
  setCursor(session.sub, pulledPayload.serverTime, saved)
  return { store, serverTime: pulledPayload.serverTime, pushed, pulled }
}

type GoogleAccounts = { id: { initialize: (options: { client_id: string; callback: (response: { credential: string }) => void; ux_mode: 'popup' }) => void; renderButton: (element: HTMLElement, options: Record<string, string>) => void } }

declare global { interface Window { google?: { accounts: GoogleAccounts } } }

export async function loadGoogleIdentity(): Promise<GoogleAccounts> {
  if (window.google?.accounts) return window.google.accounts
  await new Promise<void>((resolve, reject) => {
    const existing = document.querySelector('script[data-google-identity]')
    if (existing) { existing.addEventListener('load', () => resolve()); existing.addEventListener('error', () => reject(new Error('Could not load Google sign-in'))); return }
    const script = document.createElement('script')
    script.src = 'https://accounts.google.com/gsi/client'
    script.async = true
    script.defer = true
    script.dataset.googleIdentity = 'true'
    script.onload = () => resolve()
    script.onerror = () => reject(new Error('Could not load Google sign-in'))
    document.head.appendChild(script)
  })
  if (!window.google?.accounts) throw new Error('Google sign-in is unavailable')
  return window.google.accounts
}

export function clearSyncCursor(sub: string, store: StorageLike = storage()): void { store.removeItem(cursorKey(sub)) }
