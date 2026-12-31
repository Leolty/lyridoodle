// One Dock for the whole page. The part you're reading chooses the song on it.
import { Painter, TILE, ease, mix, unit } from "./animals.js";
import { estimate, sing } from "./song.js";
import { FACES, Stage } from "./stage.js";

const $ = (query, from = document) => from.querySelector(query);
const $$ = (query, from = document) => [...from.querySelectorAll(query)];
const make = html => {
  const t = document.createElement("template");
  t.innerHTML = html.trim();
  return t.content.firstChild;
};
const calm = matchMedia("(prefers-reduced-motion: reduce)");
const root = document.documentElement, floor = $(".floor"), dock = $("#dock"), canvas = $("#stage");

let painter = null;
try {
  painter = new Painter();
} catch {
  root.classList.remove("live");
}

const songs = await fetch("page/songs.json").then(r => r.json());
const byId = Object.fromEntries(songs.map(song => [song.id, song]));
for (const song of songs) song.rows = song.lines.map(([from, to, text]) => ({ exact: false, tokens: estimate(text, from, to) }));
const album = (song, tag = "div", soon = false) => {
  const one = make(`<${tag} class="album"><span class="sleeve"><img src="page/covers/${song.id}.webp" alt="" width="720" height="720"${soon ? "" : ` loading="lazy"`}></span><b></b><small></small></${tag}>`);
  $("b", one).textContent = song.title;
  $("small", one).textContent = song.artist;
  return one;
};
for (const scene of $$(".scene")) scene.append(album(byId[scene.dataset.song]));
breathe(songs[0]);
if (painter) {
  await Promise.all(Object.values(FACES).flatMap(f => [f[1], f[4]]).map(f => f.split(",")[0]).filter(f => /^[a-z-]+$/.test(f) && f !== "ui-serif")
    .map(f => document.fonts.load(`22px ${f}`).catch(() => {})));
  start();
}

/** The cover of the song fills the room. */
async function breathe(song) {
  breathe.last = song;
  const picture = new Image();
  picture.src = `page/air/${song.id}.webp`;
  await picture.decode().catch(() => {});
  if (breathe.last !== song) return;
  for (const air of $$(".air")) {
    if (air.lastChild?.dataset.id === song.id) continue;
    const next = make(`<div data-id="${song.id}" style="background-color:${song.air};background-image:url(${picture.src})"></div>`);
    air.append(next);
    if (air.children.length > 1) next.animate({ opacity: [0, 1] }, { duration: calm.matches ? 0 : 1100, easing: "ease" }).finished.then(() => {
      // The ones behind it are covered now.
      while (next.isConnected && air.firstChild !== next) air.firstChild.remove();
    }, () => {});
  }
  $("meta[name=theme-color]").content = song.air;
  root.style.background = song.air;
}

