import { h, icon, fill } from '../lib/dom.js';
import { api, getToken } from '../lib/api.js';
import { store } from '../lib/store.js';
import { toast } from '../lib/toast.js';
import { openAuth } from '../components/auth-dialog.js';
import { SessionList } from '../components/account-security.js';

const ROUTES = [
  ['POST', '/api/auth/login', 'Entrar e receber a chave'],
  ['POST', '/api/info', 'Dados e qualidades de um link'],
  ['POST', '/api/download', 'Pedir um download {url, mode, height}'],
  ['GET', '/api/progress/{id}', 'Acompanhar o progresso'],
  ['GET', '/api/file/{id}', 'Buscar o ficheiro'],
  ['GET', '/api/v1/videos', 'Listar os teus downloads'],
  ['DELETE', '/api/videos/{id}', 'Cancelar ou apagar'],
  ['POST', '/api/convert/mp3', 'Converter para MP3'],
  ['GET', '/api/qrcode?url=…', 'Gerar um código QR (png ou svg)'],
];

export function ApiPage(ctx) {
  const box = h('div', {});
  // Uma chave nova, só para usar nos programas da pessoa: entrar outra vez cria-a.
  function draw() {
    if (!store.user) return fill(box, h('div', { class: 'card' }, h('h2', {}, 'As tuas chaves de API'), h('p', { class: 'mut' }, 'Cria uma conta grátis para teres uma chave.'), h('button', { class: 'btn', onclick: () => openAuth('register') }, icon('key-round'), 'Criar conta e obter chave')));
    const label = h('input', { class: 'input', placeholder: 'Nome da chave (ex.: o meu site)', maxlength: 40, required: true, 'aria-label': 'Nome da chave', style: 'flex:1 1 200px' });
    const pw = h('input', { class: 'input', type: 'password', placeholder: 'A tua palavra-passe', autocomplete: 'current-password', required: true, 'aria-label': 'Palavra-passe', style: 'flex:1 1 200px' });
    const out = h('div', {}); const list = h('div', {}, SessionList());
    fill(box, h('div', { class: 'card sheet' }, h('h2', {}, 'Criar uma chave de API'),
      h('form', { class: 'row', onsubmit: async (e) => {
        e.preventDefault();
        try {
          const r = await api('/api/auth/login', { body: { email: store.user.email, password: pw.value, label: label.value } });
          pw.value = ''; label.value = ''; list.replaceChildren(SessionList());
          fill(out, h('div', { class: 'msg ok', role: 'status' }, h('strong', {}, 'Copia a chave agora: não a voltas a ver. '), h('code', { class: 'keyshow' }, r.access_token),
            h('button', { class: 'btn sm', type: 'button', onclick: async () => { try { await navigator.clipboard.writeText(r.access_token); toast('Chave copiada.'); } catch { toast('Seleciona a chave e copia à mão.', 'bad'); } } }, icon('copy'), 'Copiar')));
        } catch (er) { fill(out, h('p', { class: 'msg bad' }, er.message)); }
      } }, label, pw, h('button', { class: 'btn', type: 'submit' }, icon('key-round'), 'Criar chave')), out), list);
  }
  ctx.on('user', draw); draw();
  return h('div', { class: 'wrap' },
    h('div', { class: 'page-head' }, h('p', { class: 'eyebrow' }, 'Para programadores'), h('h1', {}, 'A mesma API que a app usa'),
      h('p', {}, 'Envia a chave no cabeçalho Authorization: Bearer.'), h('div', { class: 'row', style: 'margin-top:12px' }, h('a', { class: 'btn', href: '/docs' }, icon('code'), 'Documentação completa e testes'))),
    h('div', { class: 'tbl-wrap', style: 'margin:24px 0' }, h('table', { class: 'tbl tbl-text' }, h('thead', {}, h('tr', {}, ['Método', 'Rota', 'Para quê'].map((t) => h('th', {}, t)))),
      h('tbody', {}, ROUTES.map(([m, r, d]) => h('tr', {}, h('td', {}, h('b', {}, m)), h('td', {}, h('code', {}, r)), h('td', {}, d)))))),
    box);
}
