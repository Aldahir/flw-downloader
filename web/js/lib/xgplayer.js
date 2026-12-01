// Loads xgplayer (ByteDance, MIT) once, served locally from /vendor, and registers a European Portuguese
// translation. The UMD bundle exposes window.Player (with Player.Plugin, Player.I18N) and the HLS plugin
// exposes window.HlsPlayer.
import { loadCss } from './load-css.js';

// The stylesheet comes from jsDelivr (same file as in node_modules; keep version and hash in step with package.json,
// test/css.test.js checks it). Scripts are never loaded from other sites.
const CSS = { cdn: 'https://cdn.jsdelivr.net/npm/xgplayer@3.0.27/dist/index.min.css', integrity: 'sha384-J9IIJJcKN9QwtpV5lbMpbWIAhesS3zeHLDvi2HHU6vui48vgbAmAY/Eil+ZN+vPr' };
const loaded = new Map();
function script(src) {
  if (!loaded.has(src)) loaded.set(src, new Promise((resolve, reject) => {
    const s = document.createElement('script'); s.src = src; s.async = true;
    s.onload = resolve; s.onerror = () => { loaded.delete(src); reject(new Error(`Não consegui carregar o leitor (${src}).`)); };
    document.head.append(s);
  }));
  return loaded.get(src);
}
export const PT = {
  LANG: 'pt',
  TEXT: {
    ERROR_TYPES: {
      network: { code: 1, msg: 'erro ao descarregar o vídeo' }, mse: { code: 2, msg: 'erro ao juntar o fluxo' }, parse: { code: 3, msg: 'erro de análise' },
      format: { code: 4, msg: 'formato não suportado' }, decoder: { code: 5, msg: 'erro de descodificação' }, runtime: { code: 6, msg: 'erro de execução' },
      timeout: { code: 7, msg: 'a reprodução demorou demasiado' }, other: { code: 8, msg: 'outro erro' },
    },
    HAVE_NOTHING: 'Ainda não há informação sobre o vídeo', HAVE_METADATA: 'Os dados do vídeo estão prontos',
    HAVE_CURRENT_DATA: 'Há dados para a posição atual, mas não para continuar', HAVE_FUTURE_DATA: 'Há dados para continuar',
    HAVE_ENOUGH_DATA: 'Há dados suficientes para reproduzir', NETWORK_EMPTY: 'O vídeo ainda não foi iniciado', NETWORK_IDLE: 'O vídeo está pronto, sem usar a rede',
    NETWORK_LOADING: 'A carregar…', NETWORK_NO_SOURCE: 'Não encontrei o vídeo', MEDIA_ERR_ABORTED: 'Carregamento cancelado',
    MEDIA_ERR_NETWORK: 'Erro de rede ao carregar', MEDIA_ERR_DECODE: 'Erro ao descodificar', MEDIA_ERR_SRC_NOT_SUPPORTED: 'O navegador não reproduz este formato',
    REPLAY: 'Ver de novo', ERROR: 'Não foi possível reproduzir', PLAY_TIPS: 'Reproduzir', PAUSE_TIPS: 'Pausa', PLAYNEXT_TIPS: 'Seguinte',
    DOWNLOAD_TIPS: 'Guardar ficheiro', ROTATE_TIPS: 'Rodar', RELOAD_TIPS: 'Recarregar', FULLSCREEN_TIPS: 'Ecrã inteiro', EXITFULLSCREEN_TIPS: 'Sair do ecrã inteiro',
    CSSFULLSCREEN_TIPS: 'Ocupar a janela', EXITCSSFULLSCREEN_TIPS: 'Sair do modo janela', TEXTTRACK: 'Legendas', PIP: 'Imagem na imagem', SCREENSHOT: 'Captura de ecrã',
    LIVE: 'EM DIRETO', OFF: 'Desligado', OPEN: 'Abrir', MINI_DRAG: 'Clica e arrasta', MINISCREEN: 'Mini leitor', REFRESH_TIPS: 'Tenta de novo', REFRESH: 'Atualizar',
    FORWARD: 'avançar', LIVE_TIP: 'Em direto', TEXTTRACK_OFF: 'Desligadas',
  },
};

export async function loadXgplayer() {
  await Promise.all([loadCss('/vendor/xgplayer.css', CSS), script('/vendor/xgplayer.js')]);
  const P = window.Player;
  if (!P.__flwPt) { P.I18N.use(PT); P.__flwPt = true; }
  return P;
}
export async function loadHls() { await loadXgplayer(); await script('/vendor/xgplayer-hls.js'); return window.HlsPlayer; }
