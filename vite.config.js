import { defineConfig } from 'vite';
import vue from '@vitejs/plugin-vue';
import fs from 'node:fs';
import path from 'node:path';

// ---------- local DB ----------
// Progress, settings, collections and the open session live in userdata/kotobako-db.json, so they survive
// restarts of `npm run dev`, a different port and a different browser. The page also keeps a copy in
// localStorage, which is all it has when it is served without this server (a static host).
const DB_DIR = path.resolve('userdata');
const DB_FILE = path.join(DB_DIR, 'kotobako-db.json');

function localDb() {
  const handler = (req, res, next) => {
    if (req.url.split('?')[0] !== '/api/db') return next();
    res.setHeader('Cache-Control', 'no-store');
    if (req.method === 'GET') {
      let data = null;
      try { data = JSON.parse(fs.readFileSync(DB_FILE, 'utf8')); } catch { /* none yet, or unreadable */ }
      res.setHeader('Content-Type', 'application/json');
      res.end(JSON.stringify({ db: 'kotobako', data }));
      return;
    }
    if (req.method === 'POST' || req.method === 'PUT') {
      const chunks = [];
      req.on('data', (c) => chunks.push(c));
      req.on('end', () => {
        try {
          const body = Buffer.concat(chunks).toString('utf8');
          const data = JSON.parse(body);
          if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error('not an object');
          // never let an older copy (another tab, a late request) overwrite newer data
          let cur = null;
          try { cur = JSON.parse(fs.readFileSync(DB_FILE, 'utf8')); } catch { /* none yet */ }
          if (cur && (cur.saved || 0) > (data.saved || 0)) { res.statusCode = 409; res.end('stale'); return; }
          fs.mkdirSync(DB_DIR, { recursive: true });
          if (fs.existsSync(DB_FILE)) fs.copyFileSync(DB_FILE, DB_FILE + '.bak');
          const tmp = DB_FILE + '.tmp';
          fs.writeFileSync(tmp, JSON.stringify(data));
          fs.renameSync(tmp, DB_FILE); // atomic: a crash never leaves half a file
          res.statusCode = 204;
          res.end();
        } catch (e) {
          res.statusCode = 400;
          res.end(String(e.message || e));
        }
      });
      return;
    }
    res.statusCode = 405;
    res.end();
  };
  return {
    name: 'kotobako-local-db',
    configureServer: (server) => { server.middlewares.use(handler); },
    configurePreviewServer: (server) => { server.middlewares.use(handler); },
  };
}

export default defineConfig({
  plugins: [vue(), localDb()],
  server: { open: true, watch: { ignored: ['**/userdata/**'] } },
  // the bundled deck (data/deck.json, N5 + N4 + N3) is ~1.8 MB on its own
  build: { chunkSizeWarningLimit: 2500 },
});
