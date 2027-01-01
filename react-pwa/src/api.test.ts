import { expect, it, vi } from 'vitest'
import { readSession, saveSession, syncStore, type StorageLike } from './api'
import type { PlannerStore } from './planner'

const store = (): PlannerStore => ({
  projects: [{ id: 'p1', name: 'Local', desc: '', status: 'active', createdAt: '2025-01-01T00:00:00.000Z', updated_at: '2025-01-01T00:00:00.000Z', deleted_at: null, dirty: true }],
  versions: [],
  tasks: [],
  history: [],
  theme: 'light',
  settings: { theme: 'light' },
  savedAt: '',
})

function memoryStorage(): StorageLike {
  const values = new Map<string, string>()
  return { getItem: key => values.get(key) ?? null, setItem: (key, value) => void values.set(key, value), removeItem: key => void values.delete(key) }
}
function response(body: unknown, status = 200): Response { return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } }) }
const session = { token: 'token', exp: Math.floor(Date.now() / 1000) + 3600, sub: 'user-a', email: 'a@example.com' }
const jwt = (payload: Record<string, unknown>) => `header.${btoa(JSON.stringify(payload)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')}.signature`

it('stores a popup GIS callback credential and exposes the account email immediately', () => {
  const saved = memoryStorage()
  const callback = (credential: string) => saveSession(credential, saved)
  callback(jwt({ sub: 'popup-user', email: 'popup@example.com', exp: Math.floor(Date.now() / 1000) + 3600 }))
  expect(readSession(saved)).toMatchObject({ sub: 'popup-user', email: 'popup@example.com' })
})

it('posts dirty rows without dirty and clears rows echoed by the server', async () => {
  const requests: Array<{ url: string; init?: RequestInit }> = []
  const request = vi.fn(async (url: string, init?: RequestInit) => {
    requests.push({ url, init })
    if (init?.method === 'POST') return response({ projects: [{ id: 'p1', name: 'Local', desc: '', status: 'active', created_at: '2025-01-01T00:00:00.000Z', updated_at: '2025-01-01T00:00:00.000Z', deleted_at: null }], versions: [], tasks: [], history: [] })
    return response({ serverTime: '2025-01-02T00:00:00.000Z', projects: [], versions: [], tasks: [], history: [] })
  }) as unknown as typeof fetch
  const result = await syncStore(store(), session, 'https://sync.example', { fetch: request, storage: memoryStorage() })
  const post = requests.find(item => item.init?.method === 'POST')!
  expect(post.init?.body).not.toContain('dirty')
  expect(result.store.projects[0].dirty).toBe(false)
})

it('pulls clean rows and stores the cursor', async () => {
  const saved = memoryStorage()
  const request = vi.fn(async (url: string, init?: RequestInit) => {
    expect(init?.headers).toMatchObject({ Authorization: 'Bearer token' })
    if (init?.method === 'POST') return response({ projects: [], versions: [], tasks: [], history: [] })
    expect(url).toContain('since=1970-01-01T00%3A00%3A00.000Z')
    return response({ serverTime: '2025-02-01T00:00:00.000Z', projects: [{ id: 'remote', name: 'Remote', desc: '', status: 'active', created_at: '2025-02-01T00:00:00.000Z', updated_at: '2025-02-01T00:00:00.000Z', deleted_at: null }], versions: [{ id: 'v-remote', project_id: 'remote', name: 'v1', goal: '', target: '', status: 'active', shipped_at: null, created_at: '2024-12-01T00:00:00.000Z', updated_at: '2025-02-01T00:00:00.000Z', deleted_at: null }], tasks: [], history: [] })
  }) as unknown as typeof fetch
  const result = await syncStore({ ...store(), projects: [] }, session, 'https://sync.example', { fetch: request, storage: saved })
  expect(result.store.projects).toEqual([expect.objectContaining({ id: 'remote', name: 'Remote', dirty: false })])
    expect(result.store.versions).toEqual([expect.objectContaining({ id: 'v-remote', createdAt: '2024-12-01T00:00:00.000Z', dirty: false })])
  expect(saved.getItem('projectplanner.sync.user-a')).toBe('2025-02-01T00:00:00.000Z')
})

it('keeps a local dirty row when the pull has the same id', async () => {
  const request = vi.fn(async (_url: string, init?: RequestInit) => init?.method === 'POST'
    ? response({ projects: [], versions: [], tasks: [], history: [] })
    : response({ serverTime: '2025-02-02T00:00:00.000Z', projects: [{ id: 'p1', name: 'Remote change', desc: '', status: 'active', updated_at: '2025-02-02T00:00:00.000Z', deleted_at: null }], versions: [], tasks: [], history: [] })) as unknown as typeof fetch
  const result = await syncStore(store(), session, 'https://sync.example', { fetch: request, storage: memoryStorage() })
  expect(result.store.projects[0]).toMatchObject({ name: 'Local', dirty: true })
})

