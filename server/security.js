// HTTP security headers for every response. The Content-Security-Policy only allows scripts from this
// server (no third-party scripts at all), blocks the app from being framed by other sites, and limits
// what the browser may use. Images and media may come from other sites (video thumbnails, video links
// opened in the player); "connect-src https:" lets the player read HLS links and convert linked files.
const CSP = [
  "default-src 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "worker-src 'self' blob:",
  "style-src 'self' 'unsafe-inline' https://cdn.jsdelivr.net",
  "img-src 'self' data: blob: https:",
  "media-src 'self' blob: https: http:",
  "connect-src 'self' blob: https:",
  "font-src 'self'",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
  "frame-ancestors 'none'",
].join('; ');

export function securityHeaders() {
  return (req, res, next) => {
    res.set({
      'Content-Security-Policy': CSP,
      'X-Content-Type-Options': 'nosniff',
      'Referrer-Policy': 'strict-origin-when-cross-origin',
      'X-Frame-Options': 'DENY',
      'Cross-Origin-Opener-Policy': 'same-origin',
      // Camera only for the QR reader; nothing else is ever requested.
      'Permissions-Policy': 'camera=(self), microphone=(), geolocation=(), payment=(), usb=(), interest-cohort=()',
      ...(/^https:/i.test(process.env.PUBLIC_URL || '') && { 'Strict-Transport-Security': 'max-age=31536000' }),
    });
    next();
  };
}