function start() {
  // MARK: What is on

  let on = null, next = null, stage = null, wide = 0, t = 0, age = null, alpha = 1, playing = !calm.matches, drawn = false;

  /** What the Dock plays: a song, its rows, and where it begins. */
  const part = (song, more = {}) => ({ song, key: song.id, rows: song.rows, title: song.title, from: 0, rest: 2.4, ...more });
  const later = (rows, by) => rows.map(row => ({ ...row, tokens: row.tokens.map(x => ({ ...x, start: x.start + by, end: x.end + by })) }));
  const straight = (song, more) => part(song, { key: `${song.id} straight`, title: null, from: song.lines[0][0] - 1.1, ...more });

  function play(what) {
    if ((next ?? on)?.key === what.key) return;
    next = what;
    hold(false);
    breathe(what.song);
  }
  const hold = still => {
    if (calm.matches) return;
    playing = !still;
    age = still ? 0 : null;
    $("#pause").textContent = still ? "Play it again" : "Pause the song";
    for (const one of shelf.children) one.classList.toggle("held", still);
    for (const icon of $$("svg path", shelf)) icon.setAttribute("d", still ? "M4 1l12 8-12 8z" : "M3 1h4v16H3zM11 1h4v16h-4z");
    drawn = false;
  };
  function build() {
    const left = dock.offsetLeft - dock.offsetWidth / 2, width = wide = dock.offsetWidth;
    const zoom = width > 900 ? 1.26 : width > 600 ? 1.1 : 0.92, side = Math.min(40, Math.max(4, left / zoom)), tall = 138;
    const before = stage?.fading ?? 0;
    stage = new Stage(canvas, painter, { ...on.song, title: on.title, rows: on.rows, enters: true }, {
      width: width / zoom, zoom, side, height: tall, size: width > 480 ? 22 : 18, alone: !!on.alone,
    });
    stage.fading = before;
    const top = floor.clientHeight - 8 - dock.offsetHeight;
    Object.assign(canvas.style, {
      left: `${left - side * zoom}px`, width: `${width + 2 * side * zoom}px`, height: `${tall * zoom}px`, top: `${top - (tall - TILE.baseline) * zoom}px`,
    });
    drawn = false;
  }

  // MARK: The clock

  const mouse = { x: -1e4, y: -1e4 };
  addEventListener("pointermove", e => { if (e.pointerType === "mouse") { mouse.x = e.clientX; mouse.y = e.clientY; } }, { passive: true });
  document.addEventListener("pointerleave", () => { mouse.x = -1e4; });
  let last = 0;
  requestAnimationFrame(tick);
  function tick(now) {
    requestAnimationFrame(tick);
    const dt = Math.min(0.1, (now - last) / 1000);
    last = now;
    if (!painter.ready()) return;
    const moved = magnify(dt);
    if (next) {
      alpha = on ? Math.max(0, alpha - dt / 0.22) : 0;
      if (alpha === 0) {
        on = next;
        next = null;
        alpha = 1;
        // Without motion, they are in the middle of the first line.
        t = calm.matches ? mix(...stretch(on.rows[0]), 0.62) : on.from;
        build();
      }
    }
    if (!on) return;
    if (playing && !next) t += dt;
    if (age !== null) age += dt;
    const over = t - stage.end - on.rest;
    if (over > 0 && playing && !next) {
      alpha = 1 - unit(over / 0.4);
      if (over > 0.7) return on.done ? on.done() : again();
    }
    if (!playing && drawn && age === null && !moved && !next) return;
    const box = canvas.getBoundingClientRect(), { zoom, side } = stage;
    const pointer = { x: (mouse.x - box.left) / zoom - side, y: (box.bottom - mouse.y) / zoom - TILE.baseline };
    stage.draw(t, { pointer: pointer.y < 130 ? pointer : null, ridge: ridge(), paused: age, opacity: alpha });
    drawn = true;
  }
  const stretch = row => [row.tokens[0].start, row.tokens.at(-1).end];
  const again = () => { t = on.from; alpha = 1; build(); };
  new ResizeObserver(() => { if (on && dock.offsetWidth !== wide) build(); }).observe(floor);

  // MARK: The Dock

  for (const app of ["finder", "apps", "safari", "messages", "mail", "maps", "photos", "facetime", "calendar", "reminders", "notes", "music", "podcasts", "weather", "settings", "trash"]) {
    if (app === "trash") dock.append(make("<hr>"));
    dock.append(make(`<img src="page/dock/${app}.webp" alt="" width="160" height="160">`));
  }
  // The icons grow under the pointer, and the animals climb over them.
  const icons = [...dock.children];
  let near = 0, at = 0, rise = 0;
  dock.addEventListener("pointermove", e => { if (e.pointerType === "mouse") at = e.clientX; });
  function magnify(dt) {
    const over = dock.matches(":hover") && matchMedia("(hover: hover)").matches && !calm.matches, was = near;
    near += ((over ? 1 : 0) - near) * (1 - Math.exp(-dt * 16));
    if (near < 0.002 && was < 0.002) return false;
    const tile = icons[0].offsetWidth, middle = at - dock.getBoundingClientRect().left, more = 0.62 * near;
    const grown = icons.map(one => {
      const far = Math.abs(one.offsetLeft + one.offsetWidth / 2 - middle) / tile;
      return one.tagName === "HR" ? 0 : more * (far < 2.8 ? Math.cos(far / 2.8 * Math.PI / 2) ** 2 : 0);
    });
    const total = grown.reduce((a, b) => a + b, 0) * tile;
    let sum = -total / 2;
    icons.forEach((one, i) => {
      const own = grown[i] * tile;
      one.style.setProperty("--shift", (sum + own / 2).toFixed(2));
      one.style.setProperty("--zoom", (1 + grown[i]).toFixed(4));
      sum += own;
    });
    dock.style.setProperty("--spread", `${(total / 2).toFixed(2)}px`);
    rise = Math.max(0, tile * more - tile * 0.15) / (stage?.zoom ?? 1);
    return true;
  }
  function ridge() {
    if (rise < 0.1) return null;
    const x = (at - dock.getBoundingClientRect().left) / stage.zoom, tile = icons[0].offsetWidth / stage.zoom;
    return point => rise * (1 - ease((Math.abs(x - point) / tile - 1.05) / 3.05));
  }

  // MARK: The ten songs

  const shelf = $(".shelf");
  let current = 0, gliding = 0;
  const albums = songs.map((song, i) => {
    const one = album(song, "button", i < 3);
    one.type = "button";
    one.setAttribute("aria-label", `${song.title}, ${song.artist}`);
    $(".sleeve", one).append(make(`<svg viewBox="0 0 18 18" aria-hidden="true"><path d="M3 1h4v16H3zM11 1h4v16h-4z"/></svg>`));
    one.addEventListener("click", () => {
      if (i === current && scene === hero && !next) hold(playing);
      else choose(i);
    });
    return one;
  });
  shelf.append(...albums);
  const inset = () => albums[0].offsetLeft;
  function choose(i, glide = true) {
    current = i;
    albums.forEach((one, k) => k === i ? one.setAttribute("aria-current", "true") : one.removeAttribute("aria-current"));
    if (glide) {
      gliding = performance.now();
      shelf.scrollTo({ left: albums[i].offsetLeft - inset(), behavior: calm.matches ? "auto" : "smooth" });
    }
    if (scene === hero) play(part(songs[i], { done: () => choose((current + 1) % songs.length) }));
  }
  // Swiping to a cover chooses it too.
  let settled;
  shelf.addEventListener("scroll", () => {
    clearTimeout(settled);
    settled = setTimeout(() => {
      if (performance.now() - gliding < 1200) return;
      const far = albums.map(one => Math.abs(one.offsetLeft - inset() - shelf.scrollLeft)), i = far.indexOf(Math.min(...far));
      if (i !== current) choose(i, false);
    }, 160);
  }, { passive: true });

  // MARK: The rest of the page

  const { still, venice, subway, island } = byId, doodless = $("#doodless"), line = $("#line");
  const parts = {
    // The last line, a rest that is long enough for a nap, and on it goes.
    venice: () => {
      const end = venice.rows.at(-1), rows = [end, ...later(venice.rows.slice(0, 3), stretch(end)[1] + 15 - venice.lines[0][0])];
      return straight(venice, { rows, from: stretch(end)[0] - 1.1 });
    },
    subway: () => straight(subway, { alone: doodless.checked, key: `subway ${doodless.checked}` }),
    island: () => {
      const text = line.value.trim();
      return text ? straight(island, { key: `line ${text}`, rows: sing([text], { from: 1.1, pace: 0.1 }), from: 0 }) : straight(island);
    },
  };
  $("#pause").addEventListener("click", () => {
    if (!next) hold(playing);
  });
  doodless.addEventListener("change", () => play(parts.subway()));
  let typing;
  line.addEventListener("input", () => { clearTimeout(typing); typing = setTimeout(() => play(parts.island()), 420); });

  const hero = $(".hero"), scenes = [hero, ...$$(".scene")];
  let scene = null;
  function read() {
    const middle = (innerHeight - floor.offsetHeight) * 0.62;
    const now = scenes.findLast(one => one.getBoundingClientRect().top < middle) ?? hero;
    if (now === scene) return;
    scene = now;
    if (now === hero) choose(current, false);
    else play((parts[now.dataset.song] ?? (() => straight(byId[now.dataset.song])))());
  }
  let resting;
  addEventListener("scroll", () => {
    // Someone who scrolls past a song doesn't hear it.
    clearTimeout(resting);
    resting = setTimeout(read, 90);
  }, { passive: true });
  read();
}
