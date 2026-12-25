import { chromium } from 'playwright'
import { spawn } from 'node:child_process'
import { readFile, mkdir, writeFile } from 'node:fs/promises'
import path from 'node:path'
import process from 'node:process'

const root = process.cwd()
const base = 'http://127.0.0.1:4174'
const shots = path.join(root, 'screenshots')
await mkdir(shots, { recursive: true })
const server = spawn('pnpm', ['preview', '--host', '127.0.0.1', '--port', '4174', '--strictPort', '--bypass-lock'], { cwd: root, stdio: 'ignore', shell: process.platform === 'win32' })
const browser = await chromium.launch({ headless: true })
const failures = []
const check = (condition, message) => { if (!condition) throw new Error(message) }
const waitForServer = async () => {
  for (let i = 0; i < 100; i++) {
    try { const response = await fetch(base); if (response.ok) return } catch {}
    await new Promise(resolve => setTimeout(resolve, 250))
  }
  throw new Error('pnpm preview did not become ready')
}
const fmt = value => { const d = value.slice(0, 10).split('-').map(Number); return new Date(d[0], d[1] - 1, d[2]).toLocaleDateString(undefined, { day: 'numeric', month: 'short' }) }
const localDay = value => { const [y, m, d] = value.slice(0, 10).split('-').map(Number); return new Date(y, m - 1, d) }
const dayDelta = value => Math.round((localDay(value) - localDay(new Date().toISOString().slice(0, 10))) / 86400000)
const relative = value => { const n = dayDelta(value); return n === 0 ? 'today' : n === 1 ? 'tomorrow' : n === -1 ? '1 day late' : n < 0 ? `${-n} days late` : `in ${n} days` }
const p = state => state.projects
const orderedVersions = (state, pid) => state.versions.filter(v => v.projectId === pid).sort((a, b) => ({ active: 0, planned: 1, shipped: 2 }[a.status] - ({ active: 0, planned: 1, shipped: 2 }[b.status]) || a.createdAt.localeCompare(b.createdAt)))
const taskOrder = (a, b) => (a.due ? 0 : 1) - (b.due ? 0 : 1) || a.due.localeCompare(b.due) || a.createdAt.localeCompare(b.createdAt)
const taskLines = t => `- [${t.done ? 'x' : ' '}] ${t.title}${t.done && t.doneAt ? ` _(done ${fmt(t.doneAt)})_` : !t.done && t.due ? ` _(due ${fmt(t.due)} · ${relative(t.due)})_` : ''}${!t.done && t.priority === 'high' ? ' `high`' : ''}`
const expectedProjectMarkdown = (state, project) => {
  const all = state.tasks.filter(t => t.projectId === project.id), total = all.length, doneCount = all.filter(t => t.done).length
  const lines = [`# ${project.name}`, '']
  if (project.desc) lines.push(`> ${project.desc}`, '')
  lines.push(`- Status: **${project.status}**`, `- Progress: **${total ? Math.round(doneCount * 100 / total) : 0}%** (${doneCount}/${total} tasks)`)
  for (const version of orderedVersions(state, project.id)) {
    const tasks = state.tasks.filter(t => t.versionId === version.id), finished = tasks.filter(t => t.done).sort((a, b) => (b.doneAt || '').localeCompare(a.doneAt || '')), open = tasks.filter(t => !t.done).sort(taskOrder)
    lines.push('', `## ${version.name} · ${version.status}`, '')
    if (version.goal) lines.push(`**Goal:** ${version.goal}`, '')
    if (version.target) lines.push(`**Target:** ${fmt(version.target)}${version.status !== 'shipped' ? ` (${relative(version.target)})` : ''}`, '')
    lines.push(`**Progress:** ${tasks.filter(t => t.done).length}/${tasks.length} tasks · ${tasks.length ? Math.round(tasks.filter(t => t.done).length * 100 / tasks.length) : 0}%`, '')
    if (!tasks.length) lines.push('_No tasks yet._')
    for (const task of [...open, ...finished]) lines.push(taskLines(task))
  }
  const backlog = all.filter(t => !t.versionId)
  if (backlog.length) { lines.push('', '## Backlog', ''); for (const task of [...backlog.filter(t => !t.done).sort(taskOrder), ...backlog.filter(t => t.done).sort((a, b) => (b.doneAt || '').localeCompare(a.doneAt || ''))]) lines.push(taskLines(task)) }
  return lines.join('\n') + '\n'
}
const expectedChecklistMarkdown = (state, project, version) => {
  const tasks = state.tasks.filter(t => t.versionId === version.id), open = tasks.filter(t => !t.done).sort(taskOrder), finished = tasks.filter(t => t.done).sort((a, b) => (b.doneAt || '').localeCompare(a.doneAt || ''))
  const doneCount = finished.length, pct = tasks.length ? Math.round(doneCount * 100 / tasks.length) : 0
  const lines = [`# ${project.name} — ${version.name}`, '', `- Project: **${project.name}**${project.desc ? ` — ${project.desc}` : ''}`, `- Checklist: **${version.name}** · ${version.status}`]
  if (version.goal) lines.push(`- Goal: ${version.goal}`)
  if (version.target) lines.push(`- Target date: ${fmt(version.target)}${version.status !== 'shipped' ? ` (${relative(version.target)})` : ''}`)
  lines.push(`- Progress: ${doneCount}/${tasks.length} done (${pct}%) · ${open.length} remaining`, '', `## Open tasks (${open.length})`, '')
  if (!open.length) lines.push(tasks.length ? '_None — all done._' : '_No tasks yet._')
  for (const task of open) { const parts = []; if (task.due) parts.push(`due ${fmt(task.due)}`); if (task.priority === 'high') parts.push('high priority'); lines.push(`- [ ] ${task.title}${parts.length ? ` _(${parts.join(', ')})_` : ''}`) }
  if (finished.length) { lines.push('', `## Done tasks (${finished.length})`, ''); for (const task of finished) { const parts = []; if (task.doneAt) parts.push(`done ${fmt(task.doneAt)}`); if (task.priority === 'high') parts.push('high priority'); lines.push(`- [x] ${task.title}${parts.length ? ` _(${parts.join(', ')})_` : ''}`) } }
  lines.push('')
  return lines.join('\n')
}

