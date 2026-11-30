// This is a public service: links must point to the internet, never to this server or its private network.
import dns from 'node:dns/promises';
import net from 'node:net';

const blocked = new net.BlockList();
for (const [ip, bits] of [['0.0.0.0', 8], ['10.0.0.0', 8], ['100.64.0.0', 10], ['127.0.0.0', 8], ['169.254.0.0', 16], ['172.16.0.0', 12], ['192.0.0.0', 24], ['192.168.0.0', 16], ['198.18.0.0', 15], ['224.0.0.0', 3]]) blocked.addSubnet(ip, bits, 'ipv4');
for (const [ip, bits] of [['::', 128], ['::1', 128], ['fc00::', 7], ['fe80::', 10], ['ff00::', 8]]) blocked.addSubnet(ip, bits, 'ipv6');
export function isPublicIp(ip) {
  const m = /^::ffff:(.+)$/i.exec(ip); let v4 = m?.[1];
  if (v4 && !net.isIPv4(v4)) { const [a, b] = v4.split(':').map((x) => parseInt(x, 16)); v4 = [a >> 8, a & 255, b >> 8, b & 255].join('.'); }
  if (v4) return net.isIPv4(v4) && !blocked.check(v4, 'ipv4');
  return net.isIPv4(ip) ? !blocked.check(ip, 'ipv4') : net.isIPv6(ip) && !blocked.check(ip, 'ipv6');
}
// Redirects and DNS changes after this check are not covered: in production also block private networks in the firewall.
export const createUrlCheck = (lookup = (h) => dns.lookup(h, { all: true })) => async (u) => {
  let p; try { p = new URL(u); } catch { return false; }
  if (!['http:', 'https:'].includes(p.protocol)) return false;
  const host = p.hostname.replace(/^\[|\]$/g, '');
  if (net.isIP(host)) return isPublicIp(host);
  try { const list = await lookup(host); return list.length > 0 && list.every((a) => isPublicIp(a.address)); } catch { return false; }
};
