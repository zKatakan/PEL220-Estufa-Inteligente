// PEL 220 | Estufa simulada - a página.
// Recebe o estado do simulador pelo WebSocket /ws (a cada 0,5 s) e desenha:
//   - a estufa, com a VERDADE do modelo físico (cor do ar, solo, plantas, atuadores);
//   - um rótulo por dispositivo, com o que ELE publicou por último;
//   - o que o ORION sabe de cada entidade.
"use strict";

const NS = "http://www.w3.org/2000/svg";
const $ = (s) => document.querySelector(s);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g,
  (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

function svg(tag, attrs = {}, pai = null) {
  const el = document.createElementNS(NS, tag);
  for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
  if (pai) pai.appendChild(el);
  return el;
}

const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
function hex(c) { const n = parseInt(c.slice(1), 16); return [n >> 16, (n >> 8) & 255, n & 255]; }
function mistura(a, b, t) {
  const [x, y] = [hex(a), hex(b)];
  t = clamp(t, 0, 1);
  return "#" + x.map((v, i) => Math.round(v + (y[i] - v) * t).toString(16).padStart(2, "0")).join("");
}
const fmt = (v, casas) => (typeof v === "number" ? v.toFixed(casas) : (v ?? "—"));
function hhmmss(ts) { return new Date(ts * 1000).toLocaleTimeString("pt-BR", { hour12: false }); }

// ---------------------------------------------------------------------------
// Layout do desenho
// ---------------------------------------------------------------------------
const CANTEIROS_X = [260, 460, 660];          // borda esquerda de cada canteiro (180 de largura)
const VALVULAS_X = [350, 550, 750];
const CHIP_L = 170, CHIP_A = 46;
const LAYOUT = {
  dht001: { x: 24, y: 150, ax: 318, ay: 259 },
  tela001: { x: 24, y: 262, ax: 240, ay: 300 },
  ldr001: { x: 906, y: 150, ax: 779, ay: 250 },
  vent001: { x: 924, y: 480, ax: 904, ay: 462 },
  met001: { x: 24, y: 372, ax: 120, ay: 422 },       // estação externa (fora da estufa)
  gw001: { x: 24, y: 470, ax: 238, ay: 506 },        // gateway na parede esquerda
};
VALVULAS_X.forEach((x, i) => { LAYOUT[`valv00${i + 1}`] = { x: x - 85, y: 322, ax: x, ay: 373 }; });
CANTEIROS_X.forEach((x, i) => { LAYOUT[`solo00${i + 1}`] = { x: x + 5, y: 578, ax: x + 160, ay: 494 }; });

let montada = false;
let selecionado = null;                        // device_id em foco no painel (null = visão geral)
let ultimo = null;                             // último estado recebido
const ultimaPub = {};                          // para o "pulso" do rótulo
let ultimoSeq = -1;

// ---------------------------------------------------------------------------
// Montagem (uma vez)
// ---------------------------------------------------------------------------
function planta(pai, tipo, x) {
  const g = svg("g", { transform: `translate(${x} 478)` }, pai);
  const folha = (cx, cy, rx, ry, rot = 0) => svg("ellipse",
    { cx, cy, rx, ry, class: "planta", transform: `rotate(${rot} ${cx} ${cy})` }, g);
  if (tipo === 0) {                          // alface
    folha(-10, -8, 11, 8); folha(10, -8, 11, 8); folha(0, -15, 12, 10); folha(0, -6, 8, 6);
  } else if (tipo === 1) {                   // tomate
    svg("line", { x1: 0, y1: 0, x2: 0, y2: -48, stroke: "#5d7b3a", "stroke-width": 2.5 }, g);
    folha(-9, -16, 10, 5, -25); folha(9, -26, 10, 5, 25); folha(-8, -36, 9, 5, -25); folha(7, -44, 8, 4, 25);
    svg("circle", { cx: 5, cy: -18, r: 4, class: "fruto", fill: "#e53935" }, g);
    svg("circle", { cx: -5, cy: -30, r: 3.5, class: "fruto", fill: "#e53935" }, g);
  } else {                                   // manjericão
    folha(-7, -6, 6, 4, -20); folha(7, -6, 6, 4, 20); folha(-5, -14, 5, 4, -20);
    folha(5, -14, 5, 4, 20); folha(0, -21, 5, 4); folha(0, -9, 4, 6);
  }
  return g;
}

function montarCena(estado) {
  const irrig = $("#irrigacao");
  VALVULAS_X.forEach((x, i) => {
    const g = svg("g", { transform: `translate(${x} 384)` }, irrig);
    svg("line", { x1: 0, y1: 11, x2: 0, y2: 22, stroke: "#78909c", "stroke-width": 3 }, g);
    svg("line", { x1: -75, y1: 22, x2: 75, y2: 22, stroke: "#78909c", "stroke-width": 3, "stroke-linecap": "round" }, g);
    const gotas = svg("g", { id: `gotas-${i}` }, g);
    for (const dx of [-60, -20, 20, 60]) svg("line", { x1: dx, y1: 27, x2: dx, y2: 92, class: "gotejo" }, gotas);
    svg("rect", { x: -11, y: -11, width: 22, height: 22, rx: 4, fill: "#90a4ae", stroke: "#37474f", "stroke-width": 1.5 }, g);
    svg("circle", { id: `luz-valv-${i}`, r: 5, fill: "#cfd8dc" }, g);
  });

  const canteiros = $("#canteiros");
  CANTEIROS_X.forEach((x, i) => {
    const c = estado.fisica.canteiros[i];
    const g = svg("g", {}, canteiros);
    svg("rect", { x: x + 8, y: 509, width: 7, height: 31, fill: "#5d4037" }, g);
    svg("rect", { x: x + 165, y: 509, width: 7, height: 31, fill: "#5d4037" }, g);
    svg("rect", { x: x - 4, y: 502, width: 188, height: 7, rx: 2, fill: "#6d4c41" }, g);
    svg("rect", { id: `solo-${i}`, x, y: 478, width: 180, height: 24, rx: 3, fill: "#8d6e63" }, g);
    const rot = svg("text", { x: x + 80, y: 495, "text-anchor": "middle", "font-size": 12, "font-weight": 700,
      fill: "#fff", "font-family": "system-ui, sans-serif" }, g);
    rot.textContent = `${c.nome} · ${c.cultura}`;
    const plantas = svg("g", { id: `plantas-${i}` }, g);
    for (let k = 0; k < 4; k++) planta(plantas, i, x + 22 + 38 * k);
    // sonda do sensor de solo
    svg("rect", { x: x + 157, y: 458, width: 6, height: 36, fill: "#37474f" }, g);
    svg("rect", { x: x + 153, y: 450, width: 14, height: 9, rx: 2, fill: "#26a69a" }, g);
  });

  const guias = $("#guias"), chips = $("#chips");
  for (const d of estado.dispositivos) {
    const p = LAYOUT[d.id];
    if (!p) continue;
    const sx = clamp(p.ax, p.x, p.x + CHIP_L), sy = clamp(p.ay, p.y, p.y + CHIP_A);
    svg("line", { x1: sx, y1: sy, x2: p.ax, y2: p.ay, class: "guia" }, guias);
    svg("circle", { cx: p.ax, cy: p.ay, r: 2.5, fill: "#7d8a97" }, guias);

    const g = svg("g", { id: `chip-${d.id}`, class: "chip", transform: `translate(${p.x} ${p.y})`,
      tabindex: 0, role: "button", "aria-label": `${d.id}, ${d.nome}` }, chips);
    svg("rect", { class: "fundo", width: CHIP_L, height: CHIP_A, rx: 8 }, g);
    svg("circle", { class: "ponto", cx: 13, cy: 15, r: 5, fill: "#9aa5b1" }, g);
    svg("text", { class: "id", x: 24, y: 19 }, g).textContent = d.id;
    svg("text", { class: "nome", x: CHIP_L - 8, y: 19, "text-anchor": "end" }, g).textContent = d.nome;
    svg("text", { class: "valor", x: 12, y: 38 }, g);
    g.addEventListener("click", () => selecionar(d.id));
    g.addEventListener("keydown", (e) => {
      if (e.key === "Enter" || e.key === " ") { e.preventDefault(); selecionar(d.id); }
    });
  }
  montada = true;
}

// ---------------------------------------------------------------------------
// Atualização da cena (a cada estado)
// ---------------------------------------------------------------------------
function atualizarCena(s) {
  const h = s.relogio.hora;
  $("#relogio").textContent =
    `Dia ${s.relogio.dia} · ${String(Math.floor(h)).padStart(2, "0")}:${String(Math.floor((h % 1) * 60)).padStart(2, "0")}`;

  // céu
  const neb = s.clima.nebulosidade;
  const sol = Math.max(0, Math.sin(Math.PI * (h - 6) / 12)) * (h >= 6 && h <= 18 ? 1 : 0);
  const luz = Math.min(1, sol * 2.2) * (0.55 + 0.45 * neb);
  let baixo = mistura("#1e2d50", "#d4ecf8", luz);
  if (sol > 0 && sol < 0.35) baixo = mistura(baixo, "#f6a96b", (1 - sol / 0.35) * 0.55);
  $("#ceu-a").setAttribute("stop-color", mistura("#0b1630", "#5fb2e6", luz));
  $("#ceu-b").setAttribute("stop-color", baixo);
  const nuvens = $("#nuvens");
  nuvens.setAttribute("opacity", clamp((1 - neb) / 0.6, 0.08, 1).toFixed(2));
  nuvens.setAttribute("fill", mistura("#5a6578", "#ffffff", luz));

  const gSol = $("#sol"), gLua = $("#lua");
  if (h >= 6 && h <= 18) {
    gSol.setAttribute("transform", `translate(${60 + (h - 6) / 12 * 980} ${520 - Math.sin(Math.PI * (h - 6) / 12) * 440})`);
    gSol.setAttribute("opacity", (0.35 + 0.65 * neb).toFixed(2));
  } else gSol.setAttribute("opacity", 0);
  const hl = h < 6 ? h + 24 : h;
  if (hl >= 18 && hl <= 30) {
    gLua.setAttribute("transform", `translate(${60 + (hl - 18) / 12 * 980} ${520 - Math.sin(Math.PI * (hl - 18) / 12) * 400})`);
    gLua.setAttribute("opacity", 1);
  } else gLua.setAttribute("opacity", 0);
  $("#txt-clima").textContent =
    `Externo ${fmt(s.clima.t_ext, 1)} °C · UR ${fmt(s.clima.ur_ext, 0)} % · Sol ${s.clima.rs} W/m²`;

  // a verdade física
  const f = s.fisica;
  const matiz = 210 - clamp((f.temperatura - 15) / 20, 0, 1) * 210;
  $("#ar").setAttribute("fill", `hsl(${matiz.toFixed(0)} 75% 55%)`);
  $("#tela-pano").style.transform = `scaleX(${f.efeito.tela > 0 ? 1 : 0.02})`;
  $("#pas").classList.toggle("girando", f.efeito.ventilador > 0);
  $("#fluxo").setAttribute("opacity", f.efeito.ventilador > 0 ? 1 : 0);

  f.canteiros.forEach((c, i) => {
    $(`#solo-${i}`).setAttribute("fill", mistura("#d7b98e", "#4e342e", (c.umidade_solo - 0.15) / 0.25));
    const ks = c.estresse;
    const cor = ks >= 0.5 ? mistura("#c0ca33", "#43a047", (ks - 0.5) / 0.5) : mistura("#8d6e63", "#c0ca33", ks / 0.5);
    const g = $(`#plantas-${i}`);
    g.querySelectorAll(".planta").forEach((el) => el.setAttribute("fill", cor));
    g.querySelectorAll(".fruto").forEach((el) => el.setAttribute("opacity", ks > 0.3 ? 1 : 0));
    g.querySelectorAll(":scope > g").forEach((p) => {
      const base = p.getAttribute("transform").replace(/ scale\(.*\)$/, "");
      p.setAttribute("transform", `${base} scale(1 ${(0.7 + 0.3 * ks).toFixed(3)})`);
    });
    const efeito = f.efeito.valvulas[i];
    const gotas = $(`#gotas-${i}`);
    gotas.querySelectorAll(".gotejo").forEach((l) => l.classList.toggle("ativo", efeito > 0));
    gotas.setAttribute("opacity", efeito > 0 && efeito < 1 ? 0.35 : 1);
  });

  // rótulos: o que cada DISPOSITIVO publicou
  for (const d of s.dispositivos) {
    const g = $(`#chip-${d.id}`);
    if (!g) continue;
    const thing = (d.entidade_iota || "").startsWith("Thing:");
    g.classList.toggle("nao-prov", !d.provisionado && s.exigir_provisionamento);
    g.classList.toggle("sem-energia", !d.energia);
    g.classList.toggle("falha", d.falha !== "nenhuma");
    g.classList.toggle("sel", d.id === selecionado);
    let cor = "#2e7d32";
    if (!d.provisionado && s.exigir_provisionamento) cor = "#9aa5b1";
    else if (thing) cor = "#7b1fa2";
    else if (!d.energia) cor = "#37474f";
    else if (d.falha !== "nenhuma") cor = "#e08a00";
    g.querySelector(".ponto").setAttribute("fill", cor);
    g.querySelector(".valor").textContent = textoChip(d, s);
    if (d.ultima_pub && ultimaPub[d.id] !== d.ultima_pub) {
      if (ultimaPub[d.id] !== undefined) {
        g.classList.remove("pulso"); void g.getBBox(); g.classList.add("pulso");
      }
      ultimaPub[d.id] = d.ultima_pub;
    }
  }
  VALVULAS_X.forEach((_, i) => {
    const d = s.dispositivos.find((x) => x.id === `valv00${i + 1}`);
    $(`#luz-valv-${i}`).setAttribute("fill", d && d.ligado ? "#29b6f6" : "#cfd8dc");
  });
}

function textoChip(d, s) {
  if (!d.energia) return "sem energia";
  if (d.papel === "atuador") return (d.ligado ? "ON" : "OFF") + (d.falha === "defeito" ? "  (defeito)" : "");
  if (!d.provisionado && s.exigir_provisionamento) return "não provisionado";
  const c = d.ultima_carga;
  if (!c) return "aguardando…";
  if ("c" in c) return `dia ${c.d} · ${c.c} · ${c.x}×`;
  if ("r" in c) return `${fmt(c.t, 1)} °C · ${fmt(c.h, 0)} % · ${c.r} W/m²`;
  if ("t" in c) return `${fmt(c.t, 1)} °C · ${fmt(c.h, 0)} %`;
  if ("l" in c) return `${c.l.toLocaleString("pt-BR")} lx`;
  if ("m" in c) return `${fmt(c.m, 3)} m³/m³`;
  return JSON.stringify(c);
}

// ---------------------------------------------------------------------------
// Painel da direita
// ---------------------------------------------------------------------------
function selecionar(id) {
  selecionado = selecionado === id ? null : id;
  montarPainel();
  if (ultimo) { atualizarPainel(ultimo); atualizarCena(ultimo); atualizarOrion(ultimo); }
}

function montarPainel() {
  const p = $("#painel");
  if (!selecionado || !ultimo) {
    p.innerHTML = `
      <h2>A estufa <small>visão geral</small></h2>
      <p class="dica">Clique em um rótulo do desenho (ou numa linha da tabela do Orion) para ver um dispositivo.</p>
      <h3>Verdade do modelo físico</h3>
      <table class="tres"><tbody id="p-geral"></tbody></table>
      <p class="dica">Só o simulador conhece estes valores. A plataforma sabe apenas o que os sensores publicam:
        com ruído, com atraso e, às vezes, errado.</p>
      <h3>Plataforma</h3>
      <dl id="p-plataforma"></dl>`;
    return;
  }
  const d = ultimo.dispositivos.find((x) => x.id === selecionado);
  const falhas = d.papel === "sensor" ? ["nenhuma", "travado", "pico", "deriva"] : ["nenhuma", "defeito"];
  p.innerHTML = `
    <h2>${esc(d.id)} <small>${esc(d.nome)}</small></h2>
    <dl>
      <dt>Entidade</dt><dd>${esc(d.entidade)}</dd>
      <dt>Tipo</dt><dd>${esc(d.tipo)}</dd>
      <dt>Modelo</dt><dd>${esc(d.modelo)}</dd>
      <dt>IoT Agent</dt><dd id="p-prov"></dd>
    </dl>
    <h3>Três visões do mesmo dado</h3>
    <table class="tres">
      <thead><tr><th></th><th>Verdade (modelo)</th><th>Dispositivo</th><th>Orion</th></tr></thead>
      <tbody id="p-tres"></tbody>
    </table>
    <h3>Ações na estufa</h3>
    <div class="controles">
      <label><input type="checkbox" id="p-energia"> energia</label>
      <label>falha <select id="p-falha">${falhas.map((f) => `<option>${f}</option>`).join("")}</select></label>
    </div>
    ${d.papel === "atuador" ? `
    <div class="controles" style="margin-top:10px">
      <button class="botao" data-cmd="on">on pelo Orion</button>
      <button class="botao" data-cmd="off">off pelo Orion</button>
      <button class="botao secundario" id="p-botao">botão local</button>
    </div>
    <p class="dica"><b>Pelo Orion</b> é o caminho de uma aplicação: PATCH no Orion → IoT Agent → MQTT → dispositivo → cmdexe.
      O <b>botão local</b> muda o relé na estufa; o Orion só fica sabendo pela medida seguinte.</p>` : `
    <p class="dica"><b>Travado</b> repete a última leitura; <b>pico</b> solta valores absurdos de vez em quando;
      <b>deriva</b> se afasta da verdade aos poucos. Compare as colunas acima.</p>`}
    <p class="dica" id="p-resp"></p>
    <h3>Tópicos MQTT</h3>
    <ul class="topicos">${Object.entries(d.topicos).map(([k, v]) => `<li><b>${k}</b>${esc(v)}</li>`).join("")}</ul>
    <h3>Última mensagem publicada <span id="p-idade"></span></h3>
    <pre class="json" id="p-carga"></pre>
    <h3>Entidade no Orion (keyValues)</h3>
    <pre class="json" id="p-orion"></pre>
    <p style="margin-top:12px"><button class="botao secundario" id="p-voltar">← visão geral</button></p>`;

  $("#p-voltar").onclick = () => selecionar(selecionado);
  $("#p-energia").onchange = (e) => acao({ acao: "energia", dispositivo: d.id, valor: e.target.checked });
  $("#p-falha").onchange = (e) => acao({ acao: "falha", dispositivo: d.id, valor: e.target.value });
  if (d.papel === "atuador") {
    $("#p-botao").onclick = () => acao({ acao: "botao", dispositivo: d.id });
    p.querySelectorAll("[data-cmd]").forEach((b) => {
      b.onclick = async () => {
        $("#p-resp").textContent = "enviando…";
        const r = await acao({ acao: "comando_orion", dispositivo: d.id, valor: b.dataset.cmd });
        $("#p-resp").innerHTML = r.erro ? `<span class="morto">${esc(r.erro)}</span>`
          : `${esc(r.pedido)}<br>corpo ${esc(JSON.stringify(r.corpo))} → <b>${r.status}</b>`
            + (r.status === 204 ? " (o Orion encaminhou; quem confirma é o dispositivo)" : ` ${esc(r.resposta)}`);
      };
    });
  }
}

function classeIdade(seg, intervalo) {
  if (seg == null) return "";
  return seg <= 2 * intervalo + 3 ? "fresco" : seg <= 60 ? "velho" : "morto";
}
const textoIdade = (seg) => (seg == null ? "—" : `${Math.max(0, seg).toFixed(0)} s`);

function atualizarPainel(s) {
  if (!selecionado) {
    const corpo = $("#p-geral");
    if (!corpo) return;
    const f = s.fisica;
    corpo.innerHTML = `
      <tr><td>Temperatura do ar</td><td>${fmt(f.temperatura, 2)} °C</td></tr>
      <tr><td>Umidade do ar</td><td>${fmt(f.umidade, 1)} %</td></tr>
      <tr><td>Radiação sobre as plantas</td><td>${f.radiacao_interna} W/m²</td></tr>
      ${f.canteiros.map((c) => `<tr><td>Canteiro ${c.nome} (${esc(c.cultura)})</td>
        <td>${fmt(c.umidade_solo, 3)} m³/m³ · Ks ${fmt(c.estresse, 2)}</td></tr>`).join("")}
      <tr><td>Ventilador · tela</td><td>${f.efeito.ventilador > 0 ? "girando" : "parado"} · ${f.efeito.tela > 0 ? "estendida" : "recolhida"}</td></tr>`;
    const prov = s.dispositivos.filter((d) => d.provisionado).length;
    const pl = s.plataforma;
    $("#p-plataforma").innerHTML = `
      <dt>Provisionados</dt><dd>${prov} de ${s.dispositivos.length}</dd>
      <dt>Mensagens</dt><dd>${s.publicacoes} publicadas</dd>
      <dt>Intervalo</dt><dd>${s.intervalo} s entre medidas</dd>
      <dt>Tenant</dt><dd>${esc(pl.service)} ${esc(pl.servicepath)}</dd>
      <dt>Chave</dt><dd>${esc(pl.apikey)}</dd>
      <dt>Orion</dt><dd>${esc(pl.orion_url)}</dd>
      <dt>IoT Agent</dt><dd>${esc(pl.iota_url)}</dd>`;
    return;
  }
  const d = s.dispositivos.find((x) => x.id === selecionado);
  if (!d || !$("#p-tres")) return;
  const o = s.plataforma.entidades[d.entidade] || {};
  const c = d.ultima_carga || {};
  const f = s.fisica;
  const idadeDisp = d.ultima_pub ? s.agora - d.ultima_pub : null;
  let linhas = [];
  if (d.id.startsWith("dht")) {
    linhas = [["Temperatura", `${fmt(f.temperatura, 2)} °C`, fmt(c.t, 1), fmt(o.temperature, 1)],
              ["Umidade", `${fmt(f.umidade, 1)} %`, fmt(c.h, 1), fmt(o.humidity, 1)]];
  } else if (d.id.startsWith("ldr")) {
    linhas = [["Luminosidade", `${Math.round(f.radiacao_interna * 120)} lx`, c.l ?? "—", o.illuminance ?? "—"]];
  } else if (d.id.startsWith("met")) {
    linhas = [["Temperatura externa", `${fmt(s.clima.t_ext, 1)} °C`, fmt(c.t, 1), fmt(o.temperature, 1)],
              ["Umidade externa", `${fmt(s.clima.ur_ext, 0)} %`, fmt(c.h, 0), fmt(o.humidity, 0)],
              ["Radiação solar", `${s.clima.rs} W/m²`, c.r ?? "—", o.solarRadiation ?? "—"]];
  } else if (d.id.startsWith("gw")) {
    const h = s.relogio.hora;
    const hm = `${String(Math.floor(h)).padStart(2, "0")}:${String(Math.floor((h % 1) * 60)).padStart(2, "0")}`;
    linhas = [["Relógio da estufa", `dia ${s.relogio.dia} · ${hm}`, c.c ? `dia ${c.d} · ${c.c}` : "—",
               o.localTime ? `dia ${o.day} · ${o.localTime}` : "—"],
              ["Escala de tempo", `${s.aceleracao}×`, c.x != null ? `${c.x}×` : "—", o.timeScale != null ? `${o.timeScale}×` : "—"]];
  } else if (d.id.startsWith("solo")) {
    const cv = f.canteiros[d.canteiro];
    linhas = [["Umidade do solo", fmt(cv.umidade_solo, 3), fmt(c.m, 3), fmt(o.soilMoisture, 3)],
              ["ADC", "—", c.a ?? "—", o.adc ?? "—"]];
  } else {
    const ef = d.efeito >= 1 ? "age" : d.efeito > 0 ? `age ${Math.round(d.efeito * 100)} %` : "não age";
    const cmd = ["on", "off"].map((k) => o[`${k}_status`] ? `${k} ${o[`${k}_status`]}` : null).filter(Boolean).join(" · ");
    linhas = [["Estado", ef, d.ligado ? "ON" : "OFF", o.state ?? "—"],
              ["Comandos", "—", "—", cmd || "—"]];
  }
  linhas.push(["Atualizado há", "agora",
    `<span class="${classeIdade(idadeDisp, s.intervalo)}">${textoIdade(idadeDisp)}</span>`,
    `<span class="${classeIdade(o._idade, s.intervalo)}">${textoIdade(o._idade)}</span>`]);
  $("#p-tres").innerHTML = linhas.map((l) => `<tr>${l.map((v) => `<td>${v}</td>`).join("")}</tr>`).join("");

  const thing = (d.entidade_iota || "").startsWith("Thing:");
  $("#p-prov").innerHTML = d.provisionado
    ? (thing ? `<span style="color:var(--thing)">auto-provisionado como ${esc(d.entidade_iota)}</span>` : "provisionado")
    : `<span class="velho">não provisionado — não publica</span>`;
  const en = $("#p-energia"); if (document.activeElement !== en) en.checked = d.energia;
  const fa = $("#p-falha"); if (document.activeElement !== fa) fa.value = d.falha;
  $("#p-carga").textContent = d.ultima_carga ? `${d.topicos.attrs}\n${JSON.stringify(d.ultima_carga)}` : "(nada publicado ainda)";
  $("#p-idade").textContent = "";
  const semMeta = Object.fromEntries(Object.entries(o).filter(([k]) => !k.startsWith("_")));
  $("#p-orion").textContent = Object.keys(semMeta).length ? JSON.stringify(semMeta, null, 2) : "(a entidade não existe no Orion)";
}

// ---------------------------------------------------------------------------
// Parte de baixo: log MQTT e tabela do Orion
// ---------------------------------------------------------------------------
function atualizarLog(s) {
  const fim = s.log.length ? s.log[s.log.length - 1].seq : 0;
  if (fim === ultimoSeq) return;
  ultimoSeq = fim;
  $("#log").innerHTML = s.log.slice().reverse().map((m) => `
    <li class="${m.dir}"><span class="t">${hhmmss(m.ts)}</span><span class="d">${m.dir === "pub" ? "↑" : "↓"}</span>
      <span><span class="topico">${esc(m.topico)}</span> <span class="carga">${esc(m.carga)}</span></span></li>`).join("")
    || `<li><span></span><span></span><span class="vazio">nenhuma mensagem ainda</span></li>`;
}

const ATRIBUTOS = ["temperature", "humidity", "illuminance", "soilMoisture", "adc", "state", "name", "area"];
function atualizarOrion(s) {
  const pl = s.plataforma;
  $("#orion-sub").textContent = `fiware-service: ${pl.service} · fiware-servicepath: ${pl.servicepath}`;
  const porEntidade = Object.fromEntries(s.dispositivos.map((d) => [d.entidade, d.id]));
  const ordem = ["urn:ngsi-ld:Greenhouse:001", ...s.dispositivos.map((d) => d.entidade)];
  const linhas = ordem.filter((id) => pl.entidades[id]).map((id) => {
    const e = pl.entidades[id];
    const valores = ATRIBUTOS.filter((k) => k in e).map((k) => `${k} <b>${esc(e[k])}</b>`).join("<br>");
    const cmd = ["on", "off"].filter((k) => e[`${k}_status`])
      .map((k) => `${k} ${esc(e[`${k}_status`])}`).join("<br>");
    const dev = porEntidade[id];
    return `<tr data-dev="${dev || ""}" class="${dev && dev === selecionado ? "sel" : ""}">
      <td>${esc(id.replace("urn:ngsi-ld:", ""))}</td><td>${valores || "<span class='vazio'>só os comandos</span>"}</td>
      <td>${cmd || "—"}</td><td class="${classeIdade(e._idade, s.intervalo)}">${textoIdade(e._idade)}</td></tr>`;
  });
  const corpo = $("#orion tbody");
  corpo.innerHTML = linhas.join("") || `<tr><td colspan="4" class="vazio">${
    pl.orion === true ? "nenhuma entidade da estufa no Orion" : "Orion fora do alcance"}</td></tr>`;
  corpo.querySelectorAll("tr[data-dev]").forEach((tr) => {
    if (tr.dataset.dev) tr.onclick = () => selecionar(tr.dataset.dev);
  });
}

function atualizarTopo(s) {
  document.querySelectorAll("[data-acao]").forEach((b) => {
    const ativo = (b.dataset.acao === "velocidade" && Number(b.dataset.valor) === s.aceleracao)
      || (b.dataset.acao === "clima" && b.dataset.valor === s.clima.modo);
    b.classList.toggle("ativo", ativo);
  });
  const pl = s.plataforma;
  const sinal = (id, v, msg) => {
    const el = $(id);
    el.classList.toggle("ok", v === true);
    el.classList.toggle("falhou", v !== true && v !== null && v !== undefined);
    el.title = v === true ? "respondendo" : (v ? `${msg}: ${v}` : "ainda não consultado");
  };
  sinal("#st-mqtt", pl.mqtt || "desconectado", "broker");
  sinal("#st-iota", pl.iota, pl.iota_url);
  sinal("#st-orion", pl.orion, pl.orion_url);

  const nenhum = !s.dispositivos.some((d) => d.provisionado);
  const aviso = $("#aviso");
  aviso.hidden = !(nenhum && s.exigir_provisionamento);
  $("#aviso-texto").textContent = pl.iota === true
    ? "Nenhum dispositivo provisionado: a estufa está muda. Provisione pelo Postman (coleção da estufa) ou aqui mesmo."
    : `O IoT Agent não responde em ${pl.iota_url}. Suba a Etapa 2 (docker compose up -d iot-agent): até lá, nenhum dispositivo publica.`;
}

// ---------------------------------------------------------------------------
// Comunicação com o simulador
// ---------------------------------------------------------------------------
async function acao(corpo) {
  const r = await fetch("api/acao", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(corpo) });
  return r.json();
}

