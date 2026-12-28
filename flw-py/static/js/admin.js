// Sessão temporizada, confirmações, menu e dashboard com atualização automática.
(() => {
  const wrapper = document.getElementById("wrapper");
  const toggle = document.getElementById("menuToggle");
  if (toggle) {
    toggle.addEventListener("click", () => {
      wrapper.classList.toggle(matchMedia("(max-width: 860px)").matches ? "menu-open" : "sidebar-collapsed");
    });
  }

  document.querySelectorAll("form[data-confirm]").forEach((form) => {
    form.addEventListener("submit", (event) => {
      if (!window.confirm(form.dataset.confirm)) event.preventDefault();
    });
  });

  // Larguras das barras, calculadas no servidor.
  document.querySelectorAll("[data-width]").forEach((el) => { el.style.width = `${el.dataset.width}%`; });

  // --- tempo de sessão
  const body = document.body;
  const idle = Number(body.dataset.idle || 0) * 60;
  const clock = document.getElementById("sessionClock");
  const csrf = body.dataset.csrf;
  if (idle && clock) {
    let left = idle;
    let lastPing = Date.now();
    const touch = () => {
      left = idle;
      if (Date.now() - lastPing < 60000) return;
      lastPing = Date.now();
      fetch("/admin/ping", { method: "POST", body: new URLSearchParams({ csrf }) }).catch(() => {});
    };
    ["pointerdown", "keydown"].forEach((name) => addEventListener(name, touch, { passive: true }));
    setInterval(() => {
      left -= 1;
      if (left <= 0) { location.assign("/admin/"); return; }
      const m = Math.floor(left / 60);
      const s = String(left % 60).padStart(2, "0");
      clock.textContent = left <= 60 ? `A sessão termina em ${s}s. Clica para continuar.` : `Sessão: ${m}:${s}`;
      clock.classList.toggle("badge", left <= 60);
      clock.classList.toggle("warning", left <= 60);
    }, 1000);
  }

  // --- dashboard
  const dashboard = document.getElementById("dashboard");
  if (!dashboard) return;
  const el = (tag, className, text) => {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined) node.textContent = text;
    return node;
  };
  const number = new Intl.NumberFormat("pt-PT");

  function chart({ title, points }) {
    const box = el("div", "chart");
    box.append(el("h3", "", title));
    const max = Math.max(1, ...points.map((p) => p.value));
    if (!points.length) { box.append(el("p", "", "Ainda sem dados.")); return box; }
    const bars = el("div", "bars");
    points.forEach((p) => {
      const bar = el("div", "bar");
      bar.style.height = `${Math.max(p.value ? 3 : 0, (p.value / max) * 100)}%`;
      bar.title = `${p.label}: ${number.format(p.value)}`;
      bars.append(bar);
    });
    const axis = el("div", "axis");
    axis.append(el("span", "", points[0].label), el("span", "", `máx. ${number.format(max)}`),
      el("span", "", points[points.length - 1].label));
    box.append(bars, axis);
    return box;
  }

  async function refresh() {
    if (document.hidden) return;
    const response = await fetch("/admin/live", { cache: "no-store" });
    if (response.status === 401) { location.assign("/admin/"); return; }
    if (!response.ok) throw new Error(String(response.status));
    const data = await response.json();
    document.getElementById("cards").replaceChildren(...data.cards.map((c) => {
      const card = el("div", "card", c.label);
      card.append(el("strong", "", number.format(c.value)));
      return card;
    }));
    document.getElementById("charts").replaceChildren(...data.charts.map(chart));
    document.getElementById("recent").replaceChildren(...data.recent.map((row) => {
      const tr = el("tr");
      row.forEach((value) => tr.append(el("td", "wrap", value)));
      return tr;
    }));
    document.getElementById("updated").textContent = `Atualizado às ${data.updated}`;
  }

  const run = () => refresh().catch(() => {
    document.getElementById("updated").textContent = "Sem ligação. A tentar de novo…";
  });
  run();
  setInterval(run, 5000);
})();
