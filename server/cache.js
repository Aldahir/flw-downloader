// Small cache for data that is read on almost every request (plan limits, the price catalogue).
// In memory by default. With REDIS_URL set (and the "redis" package installed: npm i redis), entries live in
// Redis instead, so several app instances share them. Values must be JSON-serialisable.
const mem = new Map(); // key -> { v, exp }
let redis = null;

export async function initCache(url = process.env.REDIS_URL) {
  if (!url) return 'memória';
  try {
    const { createClient } = await import('redis');
    redis = createClient({ url }); redis.on('error', (e) => console.error('Redis:', e.message));
    await redis.connect();
    return 'redis';
  } catch (e) {
    redis = null;
    console.warn(`REDIS_URL definido, mas não consegui usar o Redis (${e.message}). A usar cache em memória.`);
    return 'memória';
  }
}

export const cache = {
  async get(key) {
    if (redis) { const s = await redis.get(key).catch(() => null); return s == null ? undefined : JSON.parse(s); }
    const e = mem.get(key); if (!e) return undefined;
    if (e.exp < Date.now()) { mem.delete(key); return undefined; }
    return e.v;
  },
  async set(key, v, ttlSec) {
    if (redis) { await redis.set(key, JSON.stringify(v), { EX: ttlSec }).catch(() => {}); return; }
    mem.set(key, { v, exp: Date.now() + ttlSec * 1000 });
    if (mem.size > 5000) mem.delete(mem.keys().next().value); // oldest first
  },
  async del(...keys) { if (redis) { await redis.del(keys).catch(() => {}); return; } keys.forEach((k) => mem.delete(k)); },
  // Read-through: returns the cached value or computes, stores and returns it.
  async wrap(key, ttlSec, fn) {
    const hit = await this.get(key); if (hit !== undefined) return hit;
    const v = await fn(); await this.set(key, v, ttlSec); return v;
  },
  clear() { mem.clear(); },
};
