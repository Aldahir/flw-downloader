// Publicidade e escolha de cookies nas páginas públicas.
(() => {
  document.querySelectorAll("[data-ad]").forEach((link) => {
    link.addEventListener("click", () => {
      navigator.sendBeacon(`/api/ads/${link.dataset.ad}/click`);
    });
  });
  const banner = document.getElementById("consent");
  if (!banner || document.cookie.includes("flw_consent=")) return;
  banner.hidden = false;
  banner.querySelectorAll("[data-consent]").forEach((button) => {
    button.addEventListener("click", () => {
      const choice = button.dataset.consent;
      document.cookie = `flw_consent=${choice}; max-age=15552000; path=/; SameSite=Lax`;
      banner.hidden = true;
      fetch("/api/site/consent", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ choice }),
      }).catch(() => {});
    });
  });
})();
