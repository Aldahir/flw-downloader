import { h } from '../lib/dom.js';
import { store } from '../lib/store.js';

// Foto de perfil (pedida à API com a chave, por isso chega como blob) ou a inicial do nome.
export function Avatar(user, size = 44, cls = 'avatar') {
  const box = h('span', { class: cls, style: `width:${size}px;height:${size}px;font-size:${Math.round(size * 0.4)}px`, 'aria-hidden': 'true' });
  if (store.avatar) box.append(h('img', { src: store.avatar, alt: '', width: size, height: size, class: 'avatar-img' }));
  else box.textContent = (user?.name || '?').trim()[0]?.toUpperCase() || '?';
  return box;
}
