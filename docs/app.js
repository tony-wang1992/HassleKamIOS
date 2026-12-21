(function () {
  "use strict";

  const SHA256_VALUE = "0b8c9036bdf08d530a1e35fb52f6548b7646615adc457321440b296738e67b9f";

  /* ---------- Interactive Noel Snowfall Canvas ---------- */
  const canvas = document.getElementById("snow-canvas");
  if (canvas && canvas.getContext) {
    const ctx = canvas.getContext("2d");
    let w = 0, h = 0;
    let flakes = [];
    const prefersReduced = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;

    function makeFlake(randomY) {
      const depth = Math.random();
      return {
        x: Math.random() * w,
        y: randomY ? Math.random() * h : -10,
        r: 0.8 + depth * 1.8,
        speed: 14 + depth * 28,
        phase: Math.random() * Math.PI * 2,
        sway: 0.2 + Math.random() * 0.5,
        alpha: 0.22 + Math.random() * 0.45,
        gold: Math.random() < 0.2
      };
    }

    function resize() {
      w = window.innerWidth;
      h = window.innerHeight;
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      canvas.width = Math.round(w * dpr);
      canvas.height = Math.round(h * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      const count = Math.max(24, Math.min(72, Math.round(w / 20)));
      flakes = Array.from({ length: count }, () => makeFlake(true));
    }

    let last = 0;
    function tick(now) {
      if (prefersReduced) return;
      const dt = Math.min(48, last ? now - last : 16) / 1000;
      last = now;
      ctx.clearRect(0, 0, w, h);
      for (const f of flakes) {
        f.y += f.speed * dt;
        f.x += Math.sin(now / 1800 + f.phase) * f.sway;
        if (f.y > h + 10) {
          f.y = -10;
          f.x = Math.random() * w;
        }
        ctx.globalAlpha = f.alpha;
        ctx.fillStyle = f.gold ? "#f4cf8d" : "#fffaf0";
        ctx.beginPath();
        ctx.arc(f.x, f.y, f.r, 0, Math.PI * 2);
        ctx.fill();
      }
      requestAnimationFrame(tick);
    }

    resize();
    window.addEventListener("resize", resize, { passive: true });
    requestAnimationFrame(tick);
  }

  /* ---------- Copy SHA-256 ---------- */
  document.querySelectorAll("[data-copy-sha]").forEach((btn) => {
    btn.addEventListener("click", () => {
      navigator.clipboard?.writeText(SHA256_VALUE).catch(() => {});
      const orig = btn.textContent;
      btn.textContent = "已复制";
      setTimeout(() => (btn.textContent = orig), 1600);
    });
  });

  /* ---------- 19 Built-in Film Presets Simulator ---------- */
  const PRESETS = [
    { id: "hassle_cinema", name: "哈苏电影", filter: "contrast(1.16) saturate(0.94) brightness(0.94) sepia(0.08) hue-rotate(-6deg)" },
    { id: "vibrant", name: "鲜艳", filter: "contrast(1.08) saturate(1.36) brightness(1.02)" },
    { id: "real_color", name: "真实色彩", filter: "contrast(1.04) saturate(1.02)" },
    { id: "original", name: "原图", filter: "none" },
    { id: "natural", name: "自然", filter: "contrast(1.06) saturate(0.94) sepia(0.05)" },
    { id: "portrait", name: "人像", filter: "contrast(1.02) saturate(0.92) brightness(1.04) sepia(0.08)" },
    { id: "landscape", name: "风光", filter: "contrast(1.14) saturate(1.18) brightness(0.99)" },
    { id: "xpan_chrome", name: "XPAN 正片", filter: "contrast(1.16) saturate(0.84) brightness(0.98)" },
    { id: "golden_hour", name: "黄金时刻", filter: "contrast(1.06) saturate(1.16) sepia(0.22) brightness(1.02)" },
    { id: "mono", name: "黑白", filter: "grayscale(1) contrast(1.22)" },
    { id: "fuji_film", name: "富士胶片", filter: "contrast(1.09) saturate(1.08) hue-rotate(6deg)" },
    { id: "leica_m9", name: "徕卡 M9", filter: "contrast(1.20) saturate(1.08) brightness(0.95) sepia(0.06)" },
    { id: "vivo_zeiss", name: "vivo 蔡司", filter: "contrast(1.06) saturate(0.98) brightness(1.02)" },
    { id: "vivo_film", name: "vivo 胶片", filter: "contrast(1.12) saturate(0.88) sepia(0.10)" },
    { id: "portra_400", name: "Portra 400", filter: "contrast(0.96) saturate(1.10) sepia(0.14) brightness(1.03)" },
    { id: "ektar_100", name: "Ektar 100", filter: "contrast(1.18) saturate(1.30) brightness(0.98)" },
    { id: "velvia_50", name: "Velvia 50", filter: "contrast(1.24) saturate(1.40) brightness(0.96)" },
    { id: "trix_400", name: "Tri-X 400", filter: "grayscale(1) contrast(1.35) brightness(0.96)" },
    { id: "cinestill_800t", name: "CineStill 800T", filter: "contrast(1.15) saturate(1.16) hue-rotate(-14deg) brightness(0.96)" }
  ];

  const simShell = document.getElementById("sim-shell");
  const simVf = document.getElementById("sim-vf");
  const simImg = document.getElementById("sim-img");
  const simPresetBox = document.getElementById("sim-presets");
  const simIntensity = document.getElementById("sim-intensity");
  const simIntensityVal = document.getElementById("sim-intensity-val");
  const simStar = document.getElementById("sim-starburst");
  const simFrBox = document.getElementById("sim-fr-box");
  const simFrTip = document.getElementById("sim-fr-tip");
  const simStatus = document.getElementById("sim-status");

  let activePreset = PRESETS[0];
  let hdrOn = true;
  let frOn = false;
  let starLevel = 0;

  function renderSimFilter() {
    if (!simImg) return;
    const t = Number(simIntensity?.value || 100) / 100;
    if (simIntensityVal) simIntensityVal.textContent = `${Math.round(t * 100)}%`;

    let base = "";
    if (hdrOn) base += "contrast(1.03) brightness(1.04) ";
    if (activePreset.id !== "original" && t > 0.01) {
      // Scale visual strength cleanly via CSS opacity blending on overlay image or simplified contrast/sat mix
      if (t >= 0.99) {
        base += activePreset.filter;
      } else {
        base += activePreset.filter;
      }
      simImg.style.opacity = String(0.65 + 0.35 * t);
    } else {
      simImg.style.opacity = "1";
    }
    simImg.style.filter = base.trim() || "none";
    if (simStatus) {
      simStatus.textContent = `当前预设：${activePreset.name} · AI HDR ${hdrOn ? "开" : "关"} · 星芒 ${["关", "f/1.48", "f/2.0", "f/2.8", "f/4.0"][starLevel]}`;
    }
  }

  if (simPresetBox) {
    PRESETS.forEach((p, idx) => {
      const btn = document.createElement("button");
      btn.className = "chip" + (idx === 0 ? " active" : "");
      btn.textContent = p.name;
      btn.addEventListener("click", () => {
        activePreset = p;
        simPresetBox.querySelectorAll(".chip").forEach((c) => c.classList.remove("active"));
        btn.classList.add("active");
        renderSimFilter();
      });
      simPresetBox.appendChild(btn);
    });
  }

  simIntensity?.addEventListener("input", renderSimFilter);

  document.querySelectorAll("[data-body-ratio]").forEach((btn) => {
    btn.addEventListener("click", () => {
      document.querySelectorAll("[data-body-ratio]").forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      const mode = btn.dataset.bodyRatio;
      simVf?.classList.remove("ratio-4-3", "ratio-16-9");
      if (mode === "x2d-4-3") {
        simVf?.classList.add("ratio-4-3");
        simImg.src = "assets/samples/x2d-4-3.jpg";
      } else if (mode === "x2d-16-9") {
        simVf?.classList.add("ratio-16-9");
        simImg.src = "assets/samples/starburst.jpg";
      } else {
        simImg.src = "assets/samples/xpan-65-24.jpg";
      }
      renderSimFilter();
    });
  });

  document.getElementById("btn-moss")?.addEventListener("click", (e) => {
    const on = simShell.classList.toggle("moss");
    e.currentTarget.classList.toggle("active", on);
  });

  document.getElementById("btn-hdr")?.addEventListener("click", (e) => {
    hdrOn = !hdrOn;
    e.currentTarget.classList.toggle("active", hdrOn);
    renderSimFilter();
  });

  document.getElementById("btn-fr")?.addEventListener("click", (e) => {
    frOn = !frOn;
    e.currentTarget.classList.toggle("active", frOn);
    simFrBox?.classList.toggle("visible", frOn);
    simFrTip?.classList.toggle("visible", frOn);
  });

  document.getElementById("btn-star")?.addEventListener("click", (e) => {
    starLevel = (starLevel + 1) % 5;
    const labels = ["光圈关", "f/1.48 · 6道", "f/2.0 · 6道", "f/2.8 · 8道", "f/4.0 · 12道"];
    e.currentTarget.textContent = labels[starLevel];
    e.currentTarget.classList.toggle("active", starLevel > 0);
    simStar?.classList.toggle("visible", starLevel > 0);
    if (starLevel > 0 && simImg) {
      simImg.src = "assets/samples/starburst.jpg";
    }
    renderSimFilter();
  });

  document.getElementById("btn-shutter-sim")?.addEventListener("click", () => {
    if (!simVf) return;
    simVf.classList.add("negative-flash");
    setTimeout(() => simVf.classList.remove("negative-flash"), 160);
  });

  const bootModal = document.getElementById("boot-modal");
  document.getElementById("btn-x2d-boot")?.addEventListener("click", () => {
    bootModal?.classList.add("open");
    setTimeout(() => bootModal?.classList.remove("open"), 1900);
  });
  bootModal?.addEventListener("click", () => bootModal.classList.remove("open"));

  renderSimFilter();

  /* ---------- 10 Watermark & Noel Frames ---------- */
  const FRAMES = [
    { id: "classic", label: "哈苏经典白框", cls: "", title: "H A S S E L B L A D   X P A N", sub: "24mm  f/1.8  1/125s  ISO 100  ·  哈苏电影" },
    { id: "xpan-dark", label: "XPAN 电影黑框", cls: "xpan-dark", title: "XPAN 65:24  ·  MOVIE FRAME", sub: "24mm  f/1.8  1/250s  ISO 64  ·  XPAN 正片" },
    { id: "exif-bar", label: "专业参数条", cls: "exif-bar", title: "H  X2D II   |   HASSLE KAM CN", sub: "48mm  f/2.0  1/500s  ISO 100  ·  55.8 MP" },
    { id: "luna", label: "LUNA.4I 标志", cls: "luna", title: "✦  L U N A . 4 I  ·  A I  H D R", sub: "XPAN  ·  24mm  f/1.8  1/160s  ISO 100" },
    { id: "noel-bokeh", label: "圣诞彩晕", cls: "noel-bokeh", title: "✦  NOEL BOKEH  ·  圣诞彩晕  ✦", sub: "Hassle Kam 8.0 Noel  ·  24mm  f/1.48  ISO 200" },
    { id: "noel-snow", label: "冬日落雪", cls: "noel-snow", title: "✦  WINTER SNOW  ·  冬日落雪  ✦", sub: "Hassle Kam 8.0 Noel  ·  24mm  f/1.8  ISO 100" },
    { id: "noel-pine", label: "松枝红果", cls: "noel-pine", title: "✦  PINE & BERRY  ·  松枝红果  ✦", sub: "Hassle Kam 8.0 Noel  ·  48mm  f/2.0  ISO 80" },
    { id: "noel-red", label: "北欧红韵", cls: "noel-red", title: "✦  NORDIC NOEL  ·  北欧红韵  ✦", sub: "Hassle Kam 8.0 Noel  ·  24mm  f/1.8  ISO 160" },
    { id: "noel-starlight", label: "星芒金夜", cls: "noel-starlight", title: "✦  STARLIGHT 8.0  ·  星芒金夜  ✦", sub: "Hassle Kam 8.0 Noel  ·  24mm  f/4.0  12 Rays" },
    { id: "none", label: "无相框原图", cls: "", title: "", sub: "纯净成片直出 · 无水印边框" }
  ];

  const frameChips = document.getElementById("frame-chips");
  const frameCanvas = document.getElementById("frame-canvas");
  const frameTitle = document.getElementById("frame-title");
  const frameSub = document.getElementById("frame-sub");

  if (frameChips && frameCanvas) {
    FRAMES.forEach((f, idx) => {
      const btn = document.createElement("button");
      btn.className = "chip" + (idx === 0 ? " active" : "") + (f.id.startsWith("noel-") ? " gold" : "");
      btn.textContent = f.label;
      btn.addEventListener("click", () => {
        frameChips.querySelectorAll(".chip").forEach((c) => c.classList.remove("active"));
        btn.classList.add("active");
        frameCanvas.className = "frame-canvas" + (f.cls ? " " + f.cls : "");
        if (f.id === "none") {
          frameCanvas.style.padding = "0";
          frameTitle.textContent = "";
          frameSub.textContent = "";
        } else {
          frameCanvas.style.padding = "";
          frameTitle.textContent = f.title;
          frameSub.textContent = f.sub;
        }
      });
      frameChips.appendChild(btn);
    });
  }

  /* ---------- 11 Official Icons Interactive Switcher ---------- */
  const ICONS = [
    { file: "default.png", name: "默认" },
    { file: "noel-hat.png", name: "圣诞帽" },
    { file: "noel-snow.png", name: "落雪" },
    { file: "noel-pine.png", name: "松枝" },
    { file: "noel-lights.png", name: "暖灯" },
    { file: "noel-red.png", name: "北欧红" },
    { file: "noel-snowflake.png", name: "雪花" },
    { file: "noel-scarf.png", name: "围巾" },
    { file: "noel-reindeer.png", name: "驯鹿" },
    { file: "noel-frost.png", name: "冰霜" },
    { file: "noel-laurel.png", name: "月桂" }
  ];

  const iconsGrid = document.getElementById("icons-grid");
  const hsIcon = document.getElementById("hs-active-icon");
  const hsCaption = document.getElementById("hs-caption");

  if (iconsGrid) {
    ICONS.forEach((ic, idx) => {
      const btn = document.createElement("button");
      btn.className = "icon-tile" + (idx === 0 ? " active" : "");
      btn.innerHTML = `<img src="assets/icons/${ic.file}" alt="${ic.name}"><span>${ic.name}</span>`;
      btn.addEventListener("click", () => {
        iconsGrid.querySelectorAll(".icon-tile").forEach((t) => t.classList.remove("active"));
        btn.classList.add("active");
        if (hsIcon) hsIcon.src = `assets/icons/${ic.file}`;
        if (hsCaption) hsCaption.textContent = `当前主屏幕图标：${ic.name}`;
      });
      iconsGrid.appendChild(btn);
    });
  }

  /* ---------- Widgets Dark / Light Toggle ---------- */
  const widgetsGrid = document.getElementById("widgets-grid");
  document.querySelectorAll("[data-widget-theme]").forEach((btn) => {
    btn.addEventListener("click", () => {
      document.querySelectorAll("[data-widget-theme]").forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      widgetsGrid?.classList.toggle("light", btn.dataset.widgetTheme === "light");
    });
  });

  /* ---------- Install Tabs ---------- */
  document.querySelectorAll("[data-install-tab]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const target = btn.dataset.installTab;
      document.querySelectorAll("[data-install-tab]").forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      document.querySelectorAll(".install-panel").forEach((p) => {
        p.classList.toggle("active", p.id === `panel-${target}`);
      });
    });
  });
})();
