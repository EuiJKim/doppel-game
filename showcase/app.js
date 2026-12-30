// 전시장 화면. data/catalog.json 을 읽어 구역과 카드를 그린다. 프레임워크 없음.

const SECTIONS = [
  { kind: "game", title: "게임", unit: "개",
    desc: "games/ 폴더의 게임. 상태와 확인 범위는 각 게임의 README 에서 옮겨 왔다." },
  { kind: "model", title: "3D 모델", unit: "개",
    desc: "asset-studio/mesh 가 씨앗 값으로 만든 견본. 카드를 누르면 GLB 파일을 직접 돌려 볼 수 있다." },
  { kind: "anim", title: "애니메이션", unit: "개",
    desc: "asset-studio/anim 이 만든 동작 견본과 검사(lint) 점수.",
    empty: "아직 견본이 없다. asset-studio/anim/samples/ 에 견본이 생긴 뒤 build.py 를 다시 돌리면 여기에 채워진다." },
  { kind: "image", title: "이미지", unit: "장",
    desc: "이미지 생성 API 를 실제로 돌려 본 사례. 여기 있는 그림은 모두 AI 가 생성했거나 그것을 후처리한 것이다." },
  { kind: "doc", title: "지식", unit: "묶음",
    desc: "knowledge/ 폴더의 문서 목록. 누르면 GitHub 의 해당 문서로 간다." },
];
const KIND_NAME = Object.fromEntries(SECTIONS.map((s) => [s.kind, s.title]));

const $ = (sel, el = document) => el.querySelector(sel);
const $$ = (sel, el = document) => [...el.querySelectorAll(sel)];
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) =>
  ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

const state = { q: "", kind: "all", group: "all" };
let catalog = null;
let byId = new Map();
let viewerHandle = null;   // 열려 있는 3D 뷰어
let openId = null;

// ---------------------------------------------------------------- 화면 모드

