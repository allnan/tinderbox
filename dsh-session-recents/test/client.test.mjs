/**
 * Unit checks for the browser half, run with Node's built-in test runner:
 * `node --test test/` from the project directory.
 *
 * The bundle is authored against the Host's client module loader, so the test
 * evaluates it with a fake `window.__ModuleLoader__` and a fake `react`
 * module, then drives the registered component through its selector hook.
 */
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'

const SOURCE = readFileSync(new URL('../client.js', import.meta.url), 'utf8')

/** Evaluate the bundle and return its plugin exports plus the fake contexts. */
function loadBundle() {
  const registrations = []
  const window = {
    __ModuleLoader__: {
      load(registration) { registrations.push(registration) },
    },
  }
  new Function('window', SOURCE)(window)
  assert.equal(registrations.length, 1, 'bundle registers exactly one factory')
  const registration = registrations[0]

  const fakeReact = {
    createElement(type, props, ...children) { return { type, props, children } },
  }
  const exports = registration.factory((specifier) => {
    assert.equal(specifier, 'react', 'the bundle requires only the baseline React module')
    return fakeReact
  })
  return { registration, exports, fakeReact }
}

/** Call the exported plugin with a recording fake client context. */
function applyPlugin(exports) {
  const locales = []
  const injections = []
  const entries = []
  const list = {
    snapshot: { ids: [], byId: {} },
    getSnapshot() { return this.snapshot },
    subscribe() { return () => {} },
  }
  const ctx = {
    effect(callback) { return callback() },
    locale: {
      register(namespace, dictionaries) {
        locales.push({ namespace, dictionaries })
        return () => {}
      },
    },
    slots: {
      inject(key, callback) {
        injections.push(key)
        callback()
        return () => {}
      },
      register(options, component) {
        entries.push({ options, component })
        return () => {}
      },
    },
    sessions: { list },
  }
  exports.apply(ctx)
  return { locales, injections, entries, list }
}

/** Render the mark for one Session summary and hand back its root element. */
function renderMark(component, state, sessionId) {
  return component({
    sessionId,
    useRecency: (selector) => selector(state),
    t: (key) => `t:${key}`,
  })
}

function stateWith(updatedAt, sessionId = 'session-a') {
  return { ids: [sessionId], byId: { [sessionId]: { updatedAt } } }
}

test('declares the module id, slot registration, and locale namespace', () => {
  const { registration, exports } = loadBundle()
  assert.equal(registration.id, 'dsh-session-recents')
  assert.deepEqual(exports.inject, ['slots', 'locale', 'sessions'])

  const { locales, injections, entries, list } = applyPlugin(exports)
  assert.equal(locales.length, 1)
  assert.equal(locales[0].namespace, 'session.recents')
  assert.deepEqual(Object.keys(locales[0].dictionaries).sort(), ['en', 'zh'])
  for (const dict of Object.values(locales[0].dictionaries)) {
    assert.deepEqual(Object.keys(dict).sort(), ['mark.older', 'mark.today', 'mark.week', 'mark.yesterday'])
  }

  assert.deepEqual(injections, ['sidebar.session.row.leading'])
  assert.equal(entries.length, 1)
  const { options } = entries[0]
  assert.equal(options.name, 'sidebar.session.row.leading')
  assert.equal(options.id, 'session-recents-mark')
  assert.equal(options.order, 10)
  assert.equal(options.locale, 'session.recents')
  assert.deepEqual(Object.keys(options.inject()), ['hooks'])
  assert.equal(options.inject().hooks.recency, list, 'the row hook reads the live Session list')
})

/**
 * Local noon `daysAgo` calendar days back: a stable instant inside one day,
 * unaffected by the time of day the test runs.
 * @param daysAgo - whole local days before today.
 * @returns epoch milliseconds.
 */
function localDay(daysAgo) {
  const date = new Date()
  date.setHours(12, 0, 0, 0)
  date.setDate(date.getDate() - daysAgo)
  return date.getTime()
}

test('marks today, yesterday, this week, and older by hue', () => {
  const { exports } = loadBundle()
  const { entries } = applyPlugin(exports)
  const component = entries[0].component

  const today = renderMark(component, stateWith(localDay(0)), 'session-a')
  assert.equal(today.props['data-session-recents'], 'today')
  assert.equal(today.props.title, 't:mark.today')
  assert.match(today.children[0].props.style.background, /state-success-primary/)
  assert.equal(today.children[1].children[0], 't:mark.today')

  const yesterday = renderMark(component, stateWith(localDay(1)), 'session-a')
  assert.equal(yesterday.props['data-session-recents'], 'yesterday')
  assert.equal(yesterday.props.title, 't:mark.yesterday')
  assert.match(yesterday.children[0].props.style.background, /state-business-primary/)

  const week = renderMark(component, stateWith(localDay(3)), 'session-a')
  assert.equal(week.props['data-session-recents'], 'week')
  assert.equal(week.props.title, 't:mark.week')
  assert.match(week.children[0].props.style.background, /state-done-primary/)

  const older = renderMark(component, stateWith(localDay(10)), 'session-a')
  assert.equal(older.props['data-session-recents'], 'older')
  assert.equal(older.props.title, 't:mark.older')
  assert.match(older.children[0].props.style.background, /label-tertiary/)

  // The rolling window ends after the seventh local day back.
  assert.equal(renderMark(component, stateWith(localDay(7)), 'session-a').props['data-session-recents'], 'week')
  assert.equal(renderMark(component, stateWith(localDay(8)), 'session-a').props['data-session-recents'], 'older')

  // Distinct hues, one fixed shape, no opacity fade: every tier differs by its
  // color token alone, which is what the color-based reading relies on.
  const marks = [today, yesterday, week, older]
  const backgrounds = new Set(marks.map(mark => mark.children[0].props.style.background))
  assert.equal(backgrounds.size, 4)
  const heights = new Set(marks.map(mark => mark.children[0].props.style.height))
  assert.deepEqual([...heights], [14])
  for (const mark of marks) {
    assert.equal(mark.children[0].props.style.opacity, undefined)
  }
})

test('renders nothing for an unknown row and keeps clock skew in today', () => {
  const { exports } = loadBundle()
  const { entries } = applyPlugin(exports)
  const component = entries[0].component

  assert.equal(renderMark(component, { ids: [], byId: {} }, 'session-a'), null)
  assert.equal(renderMark(component, stateWith(0), 'session-a'), null)
  // A Host clock ahead of the browser still lands inside today.
  assert.equal(
    renderMark(component, stateWith(Date.now() + 30 * 1000), 'session-a').props['data-session-recents'],
    'today',
  )
})

test('uses host theme tokens and no Harness client package imports', () => {
  for (const token of [
    '--dsw-alias-state-success-primary',
    '--dsw-alias-state-business-primary',
    '--dsw-alias-state-done-primary',
    '--dsw-alias-label-tertiary',
    '--dsw-alias-brand-primary',
  ]) {
    assert.ok(SOURCE.includes(`var(${token}`), `uses ${token}`)
  }
  assert.doesNotMatch(SOURCE, /@deepseek-ai\//)
  assert.doesNotMatch(SOURCE, /document\.|appendChild/)
  // No literal colors: theme tokens are the only fill source in the UI path.
  assert.doesNotMatch(SOURCE, /#[0-9a-fA-F]{3,8}\b/)
})
