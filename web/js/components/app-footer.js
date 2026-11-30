import { h } from '../lib/dom.js';
import { store } from '../lib/store.js';
import { NewsletterCard } from './newsletter-card.js';
import { reopenCookieNotice } from './cookie-notice.js';

export function AppFooter() {
  const col = (title, links) => h('div', {}, h('h3', {}, title), h('ul', {}, links.map(([href, t, onclick]) => h('li', {}, onclick ? h('button', { class: 'foot-link', onclick }, t) : h('a', { href }, t)))));
  const c = store.company || {};
  const legal = [c.name, c.nif && `NIF ${c.nif}`, c.address].filter(Boolean).join(' · ');
  return h('footer', { class: 'foot' }, h('div', { class: 'wrap' },
    h('div', { class: 'foot-grid' },
      h('div', {}, h('a', { class: 'logo', href: '#/' }, h('span', { class: 'dots', 'aria-hidden': 'true' }, h('i'), h('i'), h('i'), h('i')), h('span', { class: 'hl' }, 'FLW Downloader')),
        h('p', { class: 'mut', style: 'margin-top:14px;max-width:34ch' }, 'Downloads, legendas e códigos QR numa só conta. Os ficheiros ficam disponíveis durante o prazo do teu plano.')),
      col('Transferir', [['#/', 'Colar um link'], ['#/historico', 'Histórico'], ['#/api', 'API para programadores']]),
      col('Ferramentas', [['#/ferramentas/leitor', 'Leitor de vídeo'], ['#/ferramentas/qr', 'Códigos QR'], ['#/ferramentas/leitor-qr', 'Leitor de QR'], ['#/ferramentas/legendas', 'Legendas'], ['#/ferramentas/modelos', 'Modelos Whisper'], ['#/ferramentas/componentes', 'Componentes']]),
      col('Conta e legal', [['#/precos', 'Preços e planos'], ['#/conta/subscricao', 'A minha subscrição'], ['#/termos', 'Termos e condições'], ['#/privacidade', 'Política de privacidade'], ['#/reembolsos', 'Cancelamento e reembolso'], ['', 'Cookies', reopenCookieNotice]]),
      NewsletterCard()),
    h('div', { class: 'foot-note' },
      h('span', {}, legal || 'yt-dlp · FFmpeg · Whisper · Remotion'),
      c.email ? h('a', { href: `mailto:${c.email}` }, c.email) : null,
      h('span', {}, 'Nomes e logótipos de plataformas são marcas dos seus donos e servem só para identificar a origem dos vídeos. Ícones: SVG Logos (CC0), Lucide (ISC).'))));
}
