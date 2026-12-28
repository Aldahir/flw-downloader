document.addEventListener("DOMContentLoaded", () => {
  const wrapper = document.getElementById("wrapper");
  const toggleBtn = document.getElementById("toggleSidebarBtn");
  const searchInput = document.getElementById("docSearch");
  const navLinks = Array.from(document.querySelectorAll("nav.menu a"));
  const sections = Array.from(document.querySelectorAll("section.doc-section"));
  const globalTokenInput = document.getElementById("globalToken");

  // Modal de Login
  const loginModal = document.getElementById("loginModal");
  const openLoginBtn = document.getElementById("openLoginBtn");
  const closeLoginBtn = document.getElementById("closeLoginBtn");
  const loginForm = document.getElementById("modalLoginForm");

  // Recuperar token salvo no navegador (se existir)
  const savedToken = localStorage.getItem("flw_api_token");
  if (savedToken) {
    globalTokenInput.value = savedToken;
  }

  globalTokenInput.addEventListener("input", () => {
    localStorage.setItem("flw_api_token", globalTokenInput.value.trim());
  });

  // 1. Colapsar / expandir sidebar
  toggleBtn.addEventListener("click", () => {
    const collapsed = wrapper.classList.toggle("sidebar-collapsed");
    toggleBtn.setAttribute("aria-expanded", String(!collapsed));
  });

  // 2. Pesquisa na barra de menu
  searchInput.addEventListener("input", () => {
    const q = searchInput.value.trim().toLowerCase();
    navLinks.forEach((link) => {
      const text = link.textContent.toLowerCase();
      const targetId = link.getAttribute("href").replace("#", "");
      const section = document.getElementById(targetId);
      const match = !q || text.includes(q) || (section && section.dataset.keywords?.toLowerCase().includes(q));
      link.classList.toggle("hidden-by-search", !match);
    });
  });

  // 3. Auto-seleção do menu ao fazer scroll
  const observer = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          const id = entry.target.getAttribute("id");
          navLinks.forEach((link) => {
            link.classList.toggle("active", link.getAttribute("href") === `#${id}`);
          });
        }
      });
    },
    { rootMargin: "-15% 0px -70% 0px", threshold: 0 }
  );
  sections.forEach((sec) => observer.observe(sec));

  // 4. Abrir / fechar modal de login
  openLoginBtn.addEventListener("click", () => loginModal.classList.remove("hidden"));
  closeLoginBtn.addEventListener("click", () => loginModal.classList.add("hidden"));
  loginModal.addEventListener("click", (e) => {
    if (e.target === loginModal) loginModal.classList.add("hidden");
  });

  loginForm.addEventListener("submit", async (e) => {
    e.preventDefault();
    const email = document.getElementById("modalEmail").value.trim();
    const password = document.getElementById("modalPassword").value;
    const status = document.getElementById("modalStatus");
    status.textContent = "A autenticar...";

    try {
      const res = await fetch("/api/auth/login", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email, password, label: "Sessão Documentação" }),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Falha no login.");

      globalTokenInput.value = data.access_token;
      localStorage.setItem("flw_api_token", data.access_token);
      status.textContent = "Token de 1 ano gerado e aplicado.";
      document.getElementById("out-login").textContent = JSON.stringify(data, null, 2);
      setTimeout(() => loginModal.classList.add("hidden"), 400);
    } catch (err) {
      status.textContent = err.message;
    }
  });

  // 5. Data actual no footer
  const yearEl = document.getElementById("footerDate");
  if (yearEl) {
    yearEl.textContent = new Date().toLocaleDateString("pt-PT", {
      year: "numeric",
      month: "long",
      day: "numeric",
    });
  }

  // Helpers globais para os botões de teste
  function getAuthHeaders() {
    const token = globalTokenInput.value.trim();
    const h = { "Content-Type": "application/json" };
    if (token) h["Authorization"] = `Bearer ${token}`;
    return h;
  }

  function renderOut(elId, data) {
    const el = document.getElementById(elId);
    if (el) el.textContent = JSON.stringify(data, null, 2);
  }

  window.clearApiToken = () => {
    globalTokenInput.value = "";
    localStorage.removeItem("flw_api_token");
  };

  window.testHealth = async () => {
    const r = await fetch("/api/health");
    renderOut("out-health", await r.json());
  };

  window.testLogin = async () => {
    const r = await fetch("/api/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email: document.getElementById("loginEmail").value.trim(),
        password: document.getElementById("loginPass").value,
        label: document.getElementById("loginLabel").value.trim(),
      }),
    });
    const data = await r.json();
    renderOut("out-login", data);
    if (data.access_token) {
      globalTokenInput.value = data.access_token;
      localStorage.setItem("flw_api_token", data.access_token);
    }
  };

  window.testRegister = async () => {
    const r = await fetch("/api/auth/register", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        name: document.getElementById("regName").value.trim(),
        email: document.getElementById("regEmail").value.trim(),
        password: document.getElementById("regPass").value,
      }),
    });
    const data = await r.json();
    renderOut("out-register", data);
    if (data.access_token) {
      globalTokenInput.value = data.access_token;
      localStorage.setItem("flw_api_token", data.access_token);
    }
  };

  window.testListKeys = async () => {
    const r = await fetch("/api/auth/keys", { headers: getAuthHeaders() });
    renderOut("out-keys", await r.json());
  };

  window.testInfo = async () => {
    const url = document.getElementById("infoUrl").value.trim();
    const r = await fetch("/api/info", {
      method: "POST",
      headers: getAuthHeaders(),
      body: JSON.stringify({ url }),
    });
    renderOut("out-info", await r.json());
    if (url) document.getElementById("dlUrl").value = url;
  };

  window.testDownload = async () => {
    const formatId = document.getElementById("dlFormat").value.trim();
    const payload = { url: document.getElementById("dlUrl").value.trim() };
    if (formatId) payload.format_id = formatId;
    const r = await fetch("/api/download", {
      method: "POST",
      headers: getAuthHeaders(),
      body: JSON.stringify(payload),
    });
    const data = await r.json();
    renderOut("out-download", data);
    if (data.job_id) document.getElementById("progJobId").value = data.job_id;
  };

  window.testProgress = async () => {
    const id = document.getElementById("progJobId").value.trim();
    const r = await fetch(`/api/progress/${encodeURIComponent(id)}`, {
      headers: getAuthHeaders(),
    });
    renderOut("out-progress", await r.json());
  };

  window.testListVideos = async () => {
    const r = await fetch("/api/v1/videos", { headers: getAuthHeaders() });
    renderOut("out-videos", await r.json());
  };

  window.testDeleteVideo = async () => {
    const id = document.getElementById("delJobId").value.trim();
    const r = await fetch(`/api/videos/${encodeURIComponent(id)}`, {
      method: "DELETE",
      headers: getAuthHeaders(),
    });
    renderOut("out-delete", await r.json());
  };

  window.testQrCode = async () => {
    const url = document.getElementById("qrUrl").value.trim();
    const fmt = document.getElementById("qrFmt").value;
    const r = await fetch(
      `/api/qrcode?url=${encodeURIComponent(url)}&format=${encodeURIComponent(fmt)}`,
      { headers: getAuthHeaders() }
    );
    if (!r.ok) {
      renderOut("out-qr", await r.json());
      return;
    }
    const blob = await r.blob();
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `qrcode.${fmt}`;
    a.click();
    renderOut("out-qr", { status: "ok", format: fmt, size_bytes: blob.size });
  };
});