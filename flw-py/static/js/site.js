// Publicidade e escolha de cookies nas páginas públicas.
(() => {
  document.querySelectorAll("[data-ad]").forEach((link) => {
    link.addEventListener("click", () => {
      navigator.sendBeacon(`/api/ads/${link.dataset.ad}/click`);
    });
  });
  const banner = document.getElementById("consent");
  if (!banner) return;
  // Quando há anúncios do Google, quem só aceitou as contagens volta a ser perguntado.
  const wanted = banner.dataset.accept || "accept";
  if (document.cookie.includes("flw_consent=refuse") || new RegExp(`flw_consent=${wanted}(;|$)`).test(document.cookie)) return;
  banner.hidden = false;
  banner.querySelectorAll("[data-consent]").forEach((button) => {
    button.addEventListener("click", () => {
      const choice = button.dataset.consent;
      document.cookie = `flw_consent=${choice === "accept" ? wanted : choice}; max-age=15552000; path=/; SameSite=Lax`;
      if (choice === "accept") dispatchEvent(new Event("flw:consent"));
      banner.hidden = true;
      fetch("/api/site/consent", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ choice }),
      }).catch(() => {});
    });
  });
})();
