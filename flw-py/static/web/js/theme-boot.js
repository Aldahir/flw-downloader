// Runs before the page paints (classic script in <head>) so the saved theme applies without a flash.
// Kept in a file, not inline, so the Content-Security-Policy can forbid inline scripts.
try { var t = localStorage.getItem('flw-theme'); if (t === 'dark' || t === 'light') document.documentElement.dataset.theme = t; } catch (e) { /* storage blocked */ }
