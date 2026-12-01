// Turn raw tool errors into plain-language messages with a suggestion.
const RULES = [
  [/Private video|This video is private/i, 'Este vídeo é privado.', 'Só conseguimos transferir vídeos públicos.'],
  [/Sign in to confirm|confirm you.re not a bot|login required|requires? (a )?login|only works when logged.?in/i, 'O site pede início de sessão ou verificação.', 'Só conseguimos transferir vídeos que se veem sem entrar numa conta.'],
  [/not available in your country|geo.?restrict|blocked it in your country/i, 'Este vídeo não está disponível na tua região.', 'Foi bloqueado geograficamente pelo site.'],
  [/Video unavailable|has been removed|no longer available|does not exist/i, 'Este vídeo já não está disponível.', 'Foi removido ou nunca existiu. Confirma o link.'],
  [/Unsupported URL/i, 'Este link não é suportado.', 'Confirma que é a página do vídeo e não a página inicial do site.'],
  [/HTTP Error 403|Forbidden/i, 'O site recusou o acesso (403).', 'Tenta de novo daqui a pouco. Se continuar, avisa-nos na página de Contacto.'],
  [/HTTP Error 429|Too Many Requests/i, 'O site limitou os pedidos (429).', 'Espera alguns minutos antes de tentar outra vez.'],
  [/HTTP Error 404/i, 'Página não encontrada (404).', 'Confirma o link.'],
  [/Requested format is not available/i, 'Este vídeo não tem o formato ou a qualidade pedidos.', 'Tenta "Melhor qualidade" ou outra resolução.'],
  [/Unable to download|getaddrinfo|Temporary failure in name resolution|Network is unreachable|timed out/i, 'Falha de rede.', 'Tenta outra vez daqui a pouco.'],
  [/live event will begin|is live|Premieres in/i, 'Este vídeo é uma emissão em direto ou estreia futura.', 'Tenta depois de terminar.'],
  [/No space left/i, 'Sem espaço em disco.', 'O servidor está cheio de momento. Tenta mais tarde.'],
  [/Unknown encoder|Encoder .* not found|Unrecognized option 'c:v'/i, 'De momento não conseguimos converter este formato.', 'Avisa-nos na página de Contacto.'],
  [/No such filter: 'subtitles'|Filter not found|Error parsing filterchain/i, 'De momento não conseguimos gravar legendas simples no vídeo.', 'Usa as legendas estilizadas.'],
  [/Invalid data found when processing input|moov atom not found/i, 'O ficheiro está corrompido ou incompleto.', 'Tenta obter o ficheiro de novo ou usa outro.'],
  [/AbortError|aborted/i, 'Cancelado.', ''],
];

// Error details are shown to visitors: folders of the server never are.
export const hidePaths = (s) => (typeof s === 'string' ? s
  .replace(/\b[A-Za-z]:[\\/]+(?:[^\\/:\r\n"'<>|]+[\\/]+)*[^\s\\/"'<>|:]*/g, '[caminho]')
  .replace(/(?<![\w:/.])\/(?:[\w.@ -]+\/)+[\w.@-]*/g, '[caminho]') : s);

export function friendly(err) {
  const raw = hidePaths(String(err?.message || err || ''));
  for (const [re, message, hint] of RULES) if (re.test(raw)) return { message, hint, raw };
  return { message: 'Ocorreu um erro inesperado.', hint: 'Vê os detalhes técnicos abaixo.', raw };
}

// Thrown when a plan limit is reached (storage quota, free daily downloads); callers show an "upgrade to Pro" link/CTA.
export class QuotaError extends Error { constructor(message, code = 'quota_exceeded') { super(message); this.status = 403; this.upgrade = true; this.code = code; } }
