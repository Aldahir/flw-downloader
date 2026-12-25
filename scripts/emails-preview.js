// npm run emails:preview   writes every email template, with sample data, to emails-preview/ (open index.html)
import '../server/env.js';
import fs from 'node:fs';
import path from 'node:path';
import { TEMPLATES, SAMPLE, renderEmail } from '../server/email-templates.js';

const dir = path.resolve('emails-preview'); fs.mkdirSync(dir, { recursive: true });
const names = Object.keys(TEMPLATES);
for (const n of names) fs.writeFileSync(path.join(dir, `${n}.html`), renderEmail(n, SAMPLE).html);
fs.writeFileSync(path.join(dir, 'index.html'), `<!doctype html><meta charset="utf-8"><title>Modelos de email</title><body style="font-family:sans-serif;padding:24px"><h1>Modelos de email (${names.length})</h1><ul>${names.map((n) => `<li><a href="${n}.html">${renderEmail(n, SAMPLE).subject}</a> <small>${n}</small></li>`).join('')}</ul>`);
console.log(`${names.length} modelos em ${dir}`);
