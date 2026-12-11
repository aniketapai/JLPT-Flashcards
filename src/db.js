// Local database: the dev / preview server keeps everything in userdata/kotobako-db.json (see vite.config.js).
// localStorage holds a copy too, for when the page is served without that server.
// Every save carries a `saved` timestamp; on load the newer of the two copies wins.

const LS_KEY = 'n3fc.v1'; // same key as the old N3-only page, so its progress carries over
const API = '/api/db';

function readLocal() {
  try { return JSON.parse(localStorage.getItem(LS_KEY) || 'null'); } catch { return null; }
}

async function readServer() {
  try {
    const r = await fetch(API, { cache: 'no-store' });
    if (!r.ok || !(r.headers.get('content-type') || '').includes('json')) return { ok: false, data: null };
    const j = await r.json();
    return j && j.db === 'kotobako' ? { ok: true, data: j.data } : { ok: false, data: null };
  } catch {
    return { ok: false, data: null };
  }
}

const local = readLocal();
const server = await readServer();
export const fileDb = server.ok; // true when the data is being written to disk

const newer = (a, b) => ((a?.saved || 0) >= (b?.saved || 0) ? a : b);
/** What was saved last time (settings, stats, collections, session), or {}. */
export const loaded = (server.ok ? newer(server.data, local) : local) || {};

let pending = null;
let timer = null;

async function push(body, keepalive = false) {
  if (!fileDb) return;
  try {
    await fetch(API, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body, keepalive });
  } catch {
    // keepalive requests are capped at 64 KB: retry as a normal one
    if (keepalive) try { await fetch(API, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body }); } catch { /* offline */ }
  }
}

function flush(keepalive = false) {
  clearTimeout(timer);
  timer = null;
  if (pending == null) return;
  const body = pending;
  pending = null;
  push(body, keepalive);
}

/** Save [data] now to localStorage, and to the file a moment later (changes come in bursts). */
export function save(data) {
  const body = JSON.stringify({ ...data, saved: Date.now() });
  try { localStorage.setItem(LS_KEY, body); } catch { /* storage full or blocked */ }
  pending = body;
  clearTimeout(timer);
  timer = setTimeout(flush, 250);
}

// the page is closing or going to the background: write what is left
addEventListener('pagehide', () => flush(true));
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') flush(true); });

// this browser has newer data than the file (progress from before the DB existed, or a write that never
// arrived): copy it over
if (fileDb && local && loaded === local && local !== server.data) save(local);