function effectiveTheme() {
  return document.documentElement.dataset.theme ||
    (matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light");
}
$("#theme").addEventListener("click", () => {
  const next = effectiveTheme() === "dark" ? "light" : "dark";
  document.documentElement.dataset.theme = next;
  try { localStorage.setItem("showcase-theme", next); } catch (e) { /* 저장 못 해도 동작은 한다 */ }
});

// ---------------------------------------------------------------- 카드

function badges(it) {
  const out = [];
  if (it.flags?.ai) out.push(`<span class="tag tag-ai">AI 생성</span>`);
  if (it.kind === "image" && it.flags && !it.flags.ai) out.push(`<span class="tag">후처리</span>`);
  if (it.flags?.approx) out.push(`<span class="tag tag-warn">미리보기는 근사 그림</span>`);
  return out.join("");
}

function imgTag(it, extra = "") {
  const cls = [it.flags?.alpha ? "checker" : "", it.flags?.pixel ? "pixel" : ""].join(" ").trim();
  return `<img src="${esc(it.thumb)}" width="${it.tw}" height="${it.th}" alt="" loading="lazy" decoding="async" class="${cls}" ${extra}>`;
}

function cardHtml(it) {
  if (it.kind === "game") return gameHtml(it);
  if (it.kind === "doc") return docHtml(it);
  const corner = it.badge ? `<span class="corner">${esc(it.badge)}</span>` : "";
  const gif = it.flags?.animated ? `<span class="corner corner-l">GIF</span>` : "";
  const hover = it.kind === "anim" && it.media?.[0]?.animated ? `data-hover="${esc(it.media[0].src)}"` : "";
  return `
  <button type="button" class="card card-${it.kind}" data-id="${esc(it.id)}" data-open="${esc(it.id)}">
    <span class="shot">${imgTag(it, hover)}${gif}${corner}</span>
    <span class="cap">
      <span class="cap-title">${esc(it.title)}</span>
      <span class="cap-sub">${esc(it.label)}</span>
    </span>
  </button>`;
}

function gameHtml(it) {
  const strip = it.media.slice(0, 8).map((m, i) => `
    <button type="button" class="strip-btn" data-open="${esc(it.id)}" data-media="${i}" aria-label="미리보기 ${i + 1}: ${esc(m.caption)}">
      <img src="${esc(m.thumb)}" alt="" loading="lazy" decoding="async"></button>`).join("");
  const hero = it.media[0];
  return `
  <article class="game" data-id="${esc(it.id)}">
    <button type="button" class="game-shot" data-open="${esc(it.id)}" data-media="0" aria-label="${esc(it.title)} 크게 보기">
      ${hero ? `<img src="${esc(hero.src)}" width="${hero.w}" height="${hero.h}" alt="${esc(hero.caption)}" decoding="async">` : `<span class="no-shot">미리보기 없음</span>`}
      ${it.flags?.approx ? `<span class="corner corner-l">근사 그림</span>` : ""}
    </button>
    <div class="game-body">
      ${it.status ? `<p class="status"><span class="dot"></span>${esc(it.status)}</p>` : ""}
      <h3>${esc(it.title)}</h3>
      <p class="tagline">${esc(it.summary)}</p>
      ${it.intro && it.intro !== it.summary ? `<p class="intro">${esc(it.intro)}</p>` : ""}
      ${it.flags?.approx ? `<p class="fineprint">미리보기는 로블록스 화면이 아니라 스튜디오 없이 그린 근사 그림이다.</p>` : ""}
      <div class="strip">${strip}</div>
      <p class="actions">
        <button type="button" class="btn" data-open="${esc(it.id)}">내력 보기</button>
        <a class="btn btn-ghost" href="${esc(it.links[0]?.href || "#")}" target="_blank" rel="noopener">README</a>
      </p>
    </div>
  </article>`;
}

function docHtml(it) {
  const kids = it.children.map((c) => `
    <li data-text="${esc((c.title + " " + c.desc + " " + c.file).toLowerCase())}">
      <a href="${esc(c.href)}" target="_blank" rel="noopener">${esc(c.title)}</a>
      ${c.desc ? `<span class="doc-desc">${esc(c.desc)}</span>` : ""}
    </li>`).join("");
  return `
  <article class="doc" data-id="${esc(it.id)}">
    <header>
      <h3><a href="${esc(it.href)}" target="_blank" rel="noopener">${esc(it.title)}</a></h3>
      <p class="path">${esc(it.label)}</p>
    </header>
    ${it.summary ? `<p class="doc-sum">${esc(it.summary)}</p>` : ""}
    ${kids ? `<ul>${kids}</ul>` : ""}
  </article>`;
}

// ---------------------------------------------------------------- 구역

function render() {
  const items = catalog.items;

  $("#stats").innerHTML = SECTIONS.map((s) => {
    const n = s.kind === "doc"
      ? items.filter((i) => i.kind === "doc").reduce((a, d) => a + d.children.length, 0)
      : catalog.counts[s.kind] || 0;
    return `<a href="#sec-${s.kind}"><b>${n}</b><span>${s.kind === "doc" ? "지식 문서" : s.title}</span></a>`;
  }).join("");

  $("#kinds").innerHTML = [`<button type="button" class="chip" data-kind="all" aria-pressed="true">전체</button>`]
    .concat(SECTIONS.map((s) => `<button type="button" class="chip" data-kind="${s.kind}" aria-pressed="false">${s.title}</button>`))
    .join("");

  $("#sections").innerHTML = SECTIONS.map((s, idx) => {
    const list = items.filter((i) => i.kind === s.kind);
    let body, extra = "", desc = s.desc;
    if (s.kind === "doc") {
      const top = list.find((d) => d.top);
      if (top?.summary) desc = top.summary + " 누르면 GitHub 의 해당 문서로 간다.";
      body = `<div class="grid grid-doc">${list.filter((d) => !d.top || d.children.length).map(cardHtml).join("")}</div>`;
    } else {
      body = `<div class="grid grid-${s.kind}">${list.map(cardHtml).join("")}</div>`;
    }
    if (s.kind === "image" && list.length) {
      const groups = [...new Set(list.map((i) => i.group))];
      extra = `<div class="chips sub" id="groups" role="group" aria-label="이미지 묶음">
        <button type="button" class="chip chip-s" data-group="all" aria-pressed="true">모두</button>
        ${groups.map((g) => `<button type="button" class="chip chip-s" data-group="${esc(g)}" aria-pressed="false">${esc(g)}</button>`).join("")}
      </div>`;
    }
    const empty = !list.length
      ? `<p class="empty">${esc(s.empty || "아직 전시할 것이 없다.")}</p>` : "";
    return `
    <section class="sec" id="sec-${s.kind}" data-kind="${s.kind}" aria-labelledby="h-${s.kind}">
      <header class="sec-head">
        <span class="sec-no">${String(idx + 1).padStart(2, "0")}</span>
        <h2 id="h-${s.kind}">${s.title}</h2>
        <span class="sec-count" data-count></span>
        <p class="sec-desc">${esc(desc)}</p>
      </header>
      ${extra}${empty}${body}
      <p class="empty none" hidden>조건에 맞는 것이 없다.</p>
    </section>`;
  }).join("");

  applyFilter();
}

function applyFilter() {
  const q = state.q.trim().toLowerCase();
  const words = q.split(/\s+/).filter(Boolean);
  let shown = 0;
  for (const sec of $$(".sec")) {
    const kind = sec.dataset.kind;
    const def = SECTIONS.find((s) => s.kind === kind);
    const kindOk = state.kind === "all" || state.kind === kind;
    let n = 0, all = 0;
    for (const el of $$("[data-id]", sec)) {
      const it = byId.get(el.dataset.id);
      all++;
      let ok = kindOk && words.every((w) => it._text.includes(w));
      if (ok && kind === "image" && state.group !== "all") ok = it.group === state.group;
      el.hidden = !ok;
      if (ok) {
        n++;
        if (kind === "doc") {   // 문서 묶음 안에서도 맞는 줄만 남긴다 (묶음 이름이 맞으면 모두)
          const lis = $$("li", el);
          const some = words.length && lis.some((li) => words.every((w) => li.dataset.text.includes(w)));
          for (const li of lis) li.hidden = some && !words.every((w) => li.dataset.text.includes(w));
        }
      }
    }
    // 전체에서 검색할 때는 맞는 것이 없는 구역을 접는다
    sec.hidden = !kindOk || (words.length > 0 && n === 0 && state.kind === "all");
    $(".none", sec).hidden = !(all > 0 && n === 0);
    $("[data-count]", sec).textContent = all ? (n === all ? `${all}${def.unit}` : `${n} / ${all}${def.unit}`) : "준비 중";
    if (!sec.hidden) shown += n;
  }
  const res = $("#result");
  if (words.length) {
    res.hidden = false;
    res.innerHTML = `<span>“${esc(state.q.trim())}” 에 맞는 것 ${shown}개</span> <button type="button" class="link" id="clear">검색 지우기</button>`;
  } else {
    res.hidden = true;
  }
  for (const b of $$("#kinds .chip")) b.setAttribute("aria-pressed", String(b.dataset.kind === state.kind));
  for (const b of $$("#groups .chip")) b.setAttribute("aria-pressed", String(b.dataset.group === state.group));
}

// ---------------------------------------------------------------- 자세히 보기

const dlg = $("#viewer");

function visibleIds() {
  return $$("#sections [data-id]").filter((el) => !el.hidden && !el.closest(".sec").hidden)
    .map((el) => el.dataset.id).filter((id) => byId.get(id).kind !== "doc");
}

function disposeViewer() {
  if (viewerHandle) { viewerHandle.dispose(); viewerHandle = null; }
}

function stageImage(it, m) {
  const cls = [it.flags?.alpha ? "checker" : "", it.flags?.pixel ? "pixel" : ""].join(" ").trim();
  // 작은 그림(픽셀 그림, 작은 GIF)은 보기 좋게 키운다
  const small = Math.max(m.w, m.h) <= 320;
  const scale = small ? Math.max(1, Math.floor(640 / Math.max(m.w, m.h))) : 1;
  const style = small ? `style="width:${m.w * scale}px"` : "";
  return `<figure class="d-fig">
      <img src="${esc(m.src)}" width="${m.w}" height="${m.h}" alt="${esc(m.caption || it.title)}" class="${cls}${small ? " pixel-up" : ""}" ${style}>
      ${m.caption ? `<figcaption>${esc(m.caption)}</figcaption>` : ""}
    </figure>`;
}

function renderStage(it, mediaIndex = 0, mode = null) {
  disposeViewer();
  const stage = $("#d-stage");
  const media = it.media.length ? it.media : [{ src: it.thumb, w: it.tw, h: it.th, caption: "" }];
  const canView = !!it.glb;
  mode = mode || (canView ? "3d" : "img");
  const tabs = canView ? `
    <div class="d-tabs" role="tablist">
      <button type="button" role="tab" data-mode="3d" aria-selected="${mode === "3d"}">3D 로 돌려 보기</button>
      <button type="button" role="tab" data-mode="img" aria-selected="${mode === "img"}">네 방향 그림</button>
    </div>` : "";
  const strip = media.length > 1 ? `<div class="d-strip">${media.map((m, i) => `
      <button type="button" data-i="${i}" aria-current="${i === mediaIndex}" aria-label="${esc(m.caption || "그림 " + (i + 1))}">
        <img src="${esc(m.thumb || m.src)}" alt="" loading="lazy"></button>`).join("")}</div>` : "";

  if (mode === "3d") {
    stage.innerHTML = `${tabs}<div class="d-3d" id="d-3d"><p class="d-wait">모델을 읽는 중…</p></div>
      <p class="d-hint">끌어서 돌리고, 휠이나 두 손가락으로 확대한다. 보이는 것은 내보낸 GLB 파일 그대로다.</p>`;
    const box = $("#d-3d");
    const forId = it.id;
    import("./viewer.js").then((v) => v.mountViewer(box, it.glb)).then((h) => {
      if (openId !== forId || !box.isConnected) { h.dispose(); return; }
      viewerHandle = h;
      $(".d-wait", box)?.remove();
    }).catch((err) => {
      console.warn("3D 보기를 열지 못했다:", err);
      if (openId === forId) renderStage(it, 0, "img");
      const hint = document.createElement("p");
      hint.className = "d-hint";
      hint.textContent = "이 기기에서는 3D 보기를 열 수 없어 그림으로 대신한다.";
      $("#d-stage").append(hint);
    });
  } else {
    stage.innerHTML = `${tabs}${stageImage(it, media[mediaIndex])}${strip}`;
  }
  for (const b of $$(".d-tabs button", stage)) b.addEventListener("click", () => renderStage(it, 0, b.dataset.mode));
  for (const b of $$(".d-strip button", stage)) b.addEventListener("click", () => renderStage(it, +b.dataset.i, "img"));
  stage.dataset.media = mediaIndex;
}

function renderSide(it) {
  const rows = (rs) => rs.map(([k, v]) => `<div><dt>${esc(k)}</dt><dd>${esc(v)}</dd></div>`).join("");
  $("#d-side").innerHTML = `
    <p class="eyebrow">${esc(KIND_NAME[it.kind])}${it.group ? " · " + esc(it.group) : ""}</p>
    <h2 id="d-title">${esc(it.title)}</h2>
    ${it.label ? `<p class="path">${esc(it.label)}</p>` : ""}
    <p class="tags">${badges(it)}${it.badge ? `<span class="tag">${esc(it.badge)}</span>` : ""}</p>
    ${it.status ? `<p class="status"><span class="dot"></span>${esc(it.status)}</p>` : ""}
    ${it.intro ? `<p>${esc(it.intro)}</p>` : ""}
    ${it.notice ? `<p class="note">${esc(it.notice)}</p>` : ""}
    ${it.approx_note ? `<p class="note">미리보기: ${esc(it.approx_note)}</p>` : ""}
    ${it.kind === "image" && catalog.notices?.image ? `<p class="note">${esc(catalog.notices.image)}</p>` : ""}
    ${it.detail.filter((d) => d.rows.length).map((d) => `<section><h3>${esc(d.heading)}</h3><dl>${rows(d.rows)}</dl></section>`).join("")}
    ${it.texts.map((t) => `<section><h3>${esc(t.heading)}</h3><p class="prompt">${esc(t.body)}</p></section>`).join("")}
    ${it.links.length ? `<section><h3>원본과 문서</h3><ul class="links">${it.links.map((l) =>
      `<li><a href="${esc(l.href)}" target="_blank" rel="noopener">${esc(l.label)}</a></li>`).join("")}</ul></section>` : ""}
  `;
}

function openItem(id, mediaIndex = 0, push = true) {
  const it = byId.get(id);
  if (!it || it.kind === "doc") return;
  openId = id;
  renderSide(it);
  renderStage(it, Math.min(mediaIndex, Math.max(0, it.media.length - 1)));
  if (!dlg.open) dlg.showModal();
  $(".d-shell").scrollTop = 0;
  $("#d-side").scrollTop = 0;
  const ids = visibleIds();
  const many = ids.length > 1 && ids.includes(id);
  $("#d-prev").hidden = $("#d-next").hidden = !many;
  if (push) history.replaceState(null, "", "#" + id);
}

function step(d) {
  const ids = visibleIds();
  const i = ids.indexOf(openId);
  if (i < 0 || ids.length < 2) return;
  openItem(ids[(i + d + ids.length) % ids.length]);
}

dlg.addEventListener("close", () => {
  if (dlg.open) return;   // 닫히자마자 다른 항목이 열린 경우
  disposeViewer();
  openId = null;
  $("#d-stage").innerHTML = "";
  history.replaceState(null, "", location.pathname + location.search);
});
dlg.addEventListener("click", (e) => { if (e.target === dlg) dlg.close(); });
$("#d-close").addEventListener("click", () => dlg.close());
$("#d-prev").addEventListener("click", () => step(-1));
$("#d-next").addEventListener("click", () => step(1));
dlg.addEventListener("keydown", (e) => {
  if (e.target.closest("input, textarea")) return;
  if (e.key === "ArrowLeft") step(-1);
  if (e.key === "ArrowRight") step(1);
});

// ---------------------------------------------------------------- 이벤트

document.addEventListener("click", (e) => {
  const open = e.target.closest("[data-open]");
  if (open) { openItem(open.dataset.open, +(open.dataset.media || 0)); return; }
  const kind = e.target.closest("#kinds [data-kind]");
  if (kind) { state.kind = kind.dataset.kind; applyFilter(); return; }
  const group = e.target.closest("#groups [data-group]");
  if (group) { state.group = group.dataset.group; applyFilter(); return; }
  if (e.target.closest("#clear")) { state.q = ""; $("#q").value = ""; applyFilter(); $("#q").focus(); }
});

$("#q").addEventListener("input", (e) => { state.q = e.target.value; applyFilter(); });
document.addEventListener("keydown", (e) => {
  if (e.key === "/" && !dlg.open && !e.target.closest("input, textarea")) { e.preventDefault(); $("#q").focus(); }
});

// 애니메이션 카드는 올려 두는 동안만 움직인다
document.addEventListener("pointerover", (e) => {
  const img = e.target.closest?.(".card")?.querySelector("img[data-hover]");
  if (img && !img.dataset.still) { img.dataset.still = img.src; img.src = img.dataset.hover; }
});
document.addEventListener("pointerout", (e) => {
  const card = e.target.closest?.(".card");
  if (!card || card.contains(e.relatedTarget)) return;
  const img = card.querySelector("img[data-still]");
  if (img) { img.src = img.dataset.still; delete img.dataset.still; }
});

window.addEventListener("hashchange", () => {
  const id = decodeURIComponent(location.hash.slice(1));
  if (byId.has(id) && id !== openId) openItem(id, 0, false);
});

// ---------------------------------------------------------------- 시작

async function main() {
  try {
    const res = await fetch("data/catalog.json", { cache: "no-cache" });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    catalog = await res.json();
  } catch (err) {
    $("#sections").innerHTML = `<p class="loading">목록(data/catalog.json)을 읽지 못했다. 파일을 직접 열었다면 README 의 방법대로 작은 서버로 연다. (${esc(err.message)})</p>`;
    return;
  }
  for (const it of catalog.items) {
    it._text = [it.title, it.label, it.summary, it.search, KIND_NAME[it.kind], it.group, (it.tags || []).join(" ")]
      .filter(Boolean).join(" ").toLowerCase();
    byId.set(it.id, it);
  }
  render();
  const id = decodeURIComponent(location.hash.slice(1));
  if (byId.has(id)) openItem(id, 0, false);
}
main();
