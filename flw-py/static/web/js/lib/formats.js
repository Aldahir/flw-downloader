// Qualidades disponíveis, lidas como na app do telemóvel: cada altura de vídeo aparece uma vez.
export function heights(formats = []) {
  const found = new Map();
  for (const f of formats) {
    const hgt = Math.round(Number(f.height));
    if (!(hgt >= 144)) continue;
    const size = Number(f.filesize || f.filesize_approx) || 0;
    found.set(hgt, Math.max(found.get(hgt) || 0, size));
  }
  return [...found].sort((a, b) => b[0] - a[0]).map(([height, size]) => ({ height, size }));
}
// Endereço de uma entrada de playlist.
export const entryUrl = (e) => [e.webpage_url, e.url].find((u) => /^https?:\/\//i.test(u || '')) || '';
