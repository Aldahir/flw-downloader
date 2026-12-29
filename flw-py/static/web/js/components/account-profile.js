import { h, fill, icon } from '../lib/dom.js';
import { api, apiBlob } from '../lib/api.js';
import { store, emit } from '../lib/store.js';
import { loadAvatar } from '../lib/session.js';
import { toast } from '../lib/toast.js';
import { save } from '../lib/qr-client.js';
import { Avatar } from './avatar.js';
import { cropImage } from './image-cropper.js';

const MAX_RAW = 6 * 1024 * 1024;

export function ProfileTab() {
  const root = h('div', { class: 'panel' });
  function draw() {
    const u = store.user; if (!u) return;
    const file = h('input', { type: 'file', accept: 'image/jpeg,image/png,image/webp', hidden: true });
    const note = h('p', { class: 'mut small', role: 'status' }, 'JPG, PNG ou WebP. Podes ajustar o enquadramento antes de enviar.');
    file.onchange = async () => {
      const f = file.files[0]; file.value = ''; if (!f) return;
      if (f.size > MAX_RAW) { note.textContent = 'A imagem tem mais de 6 MB. Escolhe uma mais pequena.'; note.className = 'msg bad'; return; }
      try {
        const cropped = await cropImage(f); if (!cropped) return;
        const form = new FormData(); form.append('file', cropped, 'foto.png');
        await api('/api/auth/me/avatar', { body: form }); await loadAvatar(); toast('Foto atualizada.'); draw();
      } catch (e) { note.textContent = e.message; note.className = 'msg bad'; }
    };

    const name = h('input', { class: 'input', value: u.name, maxlength: 60, minlength: 2, required: true, autocomplete: 'name' });
    const email = h('input', { class: 'input', type: 'email', value: u.email, maxlength: 160, required: true, autocomplete: 'email' });
    const pw = h('input', { class: 'input', type: 'password', autocomplete: 'current-password' });
    const pwField = h('label', { class: 'field', hidden: true }, h('span', {}, 'Palavra-passe atual (para mudar o email)'), pw);
    email.oninput = () => { pwField.hidden = email.value.trim().toLowerCase() === u.email.toLowerCase(); };
    const msg = h('p', { class: 'msg', role: 'status', hidden: true });

    fill(root, h('h2', {}, 'Perfil'),
      h('div', { class: 'card' }, h('div', { class: 'profile-top' }, Avatar(u, 96, 'avatar big'),
        h('div', { class: 'grow' }, h('h3', {}, u.name), h('p', { class: 'mut' }, u.email), h('div', { class: 'row', style: 'margin-top:10px' },
          h('button', { class: 'btn sm', onclick: () => file.click() }, icon('image'), store.avatar ? 'Trocar foto' : 'Escolher foto'),
          store.avatar ? h('button', { class: 'btn danger sm', onclick: async () => { try { await api('/api/auth/me/avatar', { method: 'DELETE' }); await loadAvatar(); draw(); } catch (e) { toast(e.message, 'bad'); } } }, icon('trash-2'), 'Remover') : null, file))),
        note),
      h('form', { class: 'card sheet', style: 'gap:14px', onsubmit: async (e) => {
        e.preventDefault(); msg.hidden = true;
        try {
          store.user = (await api('/api/auth/me', { method: 'PUT', body: { name: name.value, email: email.value, password: pw.value } })).user;
          emit('user'); toast('Dados atualizados.'); draw();
        } catch (er) { msg.className = 'msg bad'; msg.textContent = er.message; msg.hidden = false; }
      } },
        h('h3', {}, 'Dados da conta'), h('label', { class: 'field' }, h('span', {}, 'Nome'), name), h('label', { class: 'field' }, h('span', {}, 'Email'), email), pwField,
        msg, h('button', { class: 'btn sm', type: 'submit', style: 'justify-self:start' }, 'Guardar')),
      h('div', { class: 'card sheet', style: 'gap:12px' },
        h('h3', {}, 'Os teus dados'),
        h('p', { class: 'mut small' }, 'Descarrega uma cópia dos dados da conta e do histórico (ficheiro JSON).'),
        h('button', { class: 'btn soft sm', style: 'justify-self:start', onclick: async () => { try { save(await apiBlob('/api/account/export'), 'flw-os-meus-dados.json'); } catch (e) { toast(e.message, 'bad'); } } }, icon('download'), 'Descarregar os meus dados')));
  }
  draw(); return root;
}
