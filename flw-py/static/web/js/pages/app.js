import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { matrixFor } from '../lib/qr-client.js';
import { buildSvg } from '../lib/qr-render.js';
import { Skeleton } from '../lib/skeleton.js';

const KINDS = [['arm64-v8a', 'Telemóveis atuais (64 bits)', 'A escolha certa para quase todos.'], ['armeabi-v7a', 'Telemóveis antigos (32 bits)', 'Só se a versão de 64 bits não instalar.']];
const STEPS = [['1', 'Descarrega o ficheiro', 'Toca no botão no teu telemóvel Android. O ficheiro tem a extensão .apk.'], ['2', 'Autoriza a instalação', 'Ao abrir o ficheiro, o Android pede autorização para instalar apps deste navegador. Aceita só para esta instalação.'], ['3', 'Instala e entra', 'Abre a app e entra com a mesma conta do site.']];
const mb = (bytes) => `${Math.round(bytes / 1048576)} MB`;
const date = (iso) => new Date(`${iso}T12:00:00`).toLocaleDateString('pt-PT', { day: 'numeric', month: 'long', year: 'numeric' });

// Página de download da app: os dados vêm de /api/app/version, a mesma rota que a app usa para se atualizar.
export function AppPage() {
  const box = h('div', { class: 'app-release' }, Skeleton({ lines: 2, box: true }));
  const apple = /iPhone|iPad|iPod/.test(navigator.userAgent);
  const onPhone = /Android/.test(navigator.userAgent);

  (async () => {
    let releases;
    try { releases = await Promise.all(KINDS.map(([abi]) => api(`/api/app/version?abi=${abi}`))); }
    catch (e) { return fill(box, h('p', { class: 'msg bad' }, e.message)); }
    const available = KINDS.map((k, i) => [...k, releases[i]]).filter((k) => k[3].version);
    if (!available.length) return fill(box, h('p', { class: 'msg warn' }, 'Ainda não há nenhuma versão para descarregar.'));
    const main = available[0][3];
    fill(box,
      h('p', { class: 'mut app-version' }, `Versão ${main.version} · publicada a ${date(main.released)} · `, h('a', { href: main.notes_url }, 'o que há de novo')),
      h('div', { class: 'plan-cards' }, available.map(([, title, hint, r], i) => h('article', { class: `card${i === 0 ? ' ok' : ''}` },
        h('h3', {}, title), h('p', { class: 'mut small' }, hint),
        h('a', { class: `btn${i === 0 ? '' : ' line'}`, href: r.url, download: '' }, icon('download'), `Descarregar (${mb(r.size)})`),
        h('details', { class: 'small' }, h('summary', {}, 'Verificar o ficheiro (SHA-256)'), h('code', { style: 'word-break:break-all' }, r.sha256))))));
  })();

  const qr = h('div', { class: 'app-qr' });
  if (!onPhone && !apple) {
    (async () => {
      try {
        const address = `${location.origin}/app`;
        const { svg } = buildSvg(await matrixFor(address, 'M'), { shape: 'square', fg: '#111827', bg: '#ffffff', frame: 'none', label: '', margin: 2, logo: '' });
        fill(qr, h('img', { src: `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`, alt: 'Código QR para abrir esta página no telemóvel', width: 180, height: 180 }),
          h('p', { class: 'mut small' }, 'Estás no computador? Lê o código com o telemóvel para abrir esta página.'));
      } catch { /* sem o código, ficam os botões */ }
    })();
  }

  return h('div', { class: 'wrap app-page' },
    h('div', { class: 'page-head' }, h('p', { class: 'eyebrow' }, 'Para Android'), h('h1', {}, 'Leva o ', h('span', { class: 'hl' }, 'FLW Downloader'), ' no bolso'),
      h('p', {}, 'Descarrega vídeos e áudio, converte para MP3, lê e cria códigos QR. A tua conta e o teu plano são os mesmos do site.')),
    apple ? h('p', { class: 'msg warn' }, 'A app só existe para Android. No iPhone podes usar este site.') : null,
    box, qr,
    h('section', { class: 'section', 'aria-labelledby': 'app-how' }, h('div', { class: 'sec-head' }, h('h2', { id: 'app-how' }, 'Como instalar')),
      h('ol', { class: 'steps' }, STEPS.map(([n, t, d]) => h('li', {}, h('span', { class: 'num' }, n), h('div', {}, h('h3', {}, t), h('p', { class: 'mut' }, d)))))),
    h('p', { class: 'mut small app-all' }, h('a', { href: '/versoes' }, 'Todas as versões')));
}