it('keeps sync cursors separate for each user', async () => {
  const saved = memoryStorage()
  const urls: string[] = []
  const request = vi.fn(async (url: string, init?: RequestInit) => {
    urls.push(url)
    return init?.method === 'POST' ? response({ projects: [], versions: [], tasks: [], history: [] }) : response({ serverTime: '2025-03-01T00:00:00.000Z', projects: [], versions: [], tasks: [], history: [] })
  }) as unknown as typeof fetch
  await syncStore({ ...store(), projects: [] }, session, 'https://sync.example', { fetch: request, storage: saved })
  await syncStore({ ...store(), projects: [] }, { ...session, sub: 'user-b' }, 'https://sync.example', { fetch: request, storage: saved })
  expect(urls.find(url => url.includes('user-b'))).toBeUndefined()
  expect(urls.filter(url => url.includes('/api/sync?since=')).at(-1)).toContain('since=1970-01-01T00%3A00%3A00.000Z')
})

it('reports a 403 error with its status and leaves the last-synced cursor unchanged', async () => {
  const saved = memoryStorage()
  saved.setItem('projectplanner.sync.user-a', '2025-03-01T00:00:00.000Z')
  const request = vi.fn(async () => response({ error: 'Forbidden' }, 403)) as unknown as typeof fetch
  await expect(syncStore(store(), session, 'https://sync.example', { fetch: request, storage: saved })).rejects.toThrow('403: Forbidden')
  expect(saved.getItem('projectplanner.sync.user-a')).toBe('2025-03-01T00:00:00.000Z')
})

it('posts projects before versions before tasks before history', async () => {
  const base = store()
  const state: PlannerStore = {
    ...base,
    projects: [{ ...base.projects[0], dirty: true }],
    versions: [{ id: 'v1', projectId: 'p1', name: 'v1', goal: '', target: '', status: 'active', createdAt: '2025-01-01T00:00:00.000Z', shippedAt: null, updated_at: '2025-01-01T00:00:00.000Z', deleted_at: null, dirty: true }],
    tasks: [{ id: 't1', projectId: 'p1', versionId: 'v1', title: 'Task', done: false, doneAt: null, due: '', priority: 'normal', createdAt: '2025-01-01T00:00:00.000Z', updated_at: '2025-01-01T00:00:00.000Z', deleted_at: null, dirty: true }],
    history: [{ id: 'h1', at: '2025-01-01T00:00:00.000Z', kind: 'task', text: 'Task', projectId: 'p1', updated_at: '2025-01-01T00:00:00.000Z', deleted_at: null, dirty: true }],
  }
  const order: string[] = []
  const request = vi.fn(async (_url: string, init?: RequestInit) => {
    if (init?.method === 'POST') {
      const changes = JSON.parse(String(init.body)).changes as Record<string, unknown[]>
      order.push(['projects', 'versions', 'tasks', 'history'].find(table => changes[table].length > 0)!)
      return response({ projects: changes.projects, versions: changes.versions, tasks: changes.tasks, history: changes.history })
    }
    order.push('pull')
    return response({ serverTime: '2025-01-02T00:00:00.000Z', projects: [], versions: [], tasks: [], history: [] })
  }) as unknown as typeof fetch
  await syncStore(state, session, 'https://sync.example', { fetch: request, storage: memoryStorage() })
  expect(order).toEqual(['projects', 'versions', 'tasks', 'history', 'pull'])
})

it('persists a structured 403 row marker and skips it on the next cycle', async () => {
  const saved = memoryStorage()
  const state: PlannerStore = {
    ...store(),
    tasks: [{ id: 't1', projectId: 'p1', versionId: null, title: 'Rejected', done: false, doneAt: null, due: '', priority: 'normal', createdAt: '2025-01-01T00:00:00.000Z', updated_at: '2025-01-01T00:00:00.000Z', deleted_at: null, dirty: true }],
  }
  const taskPayloads: unknown[][] = []
  const request = vi.fn(async (_url: string, init?: RequestInit) => {
    if (init?.method !== 'POST') return response({ serverTime: '2025-01-02T00:00:00.000Z', projects: [], versions: [], tasks: [], history: [] })
    const changes = JSON.parse(String(init.body)).changes as Record<string, unknown[]>
    if (changes.tasks.length) { taskPayloads.push(changes.tasks); return response({ error: 'Row references a project not owned by the caller', table: 'tasks', id: 't1' }, 403) }
    return response({ projects: changes.projects, versions: [], tasks: [], history: [] })
  }) as unknown as typeof fetch
  await expect(syncStore(state, session, 'https://sync.example', { fetch: request, storage: saved })).rejects.toThrow('tasks t1 not accepted')
  expect(saved.getItem('projectplanner.sync_error.user-a')).toContain('tasks:t1')
  await syncStore(state, session, 'https://sync.example', { fetch: request, storage: saved })
  expect(taskPayloads).toHaveLength(1)
  expect(taskPayloads[0]).toHaveLength(1)
})

it('leaves dirty rows dirty when a POST fails', async () => {
  const request = vi.fn(async (_url: string, init?: RequestInit) => {
    if (init?.method === 'POST') throw new Error('offline')
    return response({ serverTime: '2025-03-01T00:00:00.000Z', projects: [], versions: [], tasks: [], history: [] })
  }) as unknown as typeof fetch
  await expect(syncStore(store(), session, 'https://sync.example', { fetch: request, storage: memoryStorage() })).rejects.toThrow('offline')
  expect(store().projects[0].dirty).toBe(true)
})