function receber(s) {
  ultimo = s;
  if (!montada) { montarCena(s); montarPainel(); }
  atualizarTopo(s);
  atualizarCena(s);
  atualizarPainel(s);
  atualizarLog(s);
  atualizarOrion(s);
}

function conectar() {
  const ws = new WebSocket(`${location.protocol === "https:" ? "wss" : "ws"}://${location.host}${location.pathname.replace(/[^/]*$/, "")}ws`);
  ws.onopen = () => { $("#st-pagina").classList.add("ok"); $("#st-pagina").classList.remove("falhou"); };
  ws.onmessage = (e) => receber(JSON.parse(e.data));
  ws.onclose = () => {
    $("#st-pagina").classList.remove("ok"); $("#st-pagina").classList.add("falhou");
    setTimeout(conectar, 2000);
  };
}

// ---------------------------------------------------------------------------
// Botões e diálogo
// ---------------------------------------------------------------------------
document.querySelectorAll("button[data-acao]").forEach((b) => {
  b.onclick = () => {
    const v = b.dataset.valor;
    acao({ acao: b.dataset.acao, valor: Number.isNaN(Number(v)) ? v : Number(v) });
  };
});

function abrirDialogo(titulo, html) {
  $("#dlg-titulo").textContent = titulo;
  $("#dlg-corpo").innerHTML = html;
  $("#dialogo").showModal();
}
$("#dlg-fechar").onclick = () => $("#dialogo").close();

