// Runs after `ng build` on Vercel: every inline <script> of index.html must be allowed by the CSP of vercel.json.
// If an Angular update changes its inline snippet, the deploy fails here instead of publishing a page without styles.
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

const html = readFileSync('dist/atletico-sucre-web/browser/index.html', 'utf8');
const vercel = JSON.parse(readFileSync('vercel.json', 'utf8'));
const csp = vercel.headers[0].headers.find((h) => h.key === 'Content-Security-Policy').value;
const inline = [...html.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map((m) => m[1]);
const missing = inline
  .map((code) => `'sha256-${createHash('sha256').update(code).digest('base64')}'`)
  .filter((hash) => !csp.includes(hash));

if (missing.length) {
  console.error(`CSP: agrega a script-src de vercel.json: ${missing.join(' ')}`);
  process.exit(1);
}
console.log(`CSP OK (${inline.length} script(s) inline permitidos)`);
