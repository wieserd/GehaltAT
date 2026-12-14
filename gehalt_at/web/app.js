/* GehaltAT 2026 Offline Web UI */

const MONTH_NAMES = ["Jän", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"];

const SECTION_TITLES = {
  uebersicht: "Übersicht (Brutto-Netto)",
  sonderzahlungen: "13. & 14. Gehalt",
  kuendigung: "Kündigung & Stichtag",
  gehaltszettel: "Gehaltszettel (PDF)",
  jahresverlauf: "Jahresverlauf & Tarif 2026",
};

const state = {
  section: "uebersicht",
  options: null,
  salaryInput: null,
  terminationInput: null,
  payslipMonth: 6,
  payslipConsiderTermination: true,
  result: null,
  ui: {
    showAllowances: false,
    showExtras: false,
    showSVDetails: false,
    showAnnualLohnzettel: true,
    pdfMessage: null,
    pdfError: null,
  },
  calcTimer: null,
  copyTimer: null,
};

// MARK: - Formatting helpers (de_AT)

function formatNumberAT(value, decimals = 2) {
  const num = Number.isFinite(value) ? value : 0;
  return new Intl.NumberFormat("de-AT", {
    minimumFractionDigits: decimals,
    maximumFractionDigits: decimals,
  }).format(num);
}

function eur(value) {
  const v = Math.abs(value) < 0.005 ? 0 : value;
  const sign = v < 0 ? "-" : "";
  return `${sign}${formatNumberAT(Math.abs(v), 2)} €`;
}

function signedEur(value) {
  const absStr = eur(Math.abs(value));
  if (value > 0.005) return `+${absStr}`;
  if (value < -0.005) return `-${absStr}`;
  return absStr;
}

function signedIfNeg(value) {
  return value < -0.005 ? `-${eur(Math.abs(value))}` : eur(value);
}

function pct(value) {
  return `${formatNumberAT(value * 100, 2)} %`;
}

function daysFmt(value) {
  const rounded = Math.round(value * 100) / 100;
  const isInt = Math.abs(rounded - Math.round(rounded)) < 0.005;
  return new Intl.NumberFormat("de-AT", {
    minimumFractionDigits: isInt ? 0 : 0,
    maximumFractionDigits: 2,
  }).format(Math.abs(rounded) < 0.005 ? 0 : rounded);
}

function shortDate(isoDateStr) {
  if (!isoDateStr) return "–";
  const parts = String(isoDateStr).slice(0, 10).split("-");
  if (parts.length !== 3) return isoDateStr;
  return `${parts[2]}.${parts[1]}.${parts[0]}`;
}

function esc(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function roundCents(v) {
  return Math.round((v + Number.EPSILON) * 100) / 100;
}

function effectiveSZBrutto(salary, kind) {
  const custom = kind === "uz" ? salary.customUZBrutto : salary.customWRBrutto;
  if (custom !== null && custom !== undefined) return Math.max(0, custom);
  const gross = Math.max(0, salary.grossMonthly);
  const uep = Math.max(0, salary.ueberstundenpauschaleMonat);
  if (salary.gehaltsmodell === "ueberstundenpauschale") {
    return salary.uepInSonderzahlungen ? gross + uep : gross;
  }
  return gross;
}

function salaryAtMonth(salary, month) {
  let gross = salary.grossMonthly;
  let uep = salary.ueberstundenpauschaleMonat;
  const sorted = (salary.gehaltsanpassungen || [])
    .map((a, idx) => ({ a, idx }))
    .sort((x, y) => x.a.effectiveMonth - y.a.effectiveMonth || x.idx - y.idx);
  for (const { a } of sorted) {
    if (a.effectiveMonth <= month) {
      gross = Math.max(0, a.newGrossMonthly);
      if (a.newUeberstundenpauschale !== null && a.newUeberstundenpauschale !== undefined) {
        uep = Math.max(0, a.newUeberstundenpauschale);
      }
    }
  }
  return { ...salary, grossMonthly: gross, ueberstundenpauschaleMonat: uep };
}

// MARK: - API Calls & Native Swift Bridge

async function fetchDefaults() {
  const res = await fetch("/api/defaults");
  const data = await res.json();
  state.salaryInput = data.salaryInput;
  state.terminationInput = data.terminationInput;
  state.payslipMonth = data.payslipMonth;
  state.payslipConsiderTermination = data.payslipConsiderTermination;
  state.options = data.options;
  await recalculateNow();
}

function currentRequestPayload() {
  return {
    salaryInput: state.salaryInput,
    terminationInput: state.terminationInput,
    payslipMonth: state.payslipMonth,
    payslipConsiderTermination: state.payslipConsiderTermination,
  };
}

async function recalculateNow() {
  const res = await fetch("/api/calculate", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(currentRequestPayload()),
  });
  if (!res.ok) return;
  state.result = await res.json();
  renderAll();
}

function scheduleRecalculate(immediate = false) {
  if (state.calcTimer) clearTimeout(state.calcTimer);
  if (immediate) {
    recalculateNow();
  } else {
    state.calcTimer = setTimeout(recalculateNow, 45);
  }
}

function hasNativeBridge() {
  return Boolean(window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.gehaltAT);
}

window.__gehaltATBridgeCallback = function (event) {
  if (!event) return;
  if (event.type === "pdfSaved") {
    state.ui.pdfError = null;
    state.ui.pdfMessage = `PDF gespeichert: ${event.filename}`;
    renderSection();
  } else if (event.type === "pdfOpened") {
    state.ui.pdfError = null;
    state.ui.pdfMessage = `PDF in Vorschau geöffnet: ${event.filename}`;
    renderSection();
  } else if (event.type === "pdfError") {
    state.ui.pdfError = event.message || "PDF konnte nicht erstellt werden.";
    renderSection();
  } else if (event.type === "jsonCopied") {
    showCopiedBadge();
  }
};

function showCopiedBadge() {
  const btn = document.getElementById("copyJsonBtn");
  const lbl = document.getElementById("copyJsonLabel");
  if (!btn || !lbl) return;
  lbl.textContent = "JSON kopiert ✓";
  btn.classList.add("btn-success");
  if (state.copyTimer) clearTimeout(state.copyTimer);
  state.copyTimer = setTimeout(() => {
    lbl.textContent = "Copy JSON";
    btn.classList.remove("btn-success");
  }, 2000);
}

async function copySectionJSON() {
  const res = await fetch(`/api/export-json/${state.section}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(currentRequestPayload()),
  });
  if (!res.ok) return;
  const data = await res.json();
  const jsonText = data.json || "{}";

  if (hasNativeBridge()) {
    window.webkit.messageHandlers.gehaltAT.postMessage({
      action: "copyText",
      text: jsonText,
    });
    showCopiedBadge();
    return;
  }

  try {
    await navigator.clipboard.writeText(jsonText);
    showCopiedBadge();
  } catch {
    const ta = document.createElement("textarea");
    ta.value = jsonText;
    document.body.appendChild(ta);
    ta.select();
    document.execCommand("copy");
    document.body.removeChild(ta);
    showCopiedBadge();
  }
}

async function exportPayslipPDF(mode) {
  state.ui.pdfError = null;
  state.ui.pdfMessage = null;

  if (hasNativeBridge()) {
    window.webkit.messageHandlers.gehaltAT.postMessage({
      action: mode === "save" ? "savePDF" : "previewPDF",
      payload: currentRequestPayload(),
    });
    return;
  }

  const res = await fetch("/api/payslip/pdf", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(currentRequestPayload()),
  });
  if (!res.ok) {
    state.ui.pdfError = "PDF konnte nicht erstellt werden.";
    renderSection();
    return;
  }
  const filename = res.headers.get("X-Payslip-Filename") || "Gehaltszettel.pdf";
  const blob = await res.blob();
  const url = URL.createObjectURL(blob);
  if (mode === "save") {
    const a = document.createElement("a");
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    state.ui.pdfMessage = `PDF gespeichert: ${filename}`;
  } else {
    window.open(url, "_blank");
    state.ui.pdfMessage = `PDF geöffnet: ${filename}`;
  }
  renderSection();
}

// MARK: - Reusable HTML Builders

function sectionCard(title, subtitle, badge, bodyHtml) {
  return `
    <section class="section-card">
      <div class="card-header">
        <div>
          <h2 class="card-title">${esc(title)}</h2>
          ${subtitle ? `<div class="card-subtitle">${esc(subtitle)}</div>` : ""}
        </div>
        ${badge ? `<span class="pill-badge">${esc(badge)}</span>` : ""}
      </div>
      ${bodyHtml}
    </section>
  `;
}

function currencyRow(label, value, { detail = null, isBold = false, colorClass = "c-primary", extraClass = "" } = {}) {
  return `
    <div class="currency-row ${isBold ? "bold" : ""} ${extraClass}">
      <div class="cr-left">
        <span class="cr-label">${esc(label)}</span>
        ${detail ? `<span class="cr-detail">${esc(detail)}</span>` : ""}
      </div>
      <span class="cr-value mono ${colorClass}">${esc(value)}</span>
    </div>
  `;
}

function infoBanner(text, style = "info") {
  const icon = style === "warning" ? "⚠" : style === "success" ? "✓" : "ℹ";
  return `
    <div class="info-banner ${style}">
      <span class="banner-icon">${icon}</span>
      <div>${esc(text)}</div>
    </div>
  `;
}

function kpiCard(title, value, subtitle, colorClass = "c-accent") {
  return `
    <div class="kpi-card">
      <div class="kpi-title">${esc(title)}</div>
      <div class="kpi-value mono ${colorClass}">${esc(value)}</div>
      ${subtitle ? `<div class="kpi-sub">${esc(subtitle)}</div>` : ""}
    </div>
  `;
}

function lohnzettelCard(title, subtitle, b) {
  return sectionCard(
    title,
    subtitle,
    "L16-Schema",
    `
      <div class="sub-caption">Laufende Bezüge &amp; Abzüge</div>
      ${currencyRow("Bezüge ohne § 26 EStG / Entgelt", eur(b.bezuegeOhne26Entgelt), { detail: "Steuer- & SV-Ausgangsbasis (inkl. Sachbezug, ohne § 26)" })}
      ${currencyRow("Zulagen, Zuschläge § 68 EStG", eur(b.zulagenZuschlaege68), { detail: "Steuerfreier Anteil (SFN / SEG / ÜSt-Zuschläge)" })}
      ${currencyRow("Steuerfrei § 26 EStG", eur(b.steuerfrei26), { detail: "SV- & LSt-frei (Diäten, km-Geld, Telearbeit)" })}
      ${currencyRow("Steuerfrei § 3 und § 124 EStG", eur(b.steuerfrei3Und124), { detail: "Z. B. Essensbons, Jobticket, Mitarbeiterprämie" })}
      ${currencyRow("SV-Beitrag lfd.", `-${eur(b.svBeitragLaufend)}`, { colorClass: "c-orange" })}
      ${currencyRow("LSt-Beitrag lfd.", `-${eur(b.lstBeitragLaufend)}`, { colorClass: "c-red" })}
      <hr class="divider" />
      <div class="sub-caption">Sonderzahlungen &amp; sonstige Bezüge (§ 67 EStG)</div>
      ${currencyRow("Bezüge § 67 (1, 2) EStG", signedEur(b.bezuege67Abs1Und2), { detail: "13./14. Gehalt & Boni innerhalb Jahressechstel" })}
      ${currencyRow("Jahressechstel", eur(b.jahressechstel), { detail: "Begünstigter Rahmen (1/6 laufender Jahresbezüge)" })}
      ${currencyRow("Überhang § 67 (1, 2) EStG", eur(b.ueberhang67Abs1Und2), {
        detail: "Über Jahressechstel → Besteuerung zum Tarif",
        colorClass: b.ueberhang67Abs1Und2 > 0 ? "c-orange" : "c-primary",
      })}
      ${currencyRow("Bezüge § 67 (3-8) EStG", eur(b.bezuege67Abs3Bis8), { detail: "Z. B. Abfertigung, Urlaubsersatzleistung, Nachzahlungen" })}
      ${currencyRow("SV Beitrag SZ", signedEur(-b.svBeitragSZ), { colorClass: "c-orange" })}
      ${currencyRow("LSt Beitrag SZ", signedEur(-b.lstBeitragSZ), { colorClass: "c-red" })}
      <hr class="divider" />
      <div class="highlight-box highlight-green">
        ${currencyRow("Endbetrag Netto", eur(b.endbetragNetto), {
          isBold: true,
          colorClass: b.endbetragNetto >= 0 ? "c-green" : "c-red",
        })}
      </div>
    `
  );
}

function adjustmentsCard() {
  const s = state.salaryInput;
  const annual = state.result.annualResult;
  const adjs = s.gehaltsanpassungen || [];

  const rowsHtml = adjs.length === 0
    ? `<div class="cr-detail">Keine unterjährigen Gehaltsanpassungen hinterlegt. Fügen Sie oben eine KV-Erhöhung, Beförderung oder Teilzeitänderung hinzu.</div>`
    : adjs
        .map((adj) => {
          const monthOpts = Array.from({ length: 11 }, (_, i) => i + 2)
            .map((m) => `<option value="${m}" ${adj.effectiveMonth === m ? "selected" : ""}>ab ${MONTH_NAMES[m - 1]}</option>`)
            .join("");
          const uepField = s.gehaltsmodell === "ueberstundenpauschale"
            ? `<div class="input-inline">
                 <span class="field-label">ÜP:</span>
                 <input type="number" step="10" min="0" class="w-sm mono" data-adj-field="newUeberstundenpauschale" data-adj-id="${esc(adj.id)}" value="${adj.newUeberstundenpauschale ?? s.ueberstundenpauschaleMonat}" />
                 <span class="field-label">€</span>
               </div>`
            : "";
          return `
            <div class="adj-row">
              <input type="text" data-adj-field="bezeichnung" data-adj-id="${esc(adj.id)}" value="${esc(adj.bezeichnung)}" />
              <select data-adj-field="effectiveMonth" data-adj-id="${esc(adj.id)}">${monthOpts}</select>
              <div class="input-inline">
                <input type="number" step="10" min="0" class="w-md mono" data-adj-field="newGrossMonthly" data-adj-id="${esc(adj.id)}" value="${adj.newGrossMonthly}" />
                <span class="field-label">€</span>
              </div>
              ${uepField}
              <button class="btn-danger-icon" title="Entfernen" data-remove-adj="${esc(adj.id)}">✕</button>
            </div>
          `;
        })
        .join("");

  const szModiOpts = state.options.szBemessungsModi
    .map((m) => `<option value="${esc(m.id)}" ${s.szBemessungsModus === m.id ? "selected" : ""}>${esc(m.label)}</option>`)
    .join("");

  const extraSection = adjs.length > 0
    ? `
      <hr class="divider" />
      <div class="field-group">
        <span class="field-label">Bemessung 13. &amp; 14. Gehalt bei unterjähriger Änderung</span>
        <select data-salary-str="szBemessungsModus">${szModiOpts}</select>
      </div>
      ${annual.sonderzahlungen.totalSechstelueberhang > 0
        ? infoBanner(
            `Kontrollsechstel-Überhang (${eur(annual.sonderzahlungen.totalSechstelueberhang)}): Durch die unterjährige Erhöhung übersteigen 13./14. Gehalt 1/6 der tatsächlichen Jahresbezüge (§ 77 Abs. 4a EStG) – der Überhang wird zum Tarif nachversteuert.`,
            "warning"
          )
        : ""}
      ${annual.estimatedANVRefund > 0
        ? infoBanner(
            `Geschätzte Arbeitnehmerveranlagung (ANV): Durch die schwankenden Monatsbezüge wurden monatlich ca. ${eur(annual.estimatedANVRefund)} mehr LSt einbehalten als nach Jahrestarif fällig (mögliche Steuergutschrift im Lohnsteuerausgleich).`,
            "success"
          )
        : ""}
    `
    : "";

  return sectionCard(
    "Gehaltsanpassungen während des Jahres",
    "KV-Erhöhung, Beförderung oder Teilzeitwechsel ab einem bestimmten Monat",
    adjs.length > 0 ? `${adjs.length} Anpassung(en)` : null,
    `
      <div class="quick-bar">
        <span class="quick-bar-label">Hinzufügen:</span>
        <button class="btn btn-sm" data-add-adj="5:3:KV-Erhöhung (+3 %)">+3 % KV (ab Mai)</button>
        <button class="btn btn-sm" data-add-adj="7:5:Gehaltserhöhung (+5 %)">+5 % (ab Jul)</button>
        <button class="btn btn-sm" data-add-adj="7:10:Beförderung (+10 %)">+10 % (ab Jul)</button>
        <button class="btn btn-primary btn-sm" data-add-adj="7::Anpassung">Eigene Anpassung</button>
      </div>
      ${rowsHtml}
      ${extraSection}
    `
  );
}

// MARK: - Donut SVG Chart

function buildDonutCard(result) {
  const total = Math.max(1, result.annualGrossCash);
  const slices = [
    { name: "Netto", amount: Math.max(0, result.annualNetto), color: "var(--green)" },
    { name: "Sozialversicherung", amount: Math.max(0, result.annualSV), color: "var(--orange)" },
    { name: "Lohnsteuer", amount: Math.max(0, result.annualLohnsteuer), color: "var(--red)" },
  ];

  const r = 72;
  const cx = 95;
  const cy = 95;
  const circumference = 2 * Math.PI * r;
  let offset = 0;

  const circles = slices
    .map((sl) => {
      const frac = sl.amount / total;
      const len = Math.max(0, frac * circumference - (frac > 0.01 ? 2 : 0));
      const el = `<circle cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="${sl.color}" stroke-width="24" stroke-dasharray="${len.toFixed(2)} ${circumference.toFixed(2)}" stroke-dashoffset="${(-offset).toFixed(2)}" transform="rotate(-90 ${cx} ${cy})" />`;
      offset += frac * circumference;
      return el;
    })
    .join("");

  const legend = slices
    .map(
      (sl) => `
      <div class="legend-item">
        <div class="legend-left">
          <span class="legend-dot" style="background:${sl.color}"></span>
          <span>${esc(sl.name)}</span>
        </div>
        <div class="mono">
          <strong>${eur(sl.amount)}</strong>
          <span class="c-secondary">(${pct(sl.amount / total)})</span>
        </div>
      </div>`
    )
    .join("");

  return sectionCard(
    "Jahresverteilung",
    `Anteil am Jahresbrutto (${eur(result.annualGrossCash)})`,
    null,
    `
      <div class="donut-wrap">
        <svg viewBox="0 0 190 190" width="190" height="190">${circles}</svg>
        <div class="donut-center">
          <span class="donut-center-label">Nettoquote</span>
          <span class="donut-center-val mono">${pct(result.annualNetto / total)}</span>
        </div>
      </div>
      <div class="legend-list">${legend}</div>
    `
  );
}

// MARK: - Section Views

function renderUebersicht() {
  const s = state.salaryInput;
  const r = state.result.annualResult;
  const m = r.monthly;
  const sz = r.sonderzahlungen;
  const opts = state.options;

  const badge = m.sv.isGeringfuegig
    ? "Geringfügig"
    : m.sv.isCappedAtHBG
    ? "Über HBG"
    : opts.gehaltsmodelle.find((x) => x.id === s.gehaltsmodell)?.label || s.gehaltsmodell;

  const modellBtns = opts.gehaltsmodelle
    .map((mod) => `<button class="${s.gehaltsmodell === mod.id ? "active" : ""}" data-set-modell="${esc(mod.id)}">${esc(mod.label)}</button>`)
    .join("");

  const blOpts = opts.bundeslaender
    .map((b) => `<option value="${esc(b.id)}" ${s.bundesland === b.id ? "selected" : ""}>${esc(b.label)}</option>`)
    .join("");

  const uepOrAllInInput = s.gehaltsmodell === "ueberstundenpauschale"
    ? `<div class="field-group">
         <span class="field-label">Überstundenpauschale (€/Monat)</span>
         <div class="input-inline">
           <input type="number" step="50" min="0" class="w-md mono" data-salary-num="ueberstundenpauschaleMonat" value="${s.ueberstundenpauschaleMonat}" />
           <span class="field-label">€</span>
         </div>
       </div>`
    : s.gehaltsmodell === "allIn"
    ? `<div class="field-group">
         <span class="field-label">KV- / Grundgehalt laut Dienstzettel (€)</span>
         <div class="input-inline">
           <input type="number" step="50" min="0" class="w-md mono" data-salary-num="allInGrundgehaltMonat" value="${s.allInGrundgehaltMonat}" />
           <span class="field-label">€</span>
         </div>
       </div>`
    : "";

  const presets = [2000, 3000, 3500, 4500, 6000, 8000]
    .map((p) => `<button class="btn btn-sm" data-preset-gross="${p}">${eur(p)}</button>`)
    .join("");

  const uepBlock = s.gehaltsmodell !== "normal"
    ? `
      <hr class="divider" />
      <div class="form-grid">
        <span class="grid-label">${s.gehaltsmodell === "ueberstundenpauschale" ? "Pauschalierte Überstunden / Monat" : "Geleistete Überstunden / Monat (für § 68)"}</span>
        <div class="input-inline">
          <input type="number" step="1" min="0" class="w-sm mono" data-salary-num="pauschalierteUeberstunden" value="${s.pauschalierteUeberstunden}" />
          <span class="field-label">Std. · Teiler:</span>
          <input type="number" step="1" min="1" class="w-sm mono" data-salary-num="ueberstundenTeiler" value="${s.ueberstundenTeiler}" />
        </div>
      </div>
      <label class="checkbox-row">
        <input type="checkbox" data-salary-bool="autoExtractParagraph68Abs2" ${s.autoExtractParagraph68Abs2 ? "checked" : ""} />
        <span>Steuerfreie Überstundenzuschläge § 68 Abs. 2 automatisch herausrechnen (2026: max. 15 Std. / 170 €)</span>
      </label>
      ${s.gehaltsmodell === "ueberstundenpauschale"
        ? `<label class="checkbox-row">
             <input type="checkbox" data-salary-bool="uepInSonderzahlungen" ${s.uepInSonderzahlungen ? "checked" : ""} />
             <span>Überstundenpauschale auch in 13. &amp; 14. Gehalt einrechnen</span>
           </label>`
        : ""}
      <div class="highlight-box highlight-accent">
        ${currencyRow(
          s.gehaltsmodell === "ueberstundenpauschale" ? "Grundgehalt" : "KV-/Grundgehalt (Dienstzettel)",
          eur(m.grundgehaltBrutto)
        )}
        ${currencyRow(
          s.gehaltsmodell === "ueberstundenpauschale" ? "Überstundenpauschale" : "All-In-Überzahlung / Mehrleistungsanteil",
          eur(m.uepOderAllInAnteil)
        )}
        ${m.zulagen68AutoAusUEP > 0 ? currencyRow("Davon steuerfrei § 68 Abs. 2 (50%-Zuschlag)", eur(m.zulagen68AutoAusUEP), { colorClass: "c-blue" }) : ""}
        <hr class="divider" />
        ${currencyRow("Resultierender Endbetrag Brutto (laufend)", eur(m.resultierenderEndbetragBrutto), { isBold: true, colorClass: "c-accent" })}
      </div>
    `
    : "";

  const wienBanner = s.bundesland === "wien"
    ? infoBanner(
        "Wien 2026: Der Dienstnehmer-Wohnbauförderungsbeitrag beträgt in Wien 0,75 % (statt 0,50 % in den übrigen Bundesländern) → 18,32 % SV laufend. Auf Sonderzahlungen bleibt der SV-Satz österreichweit 17,07 %.",
        "info"
      )
    : "";

  const pendlerOpts = opts.pendlerTypen
    .map((pt) => `<option value="${esc(pt.id)}" ${s.pendlerpauschale === pt.id ? "selected" : ""}>${esc(pt.label)}</option>`)
    .join("");

  const inputCard = sectionCard(
    "Eingaben (Gehaltsmodell, Überstundenpauschale / All-In & Bundesland)",
    "Berechnung nach österreichischem Recht 2026",
    badge,
    `
      <div class="field-group">
        <span class="field-label">Gehaltsmodell</span>
        <div class="segmented">${modellBtns}</div>
      </div>

      <div class="field-row">
        <div class="field-group">
          <span class="field-label">${s.gehaltsmodell === "allIn" ? "All-In Gesamtbrutto (€/Monat)" : "Grundgehalt brutto (€/Monat)"}</span>
          <div class="input-inline">
            <input type="number" step="50" min="0" class="w-md mono" data-salary-num="grossMonthly" value="${s.grossMonthly}" />
            <span class="field-label">€ / Monat</span>
          </div>
        </div>
        ${uepOrAllInInput}
        <div class="field-group" style="margin-left:auto">
          <span class="field-label">Bundesland (Wohnbauförderung)</span>
          <select data-salary-str="bundesland">${blOpts}</select>
        </div>
      </div>

      <input type="range" min="500" max="12000" step="50" id="grossSlider" value="${Math.min(12000, Math.max(500, s.grossMonthly))}" />

      <div class="quick-bar">
        <span class="quick-bar-label">Schnellwahl:</span>
        ${presets}
      </div>

      ${uepBlock}
      ${wienBanner}

      <details class="disclosure" data-disclosure="showAllowances" ${state.ui.showAllowances ? "open" : ""}>
        <summary>Zulagen &amp; steuerfreie Bezüge (§ 68, § 26, § 3/§ 124, § 67 Abs. 3–8)</summary>
        <div class="disclosure-body">
          <div class="form-grid">
            <span class="grid-label">Zulagen, Zuschläge § 68 EStG (€/Mo)</span>
            <div class="input-inline">
              <input type="number" step="10" min="0" class="w-md mono" data-salary-num="zulagenZuschlaege68ManuellMonat" value="${s.zulagenZuschlaege68ManuellMonat}" />
              <span class="field-label">SFN / SEG (bis 400 € LSt-frei, SV-pflichtig)</span>
            </div>
            <span class="grid-label">Steuerfrei § 26 EStG (€/Mo)</span>
            <div class="input-inline">
              <input type="number" step="10" min="0" class="w-md mono" data-salary-num="steuerfrei26Monat" value="${s.steuerfrei26Monat}" />
              <span class="field-label">Diäten, km-Geld, Telearbeit (SV- &amp; LSt-frei)</span>
            </div>
            <span class="grid-label">Steuerfrei § 3 und § 124 EStG (€/Mo)</span>
            <div class="input-inline">
              <input type="number" step="10" min="0" class="w-md mono" data-salary-num="steuerfrei3Und124Monat" value="${s.steuerfrei3Und124Monat}" />
              <label class="checkbox-row">
                <input type="checkbox" data-salary-bool="steuerfrei3Und124SVPflichtig" ${s.steuerfrei3Und124SVPflichtig ? "checked" : ""} />
                <span>SV-pflichtig (z. B. Mitarbeiterprämie 2026)</span>
              </label>
            </div>
            <span class="grid-label">Bezüge § 67 (3-8) EStG (€/Jahr)</span>
            <div class="input-inline">
              <input type="number" step="100" min="0" class="w-md mono" data-salary-num="bezuege67Abs3Bis8Jahr" value="${s.bezuege67Abs3Bis8Jahr}" />
              <span class="field-label">Abfertigung, Nachzahlungen (6 % LSt, SV-frei)</span>
            </div>
          </div>
        </div>
      </details>

      <details class="disclosure" data-disclosure="showExtras" ${state.ui.showExtras ? "open" : ""}>
        <summary>Absetzbeträge &amp; Extras (Pendler, Kinder, Sachbezug)</summary>
        <div class="disclosure-body">
          <div class="form-grid">
            <span class="grid-label">Pendlerpauschale</span>
            <select data-salary-str="pendlerpauschale">${pendlerOpts}</select>
            <span class="grid-label">Einfache Fahrtstrecke (km)</span>
            <div class="input-inline">
              <input type="number" step="1" min="0" max="300" class="w-sm mono" data-salary-int="pendlerKm" value="${s.pendlerKm}" />
              <span class="field-label">km</span>
              ${s.pendlerpauschale !== "keine" && s.pendlerKm > 0
                ? `<span class="c-green" style="font-size:12px">Pendlereuro 2026: ${eur(s.pendlerKm * 6)}/Jahr</span>`
                : ""}
            </div>
            <span class="grid-label">Kinder unter 18 (Familienbonus)</span>
            <div class="input-inline">
              <input type="number" step="1" min="0" max="10" class="w-sm mono" data-salary-int="kinderUnter18" value="${s.kinderUnter18}" />
              <span class="field-label">Kind(er) (2.000,16 €/J)</span>
            </div>
            <span class="grid-label">Kinder ab 18 (Familienbonus)</span>
            <div class="input-inline">
              <input type="number" step="1" min="0" max="10" class="w-sm mono" data-salary-int="kinderAb18" value="${s.kinderAb18}" />
              <span class="field-label">Kind(er) (700,08 €/J)</span>
            </div>
            <span class="grid-label">Aufteilung / Absetzbetrag</span>
            <div class="field-group">
              <label class="checkbox-row">
                <input type="checkbox" data-salary-bool="familienbonusHalb" ${s.familienbonusHalb ? "checked" : ""} />
                <span>Halber Familienbonus (50 %)</span>
              </label>
              <label class="checkbox-row">
                <input type="checkbox" data-salary-bool="alleinverdienerOderErzieher" ${s.alleinverdienerOderErzieher ? "checked" : ""} />
                <span>Alleinverdiener-/Alleinerzieherabsetzbetrag (AVAB/AEAB)</span>
              </label>
            </div>
            <span class="grid-label">Sachbezug (€/Monat, z. B. Dienstauto)</span>
            <input type="number" step="10" min="0" class="w-md mono" data-salary-num="sachbezugMonthly" value="${s.sachbezugMonthly}" />
          </div>
        </div>
      </details>
    `
  );

  const lohnzettelToggle = `
    <div style="display:flex;align-items:center;gap:12px;margin-bottom:8px">
      <span class="field-label">Lohnzettel-Darstellung:</span>
      <div class="segmented">
        <button class="${state.ui.showAnnualLohnzettel ? "active" : ""}" data-lz-annual="true">Gesamtjahr (14×)</button>
        <button class="${!state.ui.showAnnualLohnzettel ? "active" : ""}" data-lz-annual="false">Monat (laufend)</button>
      </div>
    </div>
    ${lohnzettelCard(
      state.ui.showAnnualLohnzettel ? "Lohnzettel-Aufschlüsselung (Gesamtjahr)" : "Lohnzettel-Aufschlüsselung (Monat laufend)",
      "Alle gesetzlichen Kennzahlen gemäß L16 / EStG einzeln ausgewiesen",
      state.ui.showAnnualLohnzettel ? r.lohnzettelJahr : m.lohnzettel
    )}
  `;

  const uz = sz.urlaubszuschuss;
  const wr = sz.weihnachtsremuneration;
  const breakdownCard = sectionCard(
    "Detailabrechnung (Brutto → Abzüge → Netto)",
    `Grenzsteuersatz: ${pct(m.marginalTaxRate)} · Absetzbeträge: ${eur(m.annualCreditsTotal)}/Jahr`,
    null,
    `
      <table class="data-table mono">
        <thead>
          <tr>
            <th>Position</th>
            <th>Monat (lfd.)</th>
            <th>13. (UZ)</th>
            <th>14. (WR)</th>
            <th>Jahr (ges.)</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>Brutto (Geldbezug)</td>
            <td>${eur(m.grossCash)}</td>
            <td>${eur(uz.gross)}</td>
            <td>${eur(wr.gross)}</td>
            <td><strong>${eur(r.annualGrossCash)}</strong></td>
          </tr>
          ${m.sachbezug > 0 ? `
          <tr class="c-secondary">
            <td>Sachbezug (unbar)</td>
            <td>${eur(m.sachbezug)}</td>
            <td>–</td>
            <td>–</td>
            <td>${eur(m.sachbezug * 12)}</td>
          </tr>` : ""}
          <tr class="c-orange">
            <td>Sozialversicherung (DN)</td>
            <td>-${eur(m.sv.total)}</td>
            <td>-${eur(uz.sv.total)}</td>
            <td>-${eur(wr.sv.total)}</td>
            <td>-${eur(r.annualSV)}</td>
          </tr>
          <tr class="c-red">
            <td>Lohnsteuer</td>
            <td>-${eur(m.lohnsteuer)}</td>
            <td>-${eur(uz.lohnsteuerTotal)}</td>
            <td>-${eur(wr.lohnsteuerTotal)}</td>
            <td>-${eur(r.annualLohnsteuer)}</td>
          </tr>
          <tr>
            <td><strong>Endbetrag Netto</strong></td>
            <td class="c-green"><strong>${eur(m.netto)}</strong></td>
            <td class="c-green"><strong>${eur(uz.netto)}</strong></td>
            <td class="c-green"><strong>${eur(wr.netto)}</strong></td>
            <td class="c-green"><strong>${eur(r.annualNetto)}</strong></td>
          </tr>
        </tbody>
      </table>

      <details class="disclosure" data-disclosure="showSVDetails" ${state.ui.showSVDetails ? "open" : ""}>
        <summary>Sozialversicherung im Detail (Monat laufend vs. SZ)</summary>
        <div class="disclosure-body">
          ${currencyRow("Beitragsgrundlage laufend", eur(m.sv.beitragsgrundlage), { detail: m.sv.isCappedAtHBG ? "Gedeckelt mit HBG 6.930 €" : null })}
          ${currencyRow("Krankenversicherung (3,87 %)", eur(m.sv.kv))}
          ${currencyRow("Pensionsversicherung (10,25 %)", eur(m.sv.pv))}
          ${currencyRow(`Arbeitslosenversicherung (${pct(m.sv.avRate)})`, eur(m.sv.av), { detail: "Staffel § 2a AMPFG: 0 % / 1 % / 2 % / 2,95 %" })}
          ${currencyRow("Arbeiterkammerumlage (0,50 %)", eur(m.sv.ak), { detail: "Entfällt bei 13./14. Gehalt" })}
          ${currencyRow(`Wohnbauförderung (${s.bundesland === "wien" ? "0,75 % Wien" : "0,50 %"})`, eur(m.sv.wf), { detail: "Entfällt bei 13./14. Gehalt" })}
          <hr class="divider" />
          ${currencyRow("Gesamt-SV laufend", eur(m.sv.total), { isBold: true })}
        </div>
      </details>
    `
  );

  const firstKPI = r.hasMidYearAdjustments && r.monthlyBreakdown.length >= 12
    ? kpiCard(
        "Monatsnetto (Jän → Dez)",
        `${eur(r.monthlyBreakdown[0].netto)} → ${eur(r.monthlyBreakdown[11].netto)}`,
        `Brutto: ${eur(r.monthlyBreakdown[0].grossCash)} → ${eur(r.monthlyBreakdown[11].grossCash)}`,
        "c-green"
      )
    : kpiCard("Monatsnetto (laufend)", eur(m.netto), `Brutto: ${eur(m.grossCash)}`, "c-green");

  const finalCard = sectionCard(
    "Endergebnis – Auszahlung Netto",
    "Alle Beträge nach Abzug von Sozialversicherung und Lohnsteuer (inkl. Brutto-Vergleich)",
    "Endbetrag Netto",
    `
      <div class="kpi-grid">
        ${firstKPI}
        ${kpiCard("13. Gehalt (UZ)", eur(uz.netto), `Brutto: ${eur(uz.gross)} · Netto: ${eur(uz.netto)}`, "c-blue")}
        ${kpiCard("14. Gehalt (WR)", eur(wr.netto), `Brutto: ${eur(wr.gross)} · Netto: ${eur(wr.netto)}`, "c-indigo")}
        ${kpiCard("Endbetrag Jahresnetto (14×)", eur(r.annualNetto), `Jahresbrutto: ${eur(r.annualGrossCash)} · Ø ${eur(r.averageMonthlyNetto12)}/Mo`, "c-teal")}
      </div>
      ${r.estimatedANVRefund > 0
        ? currencyRow("Geschätzte ANV-Steuergutschrift (Lohnsteuerausgleich)", `+${eur(r.estimatedANVRefund)}`, {
            detail: `Monatlich einbehaltene LSt ${eur(r.annualLStWithheldMonthly)} − tatsächliche Jahres-Tarif-LSt ${eur(r.annualLStActualTariff)}`,
            isBold: true,
            colorClass: "c-green",
          })
        : ""}
    `
  );

  return `
    ${inputCard}
    ${adjustmentsCard()}
    <div>${lohnzettelToggle}</div>
    <div class="two-col-split">${buildDonutCard(r)}${breakdownCard}</div>
    ${finalCard}
  `;
}

function renderSonderzahlungen() {
  const s = state.salaryInput;
  const r = state.result.annualResult;
  const sz = r.sonderzahlungen;
  const bezuege67_12 = roundCents(sz.totalGross - sz.bezuege67Abs3Bis8Brutto - sz.totalSechstelueberhang);
  const ratio = sz.jahressechstel > 0 ? Math.min(1, (sz.totalGross - sz.bezuege67Abs3Bis8Brutto) / sz.jahressechstel) : 0;

  const uzVal = s.customUZBrutto !== null && s.customUZBrutto !== undefined ? s.customUZBrutto : effectiveSZBrutto(s, "uz");
  const wrVal = s.customWRBrutto !== null && s.customWRBrutto !== undefined ? s.customWRBrutto : effectiveSZBrutto(s, "wr");

  const szCardItem = (item, accentClass, note) =>
    sectionCard(
      item.label,
      null,
      item.sechstelueberhang > 0 ? "Überhang!" : "6 % Begünstigt",
      `
        ${currencyRow("Brutto", eur(item.gross), { isBold: true })}
        ${currencyRow("Davon im Jahressechstel", eur(item.withinJahressechstel))}
        ${item.sechstelueberhang > 0 ? currencyRow("Überhang § 67 (1, 2) EStG", eur(item.sechstelueberhang), { colorClass: "c-orange" }) : ""}
        <hr class="divider" />
        ${currencyRow("SV Beitrag SZ (17,07 %)", `-${eur(item.sv.total)}`, { colorClass: "c-orange" })}
        ${currencyRow("LSt Beitrag SZ (§ 67 begünstigt)", `-${eur(item.lohnsteuerBeguenstigt)}`, { colorClass: "c-red" })}
        ${item.lohnsteuerUeberhang > 0 ? currencyRow("LSt Überhang (Tarif)", `-${eur(item.lohnsteuerUeberhang)}`, { colorClass: "c-red" }) : ""}
        <hr class="divider" />
        ${currencyRow("Endbetrag Netto", eur(item.netto), { isBold: true, colorClass: accentClass })}
        <div class="cr-detail" style="margin-top:4px">${esc(note)}</div>
      `
    );

  return `
    ${sectionCard(
      "Sonderzahlungen anpassen & Bonus / § 67 simulieren",
      "Urlaubszuschuss (13. Gehalt), Weihnachtsremuneration (14. Gehalt), Prämien & § 67 (3–8) EStG",
      null,
      `
        <div class="form-grid">
          <span class="grid-label">13. Gehalt (Urlaubszuschuss)</span>
          <div class="input-inline">
            <input type="number" step="50" min="0" class="w-md mono" data-salary-opt-num="customUZBrutto" value="${uzVal}" />
            <span class="field-label">€ brutto</span>
          </div>
          <span class="grid-label">14. Gehalt (Weihnachtsgeld)</span>
          <div class="input-inline">
            <input type="number" step="50" min="0" class="w-md mono" data-salary-opt-num="customWRBrutto" value="${wrVal}" />
            <span class="field-label">€ brutto</span>
          </div>
          <span class="grid-label">Zusätzliche Prämie / Bonus</span>
          <div class="input-inline">
            <input type="number" step="50" min="0" class="w-md mono" data-salary-num="extraBonusBrutto" value="${s.extraBonusBrutto}" />
            <span class="field-label">€ brutto (prüft Sechstelüberhang)</span>
          </div>
          <span class="grid-label">Bezüge § 67 (3-8) EStG</span>
          <div class="input-inline">
            <input type="number" step="50" min="0" class="w-md mono" data-salary-num="bezuege67Abs3Bis8Jahr" value="${s.bezuege67Abs3Bis8Jahr}" />
            <span class="field-label">€ brutto (z. B. Abfertigung / Nachzahlung, 6 % LSt)</span>
          </div>
        </div>
        <div>
          <button class="btn btn-sm" id="resetSZBtn">Standardwerte zurücksetzen</button>
        </div>
      `
    )}

    ${sectionCard(
      "Berechnung Sonderzahlungen (§ 67 EStG 2026)",
      "Einzeln ausgewiesene gesetzliche Positionen vor dem Endbetrag Netto",
      sz.freigrenzeApplied ? "Freigrenze ≤ 2.615 €" : sz.einschleifregelungApplied ? "Einschleifregelung aktiv" : null,
      `
        <div class="progress-track">
          <div class="progress-fill ${sz.totalSechstelueberhang > 0 ? "warn" : ""}" style="width:${(ratio * 100).toFixed(1)}%"></div>
        </div>
        ${currencyRow("Bezüge § 67 (1, 2) EStG", eur(bezuege67_12), { detail: "Begünstigte Sonderzahlungen innerhalb Jahressechstel" })}
        ${currencyRow("Jahressechstel", eur(sz.jahressechstel), { detail: `SZ-HBG 2026: ${eur(sz.szHBGUsed)} / ${eur(sz.szHBGLimit)}` })}
        ${currencyRow("Überhang § 67 (1, 2) EStG", eur(sz.totalSechstelueberhang), {
          detail: "Wird zum laufenden Lohnsteuertarif besteuert",
          colorClass: sz.totalSechstelueberhang > 0 ? "c-orange" : "c-primary",
        })}
        ${currencyRow("Bezüge § 67 (3-8) EStG", eur(sz.bezuege67Abs3Bis8Brutto), { detail: "Abfertigung, Vergleichssummen, Nachzahlungen" })}
        <hr class="divider" />
        ${currencyRow("SV Beitrag SZ", `-${eur(sz.totalSV)}`, { colorClass: "c-orange" })}
        ${currencyRow("LSt Beitrag SZ", `-${eur(sz.totalLohnsteuer)}`, { colorClass: "c-red" })}
        ${sz.freigrenzeApplied
          ? infoBanner("Freigrenze 2026: Das Jahressechstel liegt bei höchstens 2.615 € – für begünstigte Sonderzahlungen fällt 0 € Lohnsteuer an (§ 67 Abs. 1 EStG).", "success")
          : sz.einschleifregelungApplied
          ? infoBanner("Einschleifregelung (§ 77 Abs. 4 EStG 2026): Die Lohnsteuer auf Sonderzahlungen wird mit maximal 30 % des den Sockelbetrag von 2.490 € übersteigenden Betrags gedeckelt.", "info")
          : ""}
        ${sz.totalSechstelueberhang > 0
          ? infoBanner(`Sechstelüberhang von ${eur(sz.totalSechstelueberhang)}: Der über das Jahressechstel hinausgehende Teil wird nicht mit 6 %, sondern nach dem regulären Lohnsteuertarif (Grenzsteuersatz ${pct(r.monthly.marginalTaxRate)}) versteuert.`, "warning")
          : ""}
      `
    )}

    <div class="cards-grid-3">
      ${szCardItem(sz.urlaubszuschuss, "c-blue", "Profitiert zuerst vom 620 € Freibetrag → höheres Netto als das 14. Gehalt.")}
      ${szCardItem(sz.weihnachtsremuneration, "c-indigo", "6 % fester Steuersatz nach Abzug SV (bis 25.000 € Bemessungsgrundlage).")}
      ${sz.extraBonus ? szCardItem(sz.extraBonus, "c-orange", sz.extraBonus.sechstelueberhang > 0 ? "Übersteigt das Jahressechstel → Sechstelüberhang wird zum Tarif versteuert." : "Liegt noch innerhalb des Jahressechstels.") : ""}
    </div>

    ${sectionCard(
      "Endergebnis Sonderzahlungen (Brutto & Netto)",
      "Gesamtauswertung 13., 14. Gehalt & sonstige Bezüge nach Abzug aller Abgaben",
      "Endbetrag Netto",
      `
        ${currencyRow("13. Gehalt (Urlaubszuschuss)", `Brutto: ${eur(sz.urlaubszuschuss.gross)}  |  Netto: ${eur(sz.urlaubszuschuss.netto)}`, { colorClass: "c-blue" })}
        ${currencyRow("14. Gehalt (Weihnachtsremuneration)", `Brutto: ${eur(sz.weihnachtsremuneration.gross)}  |  Netto: ${eur(sz.weihnachtsremuneration.netto)}`, { colorClass: "c-indigo" })}
        ${sz.extraBonus ? currencyRow(sz.extraBonus.label, `Brutto: ${eur(sz.extraBonus.gross)}  |  Netto: ${eur(sz.extraBonus.netto)}`, { colorClass: "c-orange" }) : ""}
        ${sz.bezuege67Abs3Bis8Brutto > 0 ? currencyRow("Bezüge § 67 (3-8) EStG", `Brutto: ${eur(sz.bezuege67Abs3Bis8Brutto)}  |  Netto: ${eur(sz.bezuege67Abs3Bis8Netto)}`) : ""}
        <hr class="divider" />
        ${currencyRow("Sonderzahlungen Brutto gesamt", eur(sz.totalGross), { isBold: true })}
        ${currencyRow("SV Beitrag SZ gesamt", `-${eur(sz.totalSV)}`, { colorClass: "c-orange" })}
        ${currencyRow("LSt Beitrag SZ gesamt", `-${eur(sz.totalLohnsteuer)}`, { colorClass: "c-red" })}
        <div class="highlight-box highlight-green">
          ${currencyRow("Endbetrag Netto (Sonderzahlungen gesamt)", eur(sz.totalNetto), { isBold: true, colorClass: "c-green" })}
        </div>
      `
    )}
  `;
}

function renderKuendigung() {
  const s = state.salaryInput;
  const ti = state.terminationInput;
  const t = state.result.terminationResult;
  const opts = state.options;

  const kArtOpts = opts.kuendigungsarten
    .map((k) => `<option value="${esc(k.id)}" ${ti.kuendigungsart === k.id ? "selected" : ""}>${esc(k.label)}</option>`)
    .join("");
  const aliqOpts = opts.aliquotierungsBasen
    .map((a) => `<option value="${esc(a.id)}" ${ti.aliquotierungBasis === a.id ? "selected" : ""}>${esc(a.label)}</option>`)
    .join("");

  const topCard = sectionCard(
    "Kündigung zum Stichtag – Rahmenbedingungen",
    "Berechnung der Endabrechnung nach österreichischem Arbeits- und Steuerrecht 2026",
    null,
    `
      <div class="form-grid">
        <span class="grid-label">Eintrittsdatum</span>
        <input type="date" class="w-lg" data-term-str="eintrittsdatum" value="${esc(String(ti.eintrittsdatum).slice(0, 10))}" />
        <span class="grid-label">Austrittsdatum (Stichtag)</span>
        <input type="date" class="w-lg" data-term-str="stichtag" value="${esc(String(ti.stichtag).slice(0, 10))}" />
        <span class="grid-label">Beendigungsart</span>
        <select data-term-str="kuendigungsart">${kArtOpts}</select>
        <span class="grid-label">Aliquotierungsbasis</span>
        <select data-term-str="aliquotierungBasis">${aliqOpts}</select>
      </div>
      ${ti.kuendigungsart === "begruendeteEntlassung"
        ? `<label class="checkbox-row">
             <input type="checkbox" data-term-bool="szVerlustBeiEntlassung" ${ti.szVerlustBeiEntlassung ? "checked" : ""} />
             <span>Kollektivvertrag sieht Verlust offener Sonderzahlungen vor</span>
           </label>`
        : ""}
    `
  );

  if (!t.isValidDateRange) {
    return `
      ${topCard}
      ${adjustmentsCard()}
      ${infoBanner("Das Austrittsdatum (Stichtag) muss am oder nach dem Eintrittsdatum liegen.", "warning")}
    `;
  }

  const paidCard = sectionCard(
    `Bereits erhaltene Sonderzahlungen im Austrittsjahr ${t.year}`,
    "Zur Ermittlung einer Nachzahlung (+) oder Rückverrechnung (-)",
    null,
    `
      <div class="form-grid">
        <span class="grid-label">Bereits erhaltenes 13. Gehalt (UZ)</span>
        <div class="input-inline">
          <input type="number" step="50" min="0" class="w-md mono" data-term-num="alreadyPaidUZBrutto" value="${ti.alreadyPaidUZBrutto}" />
          <span class="field-label">€ brutto</span>
        </div>
        <span class="grid-label">Bereits erhaltenes 14. Gehalt (WR)</span>
        <div class="input-inline">
          <input type="number" step="50" min="0" class="w-md mono" data-term-num="alreadyPaidWRBrutto" value="${ti.alreadyPaidWRBrutto}" />
          <span class="field-label">€ brutto</span>
        </div>
      </div>
      <div class="quick-bar">
        <span class="quick-bar-label">Schnellauswahl:</span>
        <button class="btn btn-sm" data-paid-preset="none">Noch nichts erhalten</button>
        <button class="btn btn-sm" data-paid-preset="uz">13. (UZ) voll erhalten</button>
        <button class="btn btn-sm" data-paid-preset="both">13. &amp; 14. voll erhalten</button>
      </div>
    `
  );

  const uModOpts = opts.urlaubsmodelle
    .map((u) => `<option value="${esc(u.id)}" ${ti.urlaubsmodell === u.id ? "selected" : ""}>${esc(u.label)}</option>`)
    .join("");
  const uJahrOpts = opts.urlaubsjahrModi
    .map((u) => `<option value="${esc(u.id)}" ${ti.urlaubsjahrModus === u.id ? "selected" : ""}>${esc(u.label)}</option>`)
    .join("");

  const uelCard = sectionCard(
    "Urlaubsersatzleistung (§ 10 UrlG / § 67 Abs. 8 lit. d EStG)",
    "Offener Urlaub wird inklusive anteiligem 13./14. Gehalt abgegolten",
    t.uel ? `${daysFmt(t.uel.gesamtOffeneTage)} Tage offen` : null,
    `
      <label class="checkbox-row">
        <input type="checkbox" data-term-bool="includeUrlaubsersatzleistung" ${ti.includeUrlaubsersatzleistung ? "checked" : ""} />
        <span>Urlaubsersatzleistung berechnen</span>
      </label>
      ${ti.includeUrlaubsersatzleistung
        ? `<div class="form-grid">
             <span class="grid-label">Arbeitswoche / Teiler</span>
             <select data-term-str="urlaubsmodell">${uModOpts}</select>
             <span class="grid-label">Urlaubsjahr</span>
             <select data-term-str="urlaubsjahrModus">${uJahrOpts}</select>
             <span class="grid-label">Bereits verbrauchter Urlaub (lfd. Jahr)</span>
             <div class="input-inline">
               <input type="number" step="0.5" min="0" class="w-sm mono" data-term-num="konsumierteUrlaubstage" value="${ti.konsumierteUrlaubstage}" />
               <span class="field-label">Tage ${t.uel ? `(aliquoter Anspruch: ${daysFmt(t.uel.aliquoteTageLaufendesJahr)} Tage)` : ""}</span>
             </div>
             <span class="grid-label">Alturlaub aus Vorjahren (unaliquotiert)</span>
             <div class="input-inline">
               <input type="number" step="0.5" min="0" class="w-sm mono" data-term-num="alturlaubTage" value="${ti.alturlaubTage}" />
               <span class="field-label">Tage</span>
             </div>
           </div>
           ${t.uel && t.uel.gesamtOffeneTage > 0
             ? `<hr class="divider" />
                ${currencyRow(`UEL Brutto gesamt (${daysFmt(t.uel.gesamtOffeneTage)} Tage)`, eur(t.uel.totalBrutto), {
                  detail: `Laufend ${eur(t.uel.laufendBrutto)} + SZ-Anteil ${eur(t.uel.szAnteilBrutto)}`,
                })}
                ${currencyRow("UEL SV & LSt", `SV -${eur(t.uel.svTotal)} · LSt -${eur(t.uel.lohnsteuerTotal)}`, {
                  detail: `SV-Verlängerung: +${t.uel.svVerlaengerungKalendertage} Kalendertage bis ${shortDate(t.uel.svEndeDatum)}`,
                })}
                ${currencyRow("UEL Netto", eur(t.uel.nettoTotal), { isBold: true, colorClass: "c-green" })}`
             : ""}`
        : ""}
    `
  );

  const detailsCard = sectionCard(
    `Berechnungsdetails zum Stichtag ${shortDate(ti.stichtag)}`,
    `Aliquotierung ${t.year}: ${t.daysEmployedInYear} / ${t.daysInYear} Kalendertage = ${pct(t.aliquotFactor)}`,
    null,
    `
      ${currencyRow(`1. Laufendes Gehalt Austrittsmonat (${t.exitMonthWorkedDays}/${t.exitMonthTotalDays} Tage)`, `Brutto ${eur(t.exitMonthGross)} · Netto ${eur(t.exitMonthNetto)}`, {
        detail: `SV -${eur(t.exitMonthSV)} · LSt -${eur(t.exitMonthLSt)}`,
      })}
      <hr class="divider" />
      ${currencyRow("2. 13. Gehalt (UZ) – Anteiliger Anspruch", `Brutto ${eur(t.uzAnspruchBrutto)} · Netto ${eur(t.uzAnspruchNetto)}`, {
        detail: `Bereits erhalten: ${eur(t.uzBereitsErhaltenBrutto)} brutto → Differenz: ${signedEur(t.uzDifferenzBrutto)} brutto`,
        colorClass: t.uzDifferenzBrutto < -0.005 ? "c-red" : "c-blue",
      })}
      ${currencyRow("3. 14. Gehalt (WR) – Anteiliger Anspruch", `Brutto ${eur(t.wrAnspruchBrutto)} · Netto ${eur(t.wrAnspruchNetto)}`, {
        detail: `Bereits erhalten: ${eur(t.wrBereitsErhaltenBrutto)} brutto → Differenz: ${signedEur(t.wrDifferenzBrutto)} brutto`,
        colorClass: t.wrDifferenzBrutto < -0.005 ? "c-red" : "c-indigo",
      })}
      ${currencyRow("   Sonderzahlungs-Differenz (Nachzahlung / Rückverrechnung)", `Brutto ${signedEur(t.szDifferenzGesamtBrutto)} · Netto ${signedEur(t.szDifferenzNetto)}`, {
        detail: `SV-Diff ${signedEur(-t.szDifferenzSV)} · LSt-Diff ${signedEur(-t.szDifferenzLSt)}`,
        colorClass: t.szDifferenzNetto < -0.005 ? "c-red" : "c-green",
      })}
      ${t.uel && t.uel.totalBrutto > 0
        ? `<hr class="divider" />
           ${currencyRow(`4. Urlaubsersatzleistung (${daysFmt(t.uel.gesamtOffeneTage)} Tage)`, `Brutto +${eur(t.uel.totalBrutto)} · Netto +${eur(t.uel.nettoTotal)}`, {
             detail: `SV -${eur(t.uel.svTotal)} · LSt -${eur(t.uel.lohnsteuerTotal)}`,
             colorClass: "c-green",
           })}`
        : ""}
      <hr class="divider" />
      ${currencyRow("5. Kontrollsechstel-Check (§ 77 Abs. 4a EStG)", eur(t.kontrollsechstel), {
        detail: `1/6 von ${eur(t.ytdLaufendBrutto)} YTD-Laufend · Überhang: ${eur(t.kontrollsechstelUeberhang)}`,
        colorClass: t.kontrollsechstelUeberhang > 0 ? "c-orange" : "c-secondary",
      })}
    `
  );

  const szDiffCard = sectionCard(
    "Sonderzahlungs-Differenz – Aufschlüsselung",
    "Vergleich anteiliger Anspruch bis Stichtag (Soll) vs. bereits erhalten (Ist)",
    signedEur(t.szDifferenzNetto),
    `
      <div class="sub-caption">1. Anteiliger Anspruch bis Stichtag (Soll)</div>
      ${currencyRow("13. Gehalt (Urlaubszuschuss) Anspruch", `Brutto ${eur(t.uzAnspruchBrutto)} · Netto ${eur(t.uzAnspruchNetto)}`, { detail: `SV -${eur(t.uzClaimSV)} · LSt -${eur(t.uzClaimLSt)}` })}
      ${currencyRow("14. Gehalt (Weihnachtsgeld) Anspruch", `Brutto ${eur(t.wrAnspruchBrutto)} · Netto ${eur(t.wrAnspruchNetto)}`, { detail: `SV -${eur(t.wrClaimSV)} · LSt -${eur(t.wrClaimLSt)}` })}
      ${currencyRow("Zwischensumme Anspruch SZ (Soll)", `Brutto ${eur(t.uzAnspruchBrutto + t.wrAnspruchBrutto)} · Netto ${eur(t.szClaimNettoTotal)}`, {
        detail: `SV -${eur(t.szClaimSVTotal)} · LSt -${eur(t.szClaimLStBeguenstigt + t.szClaimLStUeberhang)}`,
        isBold: true,
      })}
      <hr class="divider" />
      <div class="sub-caption">2. Bereits im Austrittsjahr erhalten (Ist)</div>
      ${currencyRow("13. Gehalt (UZ) bereits erhalten", `Brutto ${eur(t.uzBereitsErhaltenBrutto)} · Netto ${eur(t.uzPaidNetto)}`)}
      ${currencyRow("14. Gehalt (WR) bereits erhalten", `Brutto ${eur(t.wrBereitsErhaltenBrutto)} · Netto ${eur(t.wrPaidNetto)}`)}
      ${currencyRow("Zwischensumme bereits erhalten (Ist)", `Brutto ${eur(t.uzBereitsErhaltenBrutto + t.wrBereitsErhaltenBrutto)} · Netto ${eur(t.szPaidNettoTotal)}`, {
        detail: `SV -${eur(t.szPaidSVTotal)} · LSt -${eur(t.szPaidLStTotal)}`,
        isBold: true,
      })}
      <hr class="divider" />
      <div class="sub-caption">3. Differenz (Soll − Ist = Nachzahlung / Rückverrechnung)</div>
      ${currencyRow("Differenz 13. Gehalt (UZ) Brutto", signedEur(t.uzDifferenzBrutto), { colorClass: t.uzDifferenzBrutto < -0.005 ? "c-red" : t.uzDifferenzBrutto > 0.005 ? "c-green" : "c-primary" })}
      ${currencyRow("Differenz 14. Gehalt (WR) Brutto", signedEur(t.wrDifferenzBrutto), { colorClass: t.wrDifferenzBrutto < -0.005 ? "c-red" : t.wrDifferenzBrutto > 0.005 ? "c-green" : "c-primary" })}
      ${currencyRow("Sonderzahlungs-Differenz Brutto gesamt", signedEur(t.szDifferenzGesamtBrutto), { isBold: true })}
      ${currencyRow("SV-Differenz SZ (Soll − Ist)", signedEur(-t.szDifferenzSV), { colorClass: "c-orange" })}
      ${currencyRow("LSt-Differenz SZ (Soll − Ist)", signedEur(-t.szDifferenzLSt), { colorClass: "c-red" })}
      <div class="highlight-box ${t.szDifferenzNetto >= 0 ? "highlight-green" : "highlight-red"}">
        ${currencyRow("Sonderzahlungs-Differenz Netto", signedEur(t.szDifferenzNetto), {
          detail: `Anspruch Netto ${eur(t.szClaimNettoTotal)} − erhalten Netto ${eur(t.szPaidNettoTotal)}`,
          isBold: true,
          colorClass: t.szDifferenzNetto >= 0 ? "c-green" : "c-red",
        })}
      </div>
    `
  );

  const svLfd = t.exitMonthSVBreakdown;
  const svCard = sectionCard(
    "Sozialversicherung gesamt – Aufschlüsselung",
    "Dienstnehmeranteile für Austrittsmonat, Sonderzahlungen & Urlaubsersatzleistung",
    `-${eur(t.endabrechnungSV)}`,
    `
      <div class="sub-caption">1. Laufender Bezug (Austrittsmonat: ${t.exitMonthWorkedDays}/${t.exitMonthTotalDays} Tage)</div>
      ${currencyRow("Beitragsgrundlage laufend", eur(svLfd.beitragsgrundlage), {
        detail: svLfd.isGeringfuegig ? "Geringfügig (0 % DN-SV)" : svLfd.isCappedAtHBG ? "Gedeckelt durch HBG" : null,
      })}
      ${currencyRow("Krankenversicherung (3,87 %)", `-${eur(svLfd.kv)}`, { colorClass: "c-orange" })}
      ${currencyRow("Pensionsversicherung (10,25 %)", `-${eur(svLfd.pv)}`, { colorClass: "c-orange" })}
      ${currencyRow(`Arbeitslosenversicherung (${pct(svLfd.avRate)})`, `-${eur(svLfd.av)}`, { colorClass: "c-orange" })}
      ${currencyRow("Arbeiterkammerumlage (0,50 %)", `-${eur(svLfd.ak)}`, { colorClass: "c-orange" })}
      ${currencyRow(`Wohnbauförderung (${s.bundesland === "wien" ? "0,75 % Wien" : "0,50 %"})`, `-${eur(svLfd.wf)}`, { colorClass: "c-orange" })}
      ${currencyRow("Zwischensumme SV-Beitrag laufend", `-${eur(t.exitMonthSV)}`, { isBold: true, colorClass: "c-orange" })}
      <hr class="divider" />
      <div class="sub-caption">2. Sonderzahlungen (13. &amp; 14. Gehalt – Differenz; ohne AK &amp; WF)</div>
      ${currencyRow("KV-Anteil SZ (3,87 %, Differenz)", signedEur(-t.szDiffKV), { colorClass: "c-orange" })}
      ${currencyRow("PV-Anteil SZ (10,25 %, Differenz)", signedEur(-t.szDiffPV), { colorClass: "c-orange" })}
      ${currencyRow("AV-Anteil SZ (Differenz)", signedEur(-t.szDiffAV), { colorClass: "c-orange" })}
      ${currencyRow("Zwischensumme SV-Beitrag SZ (Differenz)", signedEur(-t.szDifferenzSV), {
        detail: `Anspruch-SV ${eur(t.szClaimSVTotal)} − bereits einbehalten ${eur(t.szPaidSVTotal)}`,
        isBold: true,
        colorClass: "c-orange",
      })}
      ${t.uel && t.uel.totalBrutto > 0
        ? `<hr class="divider" />
           <div class="sub-caption">3. Urlaubsersatzleistung (UEL)</div>
           ${currencyRow("SV UEL laufender Anteil", `-${eur(t.uel.svLaufend)}`, { colorClass: "c-orange" })}
           ${currencyRow("SV UEL Sonderzahlungsanteil", `-${eur(t.uel.svSZ)}`, { colorClass: "c-orange" })}
           ${currencyRow("Zwischensumme SV-Beitrag UEL", `-${eur(t.uel.svTotal)}`, {
             detail: `SV-Verlängerung +${t.uel.svVerlaengerungKalendertage} Tage bis ${shortDate(t.uel.svEndeDatum)}`,
             isBold: true,
             colorClass: "c-orange",
           })}`
        : ""}
      <hr class="divider" />
      <div class="highlight-box highlight-orange">
        ${currencyRow("Sozialversicherung gesamt", `-${eur(t.endabrechnungSV)}`, { isBold: true, colorClass: "c-orange" })}
      </div>
    `
  );

  const lstCard = sectionCard(
    "Lohnsteuer gesamt – Aufschlüsselung",
    "Tarifsteuer laufend, § 67 Begünstigung, Kontrollsechstel & Urlaubsersatzleistung",
    `-${eur(t.endabrechnungLSt)}`,
    `
      <div class="sub-caption">1. Laufender Bezug (Austrittsmonat)</div>
      ${currencyRow("LSt-Beitrag laufend (Austrittsmonat)", `-${eur(t.exitMonthLSt)}`, {
        detail: `${t.exitMonthWorkedDays}/${t.exitMonthTotalDays} Tage · Grenzsteuersatz ${pct(t.exitMonthMarginalTaxRate)}`,
        isBold: true,
        colorClass: "c-red",
      })}
      <hr class="divider" />
      <div class="sub-caption">2. Sonderzahlungen (13. &amp; 14. Gehalt – Differenz)</div>
      ${currencyRow("LSt § 67 Abs. 1 begünstigt (Differenz)", signedEur(-t.szDiffLStBeguenstigt), {
        detail: "6 % fester Steuersatz nach 620 € Freibetrag / Freigrenze / Einschleifregelung",
        colorClass: "c-red",
      })}
      ${currencyRow("LSt Kontrollsechstel-Überhang § 67 Abs. 2 (Differenz)", signedEur(-t.szDiffLStUeberhang), {
        detail: t.kontrollsechstelUeberhang > 0 ? `Überhang ${eur(t.kontrollsechstelUeberhang)} zum Tarif besteuert` : "Kein Kontrollsechstel-Überhang",
        colorClass: "c-red",
      })}
      ${currencyRow("Zwischensumme LSt-Beitrag SZ (Differenz)", signedEur(-t.szDifferenzLSt), {
        detail: `Anspruch-LSt ${eur(t.szClaimLStBeguenstigt + t.szClaimLStUeberhang)} − bereits einbehalten ${eur(t.szPaidLStTotal)}`,
        isBold: true,
        colorClass: "c-red",
      })}
      ${t.uel && t.uel.totalBrutto > 0
        ? `<hr class="divider" />
           <div class="sub-caption">3. Urlaubsersatzleistung (§ 67 Abs. 8 lit. d EStG)</div>
           ${currencyRow("LSt UEL laufender Anteil (Tarif)", `-${eur(t.uel.lstLaufend)}`, { colorClass: "c-red" })}
           ${currencyRow("LSt UEL SZ-Anteil (6 % begünstigt)", `-${eur(t.uel.lstSZBeguenstigt)}`, { colorClass: "c-red" })}
           ${t.uel.lstSZUeberhang > 0 ? currencyRow("LSt UEL SZ-Überhang (Tarif)", `-${eur(t.uel.lstSZUeberhang)}`, { colorClass: "c-red" }) : ""}
           ${currencyRow("Zwischensumme LSt-Beitrag UEL", `-${eur(t.uel.lohnsteuerTotal)}`, { isBold: true, colorClass: "c-red" })}`
        : ""}
      <hr class="divider" />
      <div class="highlight-box highlight-red">
        ${currencyRow("Lohnsteuer gesamt", `-${eur(t.endabrechnungLSt)}`, { isBold: true, colorClass: "c-red" })}
      </div>
    `
  );

  const hinweiseHtml = (t.hinweise || [])
    .map((h, idx) => {
      const style = idx === 0 ? "info" : h.includes("Achtung") || h.includes("Überhang") ? "warning" : "info";
      return infoBanner(h, style);
    })
    .join("");

  const finalCard = sectionCard(
    "Endergebnis – Endabrechnung zum Stichtag",
    "Gesamtauszahlung inklusive Austrittsmonat, anteiligem 13./14. Gehalt & UEL",
    "Endbetrag Netto",
    `
      ${currencyRow("Endabrechnung Brutto gesamt", eur(t.endabrechnungBrutto), { isBold: true })}
      ${currencyRow("Sozialversicherung gesamt (lfd. + SZ)", `-${eur(t.endabrechnungSV)}`, { colorClass: "c-orange" })}
      ${currencyRow("Lohnsteuer gesamt (lfd. + SZ)", `-${eur(t.endabrechnungLSt)}`, { colorClass: "c-red" })}
      <hr class="divider" />
      <div class="highlight-box highlight-green">
        ${currencyRow("Endbetrag Netto (Endabrechnung)", eur(t.endabrechnungNetto), {
          isBold: true,
          colorClass: t.endabrechnungNetto >= 0 ? "c-green" : "c-red",
        })}
      </div>
    `
  );

  return `
    ${topCard}
    ${adjustmentsCard()}
    ${paidCard}
    ${uelCard}
    ${detailsCard}
    ${szDiffCard}
    ${lohnzettelCard("Endabrechnung im Lohnzettel-Schema", "Alle 12 gesetzlichen Positionen für Austrittsmonat, Sonderzahlungen & UEL", t.lohnzettelEndabrechnung)}
    ${svCard}
    ${lstCard}
    ${hinweiseHtml}
    ${finalCard}
  `;
}

function renderGehaltszettel() {
  const s = state.salaryInput;
  const ti = state.terminationInput;
  const p = state.result.payslipResult;
  const monthTitle = `${MONTH_NAMES[p.month - 1]} ${p.year}`;
  const exitMonth = parseInt(String(ti.stichtag).slice(5, 7), 10) || 6;

  const monthOpts = Array.from({ length: 12 }, (_, i) => i + 1)
    .map((m) => `<option value="${m}" ${state.payslipMonth === m ? "selected" : ""}>${MONTH_NAMES[m - 1]} ${p.year}</option>`)
    .join("");

  const blLabel = state.options.bundeslaender.find((x) => x.id === s.bundesland)?.label || s.bundesland;
  const modLabel = state.options.gehaltsmodelle.find((x) => x.id === s.gehaltsmodell)?.label || s.gehaltsmodell;

  const controlsCard = sectionCard(
    "Gehaltszettel – Monatsauswahl & PDF-Export",
    "Monatliche Abrechnung inklusive unterjähriger Anpassungen, ÜStd.Pauschale, Austrittsdatum & Jahressummen",
    p.isTerminationMonth ? "Endabrechnung" : monthTitle,
    `
      <div class="field-row" style="align-items:center">
        <div class="input-inline">
          <span class="field-label">Abrechnungsmonat:</span>
          <select id="payslipMonthSelect">${monthOpts}</select>
        </div>
        <label class="checkbox-row">
          <input type="checkbox" id="considerTerminationToggle" ${state.payslipConsiderTermination ? "checked" : ""} />
          <span>Austrittsdatum (${shortDate(ti.stichtag)}) berücksichtigen</span>
        </label>
        ${state.payslipConsiderTermination && state.payslipMonth !== exitMonth
          ? `<button class="btn btn-sm" id="jumpExitMonthBtn">Zum Austrittsmonat (${MONTH_NAMES[exitMonth - 1]})</button>`
          : ""}
      </div>
      ${!p.isAfterTermination
        ? `<div class="quick-bar">
             <button class="btn btn-primary" id="savePdfBtn">Als PDF speichern…</button>
             <button class="btn" id="previewPdfBtn">PDF in Vorschau öffnen / Drucken</button>
           </div>`
        : ""}
      ${state.ui.pdfMessage ? infoBanner(state.ui.pdfMessage, "success") : ""}
      ${state.ui.pdfError ? infoBanner(state.ui.pdfError, "warning") : ""}
    `
  );

  let bodyCards = "";
  if (p.isAfterTermination) {
    bodyCards = infoBanner(
      `Der ausgewählte Monat (${monthTitle}) liegt nach dem Austrittsdatum (${shortDate(ti.stichtag)}). Es erfolgt keine laufende Abrechnung mehr; die Jahressummen entsprechen dem Stand zum Austritt.`,
      "info"
    );
  } else {
    const uepRows =
      p.uestPauschaleGrundlohn > 0 || p.uestPauschaleZuschlagPflichtig > 0 || s.gehaltsmodell === "ueberstundenpauschale"
        ? `
          ${currencyRow("ÜStd.Pauschale Grdl.", eur(p.uestPauschaleGrundlohn), { detail: "Grundlohn-Anteil (2/3 der Überstundenpauschale)" })}
          ${currencyRow("ÜStd.Pauschale ZS pfl.", eur(p.uestPauschaleZuschlagPflichtig), { detail: "Steuerpflichtiger Zuschlagsanteil" })}
          ${p.uestPauschaleZuschlagFrei > 0
            ? currencyRow("ÜStd.Pauschale ZS frei (§ 68 Abs. 2)", eur(p.uestPauschaleZuschlagFrei), { detail: "Steuerfreier 50 %-Zuschlag (max. 15 Std. / 170 €)" })
            : ""}
        `
        : "";

    bodyCards = `
      ${sectionCard(
        `Gehaltszettel ${monthTitle} – Bezüge`,
        p.isTerminationMonth
          ? `Endabrechnung zum Stichtag (${p.workedDaysInMonth}/${p.totalDaysInMonth} Kalendertage)`
          : `${modLabel} · ${blLabel}`,
        eur(p.summeBrutto),
        `
          ${currencyRow("Gehalt (brutto)", eur(p.gehaltBrutto))}
          ${uepRows}
          ${p.allInUeberzahlung > 0 ? currencyRow("All-In Überzahlung", eur(p.allInUeberzahlung)) : ""}
          ${p.zulagen68Manuell !== 0 ? currencyRow("Zulagen, Zuschläge § 68 EStG", eur(p.zulagen68Manuell)) : ""}
          ${p.steuerfrei26 !== 0 ? currencyRow("Steuerfrei § 26 EStG", eur(p.steuerfrei26)) : ""}
          ${p.steuerfrei3Und124 !== 0 ? currencyRow("Steuerfrei § 3 und § 124 EStG", eur(p.steuerfrei3Und124)) : ""}
          ${currencyRow("Urlaubszuschuss", signedIfNeg(p.urlaubszuschuss), { colorClass: p.urlaubszuschuss < -0.005 ? "c-red" : "c-primary" })}
          ${p.weihnachtsremuneration !== 0 ? currencyRow("Weihnachtsremuneration", signedIfNeg(p.weihnachtsremuneration), { colorClass: p.weihnachtsremuneration < -0.005 ? "c-red" : "c-primary" }) : ""}
          ${p.extraBonus !== 0 ? currencyRow("Prämie / Bonus", eur(p.extraBonus)) : ""}
          ${p.urlaubsersatzleistung !== 0 ? currencyRow("Urlaubsersatzleistung", eur(p.urlaubsersatzleistung)) : ""}
          <hr class="divider" />
          ${currencyRow("Summe brutto", eur(p.summeBrutto), { isBold: true })}
        `
      )}

      ${sectionCard(
        "Abzüge",
        "Gesetzliche Sozialversicherung und Lohnsteuer (inkl. SZ-Vormonate-Aufrollung)",
        `-${eur(p.summeGesetzlicheAbzuege)}`,
        `
          ${currencyRow("SV-Beitrag lfd.", eur(p.svBeitragLaufend), { colorClass: "c-orange" })}
          ${currencyRow("SV Beitrag SZ", eur(p.svBeitragSZ), { colorClass: "c-orange" })}
          ${currencyRow("SV Beitrag SZ Vormonate", signedIfNeg(p.svBeitragSZVormonate), {
            detail: p.svBeitragSZVormonate < 0 ? "Gegenrechnung bereits einbehaltener SZ-SV" : null,
            colorClass: "c-orange",
          })}
          ${currencyRow("LSt-Beitrag lfd.", eur(p.lstBeitragLaufend), { colorClass: "c-red" })}
          ${p.lstBeitragSZ !== 0 ? currencyRow("LSt Beitrag SZ", eur(p.lstBeitragSZ), { colorClass: "c-red" }) : ""}
          ${currencyRow("LSt Beitrag SZ Vormonate", signedIfNeg(p.lstBeitragSZVormonate), {
            detail: p.lstBeitragSZVormonate < 0 ? "Gegenrechnung bereits einbehaltener SZ-LSt" : null,
            colorClass: "c-red",
          })}
          <hr class="divider" />
          ${currencyRow("Summe gesetzliche Abzüge", eur(p.summeGesetzlicheAbzuege), { isBold: true })}
        `
      )}

      ${sectionCard(
        `Auszahlungsbetrag ${monthTitle}`,
        "Summe brutto minus Summe gesetzliche Abzüge",
        "Summe netto",
        `
          <div class="highlight-box ${p.summeNetto >= 0 ? "highlight-green" : "highlight-red"}">
            ${currencyRow("Summe netto", eur(p.summeNetto), {
              isBold: true,
              colorClass: p.summeNetto >= 0 ? "c-green" : "c-red",
            })}
          </div>
        `
      )}

      ${sectionCard(
        "Betriebliche Vorsorge (BVK 1,53 %) & Urlaubsstand",
        "Arbeitgeberbeitrag zur Mitarbeitervorsorgekasse und aktueller Resturlaub",
        null,
        `
          ${currencyRow("BV Beitrag", eur(p.bvBeitragMonat))}
          ${currencyRow("BV Beitrag Vormonate", eur(p.bvBeitragVormonate))}
          <hr class="divider" />
          ${currencyRow("Aliquoter Resturlaub", `${daysFmt(p.aliquoterResturlaubTage)} Tage`, {
            detail: `Stand per ${p.isTerminationMonth && p.terminationDate ? shortDate(p.terminationDate) : `Monatsende ${monthTitle}`}`,
            isBold: true,
          })}
        `
      )}
    `;
  }

  const j = p.jahressummen;
  const jahressummenCard = sectionCard(
    "Jahressummen",
    `Kumulierte Jahreswerte (Jänner bis ${p.isAfterTermination && p.terminationDate ? shortDate(p.terminationDate) : monthTitle})`,
    "L16",
    `
      ${currencyRow("Bezüge ohne § 26 EStG / Entgelt", eur(j.bezuegeOhne26Entgelt))}
      ${currencyRow("Zulagen, Zuschläge § 68 EStG", eur(j.zulagenZuschlaege68))}
      ${currencyRow("Steuerfrei § 26 EStG", eur(j.steuerfrei26))}
      ${currencyRow("Steuerfrei § 3 und § 124 EStG", eur(j.steuerfrei3Und124))}
      ${currencyRow("SV-Beitrag lfd.", eur(j.svBeitragLaufend), { colorClass: "c-orange" })}
      ${currencyRow("LSt-Beitrag lfd.", eur(j.lstBeitragLaufend), { colorClass: "c-red" })}
      <hr class="divider" />
      ${currencyRow("Bezüge § 67 (1, 2) EStG", eur(j.bezuege67Abs1Und2))}
      ${currencyRow("Jahressechstel", eur(j.jahressechstel))}
      ${currencyRow("Überhang § 67 (1, 2) EStG", eur(j.ueberhang67Abs1Und2), { colorClass: j.ueberhang67Abs1Und2 > 0 ? "c-orange" : "c-primary" })}
      ${currencyRow("Bezüge § 67 (3-8) EStG", eur(j.bezuege67Abs3Bis8))}
      ${currencyRow("SV Beitrag SZ", eur(j.svBeitragSZ), { colorClass: "c-orange" })}
      ${currencyRow("LSt Beitrag SZ", eur(j.lstBeitragSZ), { colorClass: "c-red" })}
    `
  );

  return `
    ${controlsCard}
    ${bodyCards}
    ${jahressummenCard}
  `;
}

function buildAnnualBarChart(result) {
  const s = state.salaryInput;
  const sz = result.sonderzahlungen;

  const months = Array.from({ length: 12 }, (_, idx) => {
    const m = idx + 1;
    const mRes = result.monthlyBreakdown[idx];
    const uz = m === s.uzPayoutMonth ? sz.urlaubszuschuss.netto : 0;
    const wr = m === s.wrPayoutMonth ? sz.weihnachtsremuneration.netto : 0;
    const total = mRes.netto + uz + wr;
    return { m, label: MONTH_NAMES[idx], lfd: mRes.netto, uz, wr, total, gross: mRes.grossCash };
  });

  const maxTotal = Math.max(100, ...months.map((x) => x.total));
  const svgW = 860;
  const svgH = 260;
  const padL = 56;
  const padR = 16;
  const padT = 20;
  const padB = 34;
  const plotW = svgW - padL - padR;
  const plotH = svgH - padT - padB;
  const slotW = plotW / 12;
  const barW = Math.min(38, slotW * 0.62);

  const gridLines = [0, 0.25, 0.5, 0.75, 1]
    .map((frac) => {
      const y = padT + plotH * (1 - frac);
      const val = maxTotal * frac;
      return `
        <line x1="${padL}" y1="${y.toFixed(1)}" x2="${svgW - padR}" y2="${y.toFixed(1)}" stroke="var(--border)" stroke-dasharray="${frac === 0 ? "none" : "3 3"}" />
        <text x="${padL - 8}" y="${(y + 4).toFixed(1)}" text-anchor="end" font-size="10.5" fill="var(--text-secondary)">${formatNumberAT(val, 0)} €</text>
      `;
    })
    .join("");

  const bars = months
    .map((item, idx) => {
      const x = padL + idx * slotW + (slotW - barW) / 2;
      const hLfd = (Math.max(0, item.lfd) / maxTotal) * plotH;
      const hUz = (Math.max(0, item.uz) / maxTotal) * plotH;
      const hWr = (Math.max(0, item.wr) / maxTotal) * plotH;

      const yLfd = padT + plotH - hLfd;
      const yUz = yLfd - hUz;
      const yWr = yUz - hWr;

      return `
        <g class="bar-col" data-month-idx="${item.m}" style="cursor:pointer">
          <rect x="${(padL + idx * slotW).toFixed(1)}" y="${padT}" width="${slotW.toFixed(1)}" height="${plotH}" fill="transparent" />
          <rect class="bar-seg" x="${x.toFixed(1)}" y="${yLfd.toFixed(1)}" width="${barW.toFixed(1)}" height="${hLfd.toFixed(1)}" rx="2" fill="var(--green)" />
          ${hUz > 0 ? `<rect class="bar-seg" x="${x.toFixed(1)}" y="${yUz.toFixed(1)}" width="${barW.toFixed(1)}" height="${hUz.toFixed(1)}" rx="2" fill="var(--blue)" />` : ""}
          ${hWr > 0 ? `<rect class="bar-seg" x="${x.toFixed(1)}" y="${yWr.toFixed(1)}" width="${barW.toFixed(1)}" height="${hWr.toFixed(1)}" rx="2" fill="var(--indigo)" />` : ""}
          <text x="${(x + barW / 2).toFixed(1)}" y="${svgH - 12}" text-anchor="middle" font-size="11.5" fill="var(--text-secondary)">${item.label}</text>
        </g>
      `;
    })
    .join("");

  return `
    <div class="chart-host" id="annualChartHost">
      <svg viewBox="0 0 ${svgW} ${svgH}" width="100%" style="display:block;overflow:visible">
        ${gridLines}
        ${bars}
      </svg>
      <div class="chart-tooltip" id="annualChartTooltip" style="display:none"></div>
    </div>
    <div style="display:flex;gap:16px;flex-wrap:wrap;font-size:12px;color:var(--text-secondary)">
      <span><span class="legend-dot" style="display:inline-block;background:var(--green);margin-right:5px"></span>Laufendes Netto</span>
      <span><span class="legend-dot" style="display:inline-block;background:var(--blue);margin-right:5px"></span>13. Gehalt (UZ)</span>
      <span><span class="legend-dot" style="display:inline-block;background:var(--indigo);margin-right:5px"></span>14. Gehalt (WR)</span>
    </div>
    <div class="cr-detail">Hinweis: Bewegen Sie den Mauszeiger über einen Balken, um die genauen Netto-Beträge des Monats anzuzeigen.</div>
  `;
}

function renderJahresverlauf() {
  const s = state.salaryInput;
  const r = state.result.annualResult;
  const m = r.monthly;
  const sz = r.sonderzahlungen;

  const uzOpts = Array.from({ length: 12 }, (_, i) => i + 1)
    .map((mo) => `<option value="${mo}" ${s.uzPayoutMonth === mo ? "selected" : ""}>${MONTH_NAMES[mo - 1]}</option>`)
    .join("");
  const wrOpts = Array.from({ length: 12 }, (_, i) => i + 1)
    .map((mo) => `<option value="${mo}" ${s.wrPayoutMonth === mo ? "selected" : ""}>${MONTH_NAMES[mo - 1]}</option>`)
    .join("");

  const chartCard = sectionCard(
    "Monatliche Netto-Auszahlung im Jahresverlauf",
    "Inklusive Urlaubszuschuss (13.), Weihnachtsremuneration (14.) und Gehaltsanpassungen",
    null,
    `
      <div class="field-row">
        <div class="input-inline">
          <span class="field-label">Auszahlung 13. Gehalt:</span>
          <select data-salary-int="uzPayoutMonth">${uzOpts}</select>
        </div>
        <div class="input-inline">
          <span class="field-label">Auszahlung 14. Gehalt:</span>
          <select data-salary-int="wrPayoutMonth">${wrOpts}</select>
        </div>
      </div>
      ${buildAnnualBarChart(r)}
    `
  );

  const bracketsHtml = r.params.taxBrackets
    .map((b) => {
      const active = m.taxBaseAnnual >= b.lowerBound && (b.upperBound === null || m.taxBaseAnnual <= b.upperBound);
      const label = b.upperBound !== null ? `${eur(b.lowerBound)} bis ${eur(b.upperBound)}` : `Über ${eur(b.lowerBound)}`;
      return `
        <div class="bracket-row ${active ? "active" : ""}">
          <span>${active ? "▶" : "○"} ${esc(label)}</span>
          <span class="mono ${active ? "c-accent" : ""}">${pct(b.rate)}</span>
        </div>
      `;
    })
    .join("");

  const sumMonthlyGross = roundCents(r.monthlyBreakdown.reduce((acc, x) => acc + x.grossCash, 0));
  const sumMonthlyNetto = roundCents(r.monthlyBreakdown.reduce((acc, x) => acc + x.netto, 0));

  return `
    ${adjustmentsCard()}
    ${chartCard}
    ${sectionCard(
      "Österreichischer Einkommensteuertarif 2026 (EStG § 33)",
      `Ihre jährliche Steuerbemessungsgrundlage: ${eur(m.taxBaseAnnual)}`,
      null,
      bracketsHtml
    )}
    ${sectionCard(
      "Sozialversicherung, Freibeträge & Dienstgeber-Kennzahlen 2026",
      "ASVG-Grenzwerte, § 68 EStG Limits und Abfertigung Neu (BVK)",
      null,
      `
        ${currencyRow("Geringfügigkeitsgrenze 2026", eur(r.params.geringfuegigkeitsgrenze))}
        ${currencyRow("Höchstbeitragsgrundlage laufend (Monat)", eur(r.params.hbgLaufendMonat))}
        ${currencyRow("Höchstbeitragsgrundlage laufend (Tag)", eur(r.params.hbgLaufendTag))}
        ${currencyRow("Höchstbeitragsgrundlage Sonderzahlungen (Jahr)", eur(r.params.hbgSonderzahlungJahr))}
        ${currencyRow("§ 68 Abs. 2 Überstundenzuschlag 2026 (Limit)", `max. 15 Std. / ${eur(r.params.paragraph68Abs2LimitMonat)}/Mo`)}
        ${currencyRow("§ 68 Abs. 1 SFN / SEG Freibetrag", `${eur(r.params.paragraph68Abs1LimitMonat)}/Mo`)}
        <hr class="divider" />
        ${currencyRow("Abfertigung Neu / MVK (1,53 % Dienstgeberbeitrag)", eur(r.bvkAnnualEmployer), {
          detail: "Pro Jahr auf Gesamtbrutto inkl. Sonderzahlungen (keine HBG)",
          isBold: true,
        })}
      `
    )}
    ${sectionCard(
      "Jahresendergebnis (Brutto & Netto)",
      "Zusammenfassung aller 12 laufenden Bezüge, 13. & 14. Gehalt",
      "Endbetrag Netto",
      `
        ${currencyRow("12× Laufendes Gehalt", `Brutto: ${eur(sumMonthlyGross)}  |  Netto: ${eur(sumMonthlyNetto)}`)}
        ${currencyRow("13. Gehalt (Urlaubszuschuss)", `Brutto: ${eur(sz.urlaubszuschuss.gross)}  |  Netto: ${eur(sz.urlaubszuschuss.netto)}`, { colorClass: "c-blue" })}
        ${currencyRow("14. Gehalt (Weihnachtsgeld)", `Brutto: ${eur(sz.weihnachtsremuneration.gross)}  |  Netto: ${eur(sz.weihnachtsremuneration.netto)}`, { colorClass: "c-indigo" })}
        <hr class="divider" />
        ${currencyRow("Jahresbrutto gesamt", eur(r.annualGrossCash), { isBold: true })}
        ${currencyRow("Sozialversicherung Jahr", `-${eur(r.annualSV)}`, { colorClass: "c-orange" })}
        ${currencyRow("Lohnsteuer Jahr (einbehalten)", `-${eur(r.annualLohnsteuer)}`, { colorClass: "c-red" })}
        ${r.estimatedANVRefund > 0
          ? currencyRow("Geschätzte ANV-Steuergutschrift", `+${eur(r.estimatedANVRefund)}`, {
              detail: "Durch monatliche Gehaltsschwankung zu viel einbehaltene LSt",
              colorClass: "c-green",
            })
          : ""}
        <div class="highlight-box highlight-green">
          ${currencyRow("Endbetrag Jahresnetto", eur(r.annualNetto), { isBold: true, colorClass: "c-green" })}
        </div>
      `
    )}
  `;
}

// MARK: - Rendering & Event Delegation

function renderSidebarSummary() {
  if (!state.result) return;
  const s = state.salaryInput;
  const r = state.result.annualResult;
  const blLabel = state.options.bundeslaender.find((x) => x.id === s.bundesland)?.label || s.bundesland;
  const modLabel = state.options.gehaltsmodelle.find((x) => x.id === s.gehaltsmodell)?.label || s.gehaltsmodell;

  const grossEl = document.getElementById("sbGross");
  const metaEl = document.getElementById("sbMeta");
  const netEl = document.getElementById("sbNet");
  metaEl.textContent = `${modLabel} · ${blLabel}`;

  if (r.hasMidYearAdjustments && r.monthlyBreakdown.length >= 12) {
    const jan = r.monthlyBreakdown[0];
    const dec = r.monthlyBreakdown[11];
    grossEl.textContent = `${eur(jan.resultierenderEndbetragBrutto)} → ${eur(dec.resultierenderEndbetragBrutto)}`;
    netEl.textContent = `Netto Jän→Dez: ${eur(jan.netto)} → ${eur(dec.netto)}`;
  } else {
    grossEl.textContent = eur(r.monthly.resultierenderEndbetragBrutto);
    netEl.textContent = `Monatsnetto: ${eur(r.monthly.netto)}`;
  }
}

function attachSectionListeners() {
  const container = document.getElementById("sectionContainer");
  if (!container) return;

  // Segmented modell buttons
  container.querySelectorAll("[data-set-modell]").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.salaryInput.gehaltsmodell = btn.dataset.setModell;
      scheduleRecalculate(true);
    });
  });

  // Preset gross buttons
  container.querySelectorAll("[data-preset-gross]").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.salaryInput.grossMonthly = parseFloat(btn.dataset.presetGross);
      scheduleRecalculate(true);
    });
  });

  // Slider
  const slider = document.getElementById("grossSlider");
  if (slider) {
    slider.addEventListener("input", (e) => {
      const val = parseFloat(e.target.value);
      state.salaryInput.grossMonthly = val;
      const inputEl = container.querySelector('[data-salary-num="grossMonthly"]');
      if (inputEl) inputEl.value = val;
      scheduleRecalculate(false);
    });
  }

  // Disclosure states
  container.querySelectorAll("details[data-disclosure]").forEach((det) => {
    det.addEventListener("toggle", () => {
      state.ui[det.dataset.disclosure] = det.open;
    });
  });

  // Lohnzettel toggle
  container.querySelectorAll("[data-lz-annual]").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.ui.showAnnualLohnzettel = btn.dataset.lzAnnual === "true";
      renderSection();
    });
  });

  // Numeric salary inputs
  container.querySelectorAll("[data-salary-num]").forEach((inp) => {
    inp.addEventListener("input", () => {
      const val = parseFloat(inp.value);
      state.salaryInput[inp.dataset.salaryNum] = Number.isFinite(val) ? Math.max(0, val) : 0;
      scheduleRecalculate(false);
    });
  });

  container.querySelectorAll("[data-salary-opt-num]").forEach((inp) => {
    inp.addEventListener("input", () => {
      const val = parseFloat(inp.value);
      state.salaryInput[inp.dataset.salaryOptNum] = Number.isFinite(val) ? Math.max(0, val) : 0;
      scheduleRecalculate(false);
    });
  });

  container.querySelectorAll("[data-salary-int]").forEach((inp) => {
    const evt = inp.tagName === "SELECT" ? "change" : "input";
    inp.addEventListener(evt, () => {
      const val = parseInt(inp.value, 10);
      state.salaryInput[inp.dataset.salaryInt] = Number.isFinite(val) ? Math.max(0, val) : 0;
      scheduleRecalculate(inp.tagName === "SELECT");
    });
  });

  container.querySelectorAll("[data-salary-str]").forEach((inp) => {
    inp.addEventListener("change", () => {
      state.salaryInput[inp.dataset.salaryStr] = inp.value;
      scheduleRecalculate(true);
    });
  });

  container.querySelectorAll("[data-salary-bool]").forEach((inp) => {
    inp.addEventListener("change", () => {
      state.salaryInput[inp.dataset.salaryBool] = inp.checked;
      scheduleRecalculate(true);
    });
  });

  // Salary adjustments
  container.querySelectorAll("[data-add-adj]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const [mStr, pctStr, label] = btn.dataset.addAdj.split(":");
      const effMonth = parseInt(mStr, 10) || 7;
      const pctInc = pctStr ? parseFloat(pctStr) : null;
      const adjs = [...(state.salaryInput.gehaltsanpassungen || [])].sort((a, b) => a.effectiveMonth - b.effectiveMonth);
      const last = adjs[adjs.length - 1];
      const baseGross = last ? last.newGrossMonthly : state.salaryInput.grossMonthly;
      const baseUEP = last && last.newUeberstundenpauschale != null ? last.newUeberstundenpauschale : state.salaryInput.ueberstundenpauschaleMonat;
      const newGross = pctInc !== null ? Math.round((baseGross * (1 + pctInc / 100)) / 10) * 10 : baseGross;
      adjs.push({
        id: crypto.randomUUID ? crypto.randomUUID().toUpperCase() : String(Date.now()),
        effectiveMonth: effMonth,
        newGrossMonthly: newGross,
        newUeberstundenpauschale: state.salaryInput.gehaltsmodell === "ueberstundenpauschale" ? baseUEP : null,
        bezeichnung: label || "Anpassung",
      });
      adjs.sort((a, b) => a.effectiveMonth - b.effectiveMonth);
      state.salaryInput.gehaltsanpassungen = adjs;
      scheduleRecalculate(true);
    });
  });

  container.querySelectorAll("[data-remove-adj]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const id = btn.dataset.removeAdj;
      state.salaryInput.gehaltsanpassungen = (state.salaryInput.gehaltsanpassungen || []).filter((a) => a.id !== id);
      scheduleRecalculate(true);
    });
  });

  container.querySelectorAll("[data-adj-field]").forEach((inp) => {
    const field = inp.dataset.adjField;
    const id = inp.dataset.adjId;
    const isSelect = inp.tagName === "SELECT";
    inp.addEventListener(isSelect ? "change" : "input", () => {
      const adj = (state.salaryInput.gehaltsanpassungen || []).find((a) => a.id === id);
      if (!adj) return;
      if (field === "bezeichnung") {
        adj.bezeichnung = inp.value;
      } else if (field === "effectiveMonth") {
        adj.effectiveMonth = parseInt(inp.value, 10) || 7;
        state.salaryInput.gehaltsanpassungen.sort((a, b) => a.effectiveMonth - b.effectiveMonth);
      } else if (field === "newGrossMonthly" || field === "newUeberstundenpauschale") {
        const num = parseFloat(inp.value);
        adj[field] = Number.isFinite(num) ? Math.max(0, num) : 0;
      }
      scheduleRecalculate(isSelect);
    });
  });

  // Reset SZ
  const resetSZ = document.getElementById("resetSZBtn");
  if (resetSZ) {
    resetSZ.addEventListener("click", () => {
      state.salaryInput.customUZBrutto = null;
      state.salaryInput.customWRBrutto = null;
      state.salaryInput.extraBonusBrutto = 0;
      state.salaryInput.bezuege67Abs3Bis8Jahr = 0;
      scheduleRecalculate(true);
    });
  }

  // Termination inputs
  container.querySelectorAll("[data-term-str]").forEach((inp) => {
    inp.addEventListener("change", () => {
      state.terminationInput[inp.dataset.termStr] = inp.value;
      scheduleRecalculate(true);
    });
  });

  container.querySelectorAll("[data-term-num]").forEach((inp) => {
    inp.addEventListener("input", () => {
      const val = parseFloat(inp.value);
      state.terminationInput[inp.dataset.termNum] = Number.isFinite(val) ? Math.max(0, val) : 0;
      scheduleRecalculate(false);
    });
  });

  container.querySelectorAll("[data-term-bool]").forEach((inp) => {
    inp.addEventListener("change", () => {
      state.terminationInput[inp.dataset.termBool] = inp.checked;
      scheduleRecalculate(true);
    });
  });

  container.querySelectorAll("[data-paid-preset]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const p = btn.dataset.paidPreset;
      const uzFull = salaryAtMonth(state.salaryInput, state.salaryInput.uzPayoutMonth);
      const wrFull = salaryAtMonth(state.salaryInput, state.salaryInput.wrPayoutMonth);
      if (p === "none") {
        state.terminationInput.alreadyPaidUZBrutto = 0;
        state.terminationInput.alreadyPaidWRBrutto = 0;
      } else if (p === "uz") {
        state.terminationInput.alreadyPaidUZBrutto = effectiveSZBrutto(uzFull, "uz");
        state.terminationInput.alreadyPaidWRBrutto = 0;
      } else if (p === "both") {
        state.terminationInput.alreadyPaidUZBrutto = effectiveSZBrutto(uzFull, "uz");
        state.terminationInput.alreadyPaidWRBrutto = effectiveSZBrutto(wrFull, "wr");
      }
      scheduleRecalculate(true);
    });
  });

  // Payslip controls
  const pmSelect = document.getElementById("payslipMonthSelect");
  if (pmSelect) {
    pmSelect.addEventListener("change", () => {
      state.payslipMonth = parseInt(pmSelect.value, 10) || 6;
      scheduleRecalculate(true);
    });
  }

  const ctToggle = document.getElementById("considerTerminationToggle");
  if (ctToggle) {
    ctToggle.addEventListener("change", () => {
      state.payslipConsiderTermination = ctToggle.checked;
      scheduleRecalculate(true);
    });
  }

  const jumpBtn = document.getElementById("jumpExitMonthBtn");
  if (jumpBtn) {
    jumpBtn.addEventListener("click", () => {
      const exitMonth = parseInt(String(state.terminationInput.stichtag).slice(5, 7), 10) || 6;
      state.payslipMonth = exitMonth;
      scheduleRecalculate(true);
    });
  }

  const savePdfBtn = document.getElementById("savePdfBtn");
  if (savePdfBtn) savePdfBtn.addEventListener("click", () => exportPayslipPDF("save"));

  const previewPdfBtn = document.getElementById("previewPdfBtn");
  if (previewPdfBtn) previewPdfBtn.addEventListener("click", () => exportPayslipPDF("preview"));

  // Annual bar chart hover tooltip
  const chartHost = document.getElementById("annualChartHost");
  const tooltip = document.getElementById("annualChartTooltip");
  if (chartHost && tooltip && state.result) {
    const r = state.result.annualResult;
    const sz = r.sonderzahlungen;
    const s = state.salaryInput;
    const cols = chartHost.querySelectorAll(".bar-col");

    cols.forEach((col) => {
      col.addEventListener("mouseenter", () => {
        const m = parseInt(col.dataset.monthIdx, 10);
        const mRes = r.monthlyBreakdown[m - 1];
        const hasUZ = m === s.uzPayoutMonth;
        const hasWR = m === s.wrPayoutMonth;
        const totalNet = mRes.netto + (hasUZ ? sz.urlaubszuschuss.netto : 0) + (hasWR ? sz.weihnachtsremuneration.netto : 0);
        const adjs = (s.gehaltsanpassungen || []).filter((a) => a.effectiveMonth === m);

        cols.forEach((c) => {
          c.style.opacity = c === col ? "1" : "0.42";
        });

        tooltip.innerHTML = `
          <div><strong>${MONTH_NAMES[m - 1]}</strong></div>
          ${adjs.map((a) => `<div class="c-accent"><strong>↗ ${esc(a.bezeichnung)}</strong></div>`).join("")}
          <div class="tooltip-row"><span class="c-secondary">Monatsbrutto (lfd.)</span><span class="mono">${eur(mRes.grossCash)}</span></div>
          <div class="tooltip-row"><span class="c-secondary">Laufendes Netto</span><span class="mono">${eur(mRes.netto)}</span></div>
          ${hasUZ ? `<div class="tooltip-row"><span class="c-secondary">13. Gehalt (UZ)</span><span class="mono">${eur(sz.urlaubszuschuss.netto)} (Brutto ${eur(sz.urlaubszuschuss.gross)})</span></div>` : ""}
          ${hasWR ? `<div class="tooltip-row"><span class="c-secondary">14. Gehalt (WR)</span><span class="mono">${eur(sz.weihnachtsremuneration.netto)} (Brutto ${eur(sz.weihnachtsremuneration.gross)})</span></div>` : ""}
          <hr class="divider" />
          <div class="tooltip-row"><strong>Gesamt Netto</strong><strong class="mono c-green">${eur(totalNet)}</strong></div>
        `;
        const hostRect = chartHost.getBoundingClientRect();
        const colRect = col.getBoundingClientRect();
        const left = Math.min(Math.max(8, colRect.left - hostRect.left - 70), Math.max(8, hostRect.width - 245));
        tooltip.style.left = `${left}px`;
        tooltip.style.display = "block";
      });
    });

    chartHost.addEventListener("mouseleave", () => {
      cols.forEach((c) => (c.style.opacity = "1"));
      tooltip.style.display = "none";
    });
  }
}

function renderSection() {
  if (!state.result) return;
  const container = document.getElementById("sectionContainer");
  if (!container) return;

  // Preserve focus & selection if user is typing in an input
  const activeEl = document.activeElement;
  let focusKey = null;
  let selStart = null;
  let selEnd = null;
  if (activeEl && container.contains(activeEl)) {
    for (const attr of ["data-salary-num", "data-salary-opt-num", "data-salary-int", "data-term-num", "data-adj-field"]) {
      if (activeEl.hasAttribute(attr)) {
        focusKey = { attr, val: activeEl.getAttribute(attr), adjId: activeEl.getAttribute("data-adj-id") };
        try {
          selStart = activeEl.selectionStart;
          selEnd = activeEl.selectionEnd;
        } catch {
          // number inputs may not support selectionStart
        }
        break;
      }
    }
  }

  let html = "";
  if (state.section === "uebersicht") html = renderUebersicht();
  else if (state.section === "sonderzahlungen") html = renderSonderzahlungen();
  else if (state.section === "kuendigung") html = renderKuendigung();
  else if (state.section === "gehaltszettel") html = renderGehaltszettel();
  else if (state.section === "jahresverlauf") html = renderJahresverlauf();

  container.innerHTML = html;
  attachSectionListeners();

  if (focusKey) {
    let selector = `[${focusKey.attr}="${focusKey.val}"]`;
    if (focusKey.adjId) selector += `[data-adj-id="${focusKey.adjId}"]`;
    const restored = container.querySelector(selector);
    if (restored) {
      restored.focus();
      if (selStart !== null && typeof restored.setSelectionRange === "function") {
        try {
          restored.setSelectionRange(selStart, selEnd);
        } catch {
          // ignore
        }
      }
    }
  }
}

function renderAll() {
  document.getElementById("topbarTitle").textContent = SECTION_TITLES[state.section];
  document.querySelectorAll("#sidebarNav .nav-item").forEach((btn) => {
    btn.classList.toggle("active", btn.dataset.section === state.section);
  });
  renderSidebarSummary();
  renderSection();
}

// MARK: - Init

document.addEventListener("DOMContentLoaded", () => {
  document.querySelectorAll("#sidebarNav .nav-item").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.section = btn.dataset.section;
      document.getElementById("contentScroll").scrollTop = 0;
      renderAll();
    });
  });

  document.getElementById("copyJsonBtn").addEventListener("click", copySectionJSON);

  fetchDefaults();
});