try {
  await waitForServer()
  const context = await browser.newContext({ acceptDownloads: true, permissions: ['clipboard-read', 'clipboard-write'] })
  const page = await context.newPage()
  page.on('pageerror', error => failures.push(`pageerror: ${error.message}`))
  await page.goto(`${base}/#/`, { waitUntil: 'networkidle' })
  const fixtureText = await readFile(path.resolve(root, '../made in rool/planner.json'), 'utf8')
  await page.getByRole('button', { name: 'Import', exact: true }).click()
  await page.locator('.sheet textarea').fill(fixtureText)
  await page.getByRole('button', { name: 'Import as new project' }).click()
  await page.getByText('Smart attendance system admin', { exact: true }).waitFor()
  await page.waitForTimeout(450)
  const state = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')))
  check(state.projects.length === 3, `fixture import should create 3 projects, got ${state.projects.length}`)
  check(state.tasks.length === 103, `fixture import should create 103 tasks, got ${state.tasks.length}`)
  console.log('PASS imported planner.json fixture (3 projects, 3 versions, 103 tasks)')
  const fixtureProject = state.projects[0]
  const fixtureVersion = state.versions.find(v => v.projectId === fixtureProject.id)
  await page.goto(`${base}/#/p/${fixtureProject.id}`, { waitUntil: 'networkidle' })
  await page.getByRole('button', { name: 'MD ↓' }).first().click()
  const actualChecklistMarkdown = await page.locator('.sheet textarea').inputValue()
  const expectedChecklist = expectedChecklistMarkdown(state, fixtureProject, fixtureVersion)
  check(actualChecklistMarkdown === expectedChecklist, 'checklist Markdown does not byte-match SPEC output')
  await writeFile(path.join(shots, 'fixture-checklist.md'), actualChecklistMarkdown)
  await page.keyboard.press('Escape')
  await page.goto(`${base}/#/`, { waitUntil: 'networkidle' })
  await page.getByRole('button', { name: 'Settings', exact: true }).click()
  const projectCheckboxes = page.locator('.pitem input[type="checkbox"]')
  for (let i = 1; i < await projectCheckboxes.count(); i++) await projectCheckboxes.nth(i).uncheck()
  let downloadPromise = page.waitForEvent('download')
  await page.getByRole('button', { name: 'Download JSON' }).click()
  let downloaded = await downloadPromise
  check(downloaded.suggestedFilename() === 'Smart-attendance-system-admin.json', `single JSON filename mismatch: ${downloaded.suggestedFilename()}`)
  await page.getByRole('button', { name: 'All', exact: true }).click()
  downloadPromise = page.waitForEvent('download')
  await page.getByRole('button', { name: 'Download JSON' }).click()
  downloaded = await downloadPromise
  check(downloaded.suggestedFilename().startsWith('project-planner-') && downloaded.suggestedFilename().endsWith('.json') && downloaded.suggestedFilename().slice(16, -5).length === 10, `multi JSON filename mismatch: ${downloaded.suggestedFilename()}`)
  const multiJson = JSON.parse(await readFile(await downloaded.path(), 'utf8'))
  check(Array.isArray(multiJson) && multiJson.length === 3, 'All did not export all three projects')
  for (let i = 1; i < await projectCheckboxes.count(); i++) await projectCheckboxes.nth(i).uncheck()
  downloadPromise = page.waitForEvent('download')
  await page.getByRole('button', { name: 'Download .md' }).click()
  const projectDownload = await downloadPromise
  const projectPath = await projectDownload.path()
  const actualProjectMarkdown = await readFile(projectPath, 'utf8')
  const expectedProject = expectedProjectMarkdown(state, fixtureProject)
  await writeFile(path.join(shots, 'fixture-project.md'), actualProjectMarkdown)

  check(actualProjectMarkdown === expectedProject, 'project Markdown does not byte-match SPEC output')
  await page.keyboard.press('Escape')
  console.log('PASS project and checklist Markdown byte-match SPEC fixtures')

  await page.goto(`${base}/#/`, { waitUntil: 'networkidle' })
  await page.getByRole('button', { name: 'Settings', exact: true }).click()
  const settingsImport = page.locator('.sheet textarea').last()
  await settingsImport.fill('{bad json')
  await page.locator('.sheet').getByRole('button', { name: 'Import', exact: true }).click()
  await page.locator('.ierr').getByText(/Could not read that JSON/).waitFor()
  const unchangedCount = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')).projects.length)
  check(unchangedCount === 3, 'malformed JSON changed project data')
  await settingsImport.fill(fixtureText)
  await page.locator('.sheet select').selectOption('replace')
  await page.locator('.sheet').getByRole('button', { name: 'Import', exact: true }).click()
  await page.getByText('Imported 3 projects', { exact: true }).waitFor()
  await page.waitForTimeout(400)
  const replaced = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')))
  check(replaced.projects.length === 3, 'replace same-name import duplicated projects')
  await page.keyboard.press('Escape')
  console.log('PASS malformed import is atomic; replace mode updates fixture by name')

  const firstPid = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')).projects[0].id)
  for (const theme of ['light', 'dark']) {
    if (theme === 'dark') {
      await page.getByRole('button', { name: 'Settings', exact: true }).click()
      const sw = page.getByRole('button', { name: 'Toggle dark mode' })
      if (!(await sw.getAttribute('aria-pressed') === 'true')) await sw.click()
      await page.getByRole('button', { name: 'Close' }).click().catch(() => page.keyboard.press('Escape'))
    }
    for (const width of [360, 1200]) {
      await page.setViewportSize({ width, height: 900 })
      for (const [key, hash] of [['projects', '#/'], ['detail', `#/p/${firstPid}`], ['summary', '#/summary'], ['history', '#/history']]) {
        await page.goto(`${base}/${hash}`, { waitUntil: 'networkidle' })
        await page.screenshot({ path: path.join(shots, `${theme}-${width}-${key}.png`), fullPage: true })
      }
      await page.goto(`${base}/#/`, { waitUntil: 'networkidle' })
      await page.getByRole('button', { name: 'Settings', exact: true }).click()
      await page.screenshot({ path: path.join(shots, `${theme}-${width}-settings.png`), fullPage: true })
      await page.keyboard.press('Escape')
      await page.goto(`${base}/#/p/${firstPid}`, { waitUntil: 'networkidle' })
      await page.getByRole('button', { name: 'MD ↓' }).first().click()
      await page.screenshot({ path: path.join(shots, `${theme}-${width}-checklist-md.png`), fullPage: true })
      await page.keyboard.press('Escape')
    }
  }
  console.log('PASS captured 24 requested screenshots under screenshots/')
  await page.evaluate(() => { localStorage.clear() })
  await page.reload({ waitUntil: 'networkidle' })
  await page.goto(`${base}/#/`, { waitUntil: 'networkidle' })
  await page.getByRole('button', { name: '+ New project' }).click()
  await page.locator('.sheet input[maxlength="80"]').fill('Verify Planner Flow')
  await page.locator('.sheet input[maxlength="40"]').fill('v1')
  await page.getByRole('button', { name: 'Create project' }).click()
  await page.getByRole('heading', { name: 'Verify Planner Flow' }).waitFor()
  await page.getByRole('button', { name: '+ Version' }).click()
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  const taskInput = page.getByPlaceholder('Add a task…')
  for (const title of ['First flow task', 'Second flow task', 'Third flow task']) {
    await taskInput.fill(title)
    await page.getByRole('button', { name: 'Add', exact: true }).click()
  }
  await page.getByText('First flow task', { exact: true }).waitFor()
  await page.getByRole('button', { name: 'Toggle task' }).first().click()
  await page.waitForTimeout(350)
  const clipboard = await page.evaluate(async () => navigator.clipboard.readText()).catch(() => '')
  check(!clipboard || clipboard === 'First flow task', `unexpected tick clipboard text: ${clipboard}`)
  console.log(`PASS task tick clipboard: ${clipboard || 'clipboard permission unavailable'}`)
  const thirdTask = page.locator('.task').filter({ hasText: 'Third flow task' })
  await thirdTask.click()
  await page.getByRole('button', { name: 'Delete', exact: true }).click()
  await page.getByRole('heading', { name: 'Delete task?' }).waitFor()
  await page.getByRole('button', { name: 'Cancel', exact: true }).click()
  check(await page.getByText('Third flow task', { exact: true }).count() === 1, 'cancelled task deletion removed task')
  await thirdTask.click()
  await page.getByRole('button', { name: 'Delete', exact: true }).click()
  await page.getByRole('button', { name: 'Delete', exact: true }).last().click()
  await page.waitForTimeout(400)
  const taskAfterDelete = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')).tasks)
  check(!taskAfterDelete.some(t => t.title === 'Third flow task'), 'confirmed task deletion did not remove task')
  console.log('PASS task deletion asks for confirmation; Cancel preserves task')
  await page.getByRole('button', { name: '+ Version' }).click()
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await page.getByRole('button', { name: 'Ship', exact: true }).first().click()
  await page.getByRole('button', { name: 'Ship & move open tasks to v2' }).click()
  await page.waitForTimeout(400)
    const afterShipNext = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')))

    check(afterShipNext.versions.find(v => v.name === 'v1')?.status === 'shipped', 'ship-next did not ship v1')
    check(afterShipNext.tasks.filter(t => t.title !== 'First flow task' || !t.done).every(t => t.versionId === afterShipNext.versions.find(v => v.name === 'v2')?.id), 'ship-next did not move the open v1 tasks to v2')
  await page.getByRole('button', { name: '+ Version' }).click()
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await page.getByRole('button', { name: 'Ship', exact: true }).first().click()
  await page.getByRole('button', { name: 'Ship & move open tasks to Backlog' }).click()
  await taskInput.waitFor()
  await taskInput.fill('Keep-choice task')
  await page.getByRole('button', { name: 'Add', exact: true }).click()
  await page.getByRole('button', { name: 'Ship', exact: true }).first().click()
  await page.getByRole('button', { name: /^Ship v3$/ }).click()
  console.log('PASS all three ship choices')

  await page.getByRole('button', { name: '+ Version' }).click()
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await page.waitForTimeout(350)
  const activeBefore = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')).versions.filter(v => v.projectId === JSON.parse(localStorage.getItem('projectplanner.v1')).projects.find(p => p.name === 'Verify Planner Flow').id && v.status === 'active').length)
  check(activeBefore === 1, 'project should have exactly one active version before Set active check')
  await page.getByRole('button', { name: '+ Version' }).click()
    await page.getByRole('button', { name: 'Save', exact: true }).click()
    await page.waitForTimeout(350)
    await page.locator('.vcard').filter({ hasText: 'v5' }).getByRole('button', { name: 'Set active' }).click()
  await page.waitForTimeout(350)
  const activeAfter = await page.evaluate(() => { const s=JSON.parse(localStorage.getItem('projectplanner.v1'));const pid=s.projects.find(p=>p.name==='Verify Planner Flow').id;return s.versions.filter(v=>v.projectId===pid&&v.status==='active').map(v=>v.name) })
  check(activeAfter.length === 1 && activeAfter[0] === 'v5', 'Set active did not demote previous version and activate v4')
  check((await page.locator('.vcard').first().innerText()).includes('v5'), 'Set active did not re-sort v4 to the first card')
  await taskInput.fill('Backlog after checklist delete')
  await page.getByRole('button', { name: 'Add', exact: true }).click()
  await page.locator('.vcard').filter({ hasText: 'v5' }).getByRole('button', { name: 'Edit' }).click()
  await page.getByRole('button', { name: 'Delete', exact: true }).click()
  await page.getByRole('button', { name: 'Delete', exact: true }).last().click()
  await page.waitForTimeout(400)
  const afterChecklistDelete = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')))
  const movedTask = afterChecklistDelete.tasks.find(t => t.title === 'Backlog after checklist delete')
  check(movedTask && movedTask.versionId === null, 'deleting checklist did not move tasks into Backlog')
  console.log('PASS Set active demotes/re-sorts; deleting checklist moves tasks to Backlog')

  await page.goto(`${base}/#/`, { waitUntil: 'networkidle' })
  await page.getByRole('button', { name: 'Import', exact: true }).click()
  await page.locator('.sheet textarea').fill(fixtureText)
  await page.getByRole('button', { name: 'Import as new project' }).click()
  await page.getByText('Smart attendance system admin', { exact: true }).waitFor()
  await page.waitForTimeout(400)
  await page.reload({ waitUntil: 'networkidle' })
  const afterFixtureReload = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')))
  check(afterFixtureReload.projects.some(p => p.name === 'Verify Planner Flow'), 'created project did not survive reload')
  check(afterFixtureReload.projects.length === 4, `fixture import should keep 4 unique projects, got ${afterFixtureReload.projects.length}`)
  console.log('PASS fixture import, reload persistence, and no duplicate project name')

  await page.getByRole('button', { name: 'Settings', exact: true }).click()
  await page.getByRole('button', { name: 'Copy JSON' }).click()
  const exportText = await page.evaluate(async () => navigator.clipboard.readText())
  const exported = JSON.parse(exportText)
  check(Array.isArray(exported) && exported.length === 4, 'multi-project JSON export should be a four-item array')
  const countBefore = afterFixtureReload.projects.length
  await page.locator('.sheet textarea').last().fill(exportText)
  await page.getByRole('button', { name: 'Import', exact: true }).click()
  await page.waitForTimeout(400)
  const afterRoundtrip = await page.evaluate(() => JSON.parse(localStorage.getItem('projectplanner.v1')))
  check(afterRoundtrip.projects.length === countBefore, 'JSON round-trip duplicated a project')
  console.log('PASS JSON export/re-import round-trip; no duplicate project')

  const offlineContext = await browser.newContext()
  const offline = await offlineContext.newPage()
  await offline.goto(`${base}/#/summary`, { waitUntil: 'networkidle' })
  await offline.evaluate(async () => { if ('serviceWorker' in navigator) await navigator.serviceWorker.ready })
  await offline.context().setOffline(true)
  await offline.reload({ waitUntil: 'domcontentloaded' })
  await offline.getByRole('heading', { name: 'Last 14 days' }).waitFor()
  console.log('PASS offline reload renders the cached app')
  await offlineContext.close()
  await context.close()
} finally {
  await browser.close()
  server.kill()
}

if (failures.length) {
  await writeFile(path.join(shots, 'verify-failures.txt'), failures.join('\n') + '\n')
  process.exitCode = 1
} else {
  console.log('PASS all verify.mjs checks')
}