document.querySelectorAll("[data-abrir=requisicoes]").forEach((b) => {
  b.onclick = async () => {
    const lista = await (await fetch("api/provisionamento")).json();
    const pl = ultimo ? ultimo.plataforma : { service: "fei", servicepath: "/pel220" };
    abrirDialogo("Requisições de provisionamento", `
      <p class="dica" style="margin-top:0">Todas com os cabeçalhos <code>fiware-service: ${esc(pl.service)}</code>,
        <code>fiware-servicepath: ${esc(pl.servicepath)}</code> e <code>Content-Type: application/json</code>.
        Os endereços são os de dentro da rede do Docker; do seu computador, use <code>localhost:1026</code> e <code>localhost:4041</code>.</p>
      ${lista.map((r) => `<div class="req"><h3>${esc(r.nome)}</h3><code>${esc(r.metodo)} ${esc(r.url)}</code>
        <pre class="json">${esc(JSON.stringify(r.corpo, null, 2))}</pre></div>`).join("")}`);
  };
});

async function provisionar(botao) {
  botao.disabled = true;
  try {
    const r = await (await fetch("api/provisionar", { method: "POST" })).json();
    abrirDialogo("Provisionamento", `<ul class="resultado">${r.map((x) =>
      `<li>${esc(x.nome)} → <b>${x.status ?? "sem resposta"}</b> ${esc(x.nota)}</li>`).join("")}</ul>
      <p class="dica">Em até 2 s o simulador percebe os dispositivos no IoT Agent e eles começam a publicar.</p>`);
  } finally { botao.disabled = false; }
}
$("#btn-provisionar").onclick = (e) => provisionar(e.target);
$("#btn-provisionar-2").onclick = (e) => provisionar(e.target);
$("#btn-remover").onclick = async (e) => {
  if (!confirm(`Remover os ${ultimo ? ultimo.dispositivos.length : 12} dispositivos do IoT Agent e as entidades da estufa do Orion?\n` +
               "O grupo de serviço (chave pel220) fica, porque a ESP32 da Aula 7 também o usa.")) return;
  e.target.disabled = true;
  try {
    const r = await (await fetch("api/remover", { method: "POST" })).json();
    abrirDialogo("Remoção", `<ul class="resultado">${r.map((x) => `<li>${esc(x.nome)} → <b>${esc(x.status)}</b></li>`).join("")}</ul>`);
  } finally { e.target.disabled = false; }
};

conectar();
