import { DOG, FOX, Painter, TILE, ease, mix, pose, unit, yawOf } from "./animals.js";
import { estimate, sing } from "./song.js";
import { FACES, Stage, channels } from "./stage.js";

const $ = (query, from = document) => from.querySelector(query);
const $$ = (query, from = document) => [...from.querySelectorAll(query)];
const make = (html) => {
  const t = document.createElement("template");
  t.innerHTML = html.trim();
  return t.content.firstChild;
};
const calm = matchMedia("(prefers-reduced-motion: reduce)");
const root = document.documentElement;

let painter;
try {
  painter = new Painter();
} catch {
  root.classList.remove("live");
}
if (painter) start();

// MARK: The clock

/** Whatever is on the screen gets a frame. The rest costs nothing. */
const cast = new Set();
const watch = new IntersectionObserver(seen => {
  for (const { target, isIntersecting } of seen) {
    for (const one of cast) if (one.canvas === target) one.seen = isIntersecting;
  }
}, { rootMargin: "40px" });
let last = 0, lag = 0;
function tick(now) {
  requestAnimationFrame(tick);
  const dt = Math.min(0.1, (now - last) / 1000);
  last = now;
  lag += (dt - lag) * 0.04;
  for (const one of cast) if (one.seen) one.frame(dt);
}
function join(one) {
  cast.add(one);
  watch.observe(one.canvas);
}
const mouse = { x: -1e4, y: -1e4 };
addEventListener("pointermove", e => { if (e.pointerType === "mouse") { mouse.x = e.clientX; mouse.y = e.clientY; } }, { passive: true });
document.addEventListener("pointerleave", () => { mouse.x = -1e4; });

/** A stage that stands on some bar in the page. */
class Show {
  constructor(canvas, { bar, zoom, size = () => 22, tall = 112 }) {
    Object.assign(this, { canvas, bar, zoomOf: zoom, sizeOf: size, tall });
    this.t = 0;
    this.playing = !calm.matches;
    this.alpha = 1;
    join(this);
    new ResizeObserver(() => {
      if (this.song && this.bar().width !== this.wide) this.build();
    }).observe(canvas.parentElement);
  }
  /** Set up the song for the room there is now. */
  build() {
    const { left, width, top } = this.bar();
    this.wide = width;
    const zoom = this.zoomOf(width), side = Math.min(40, left / zoom);
    const old = this.stage?.fading ?? 0;
    this.stage = new Stage(this.canvas, painter, this.song, {
      width: width / zoom, zoom, side, height: this.tall, size: this.sizeOf(width), centered: this.song.centered,
    });
    this.stage.fading = old;
    Object.assign(this.canvas.style, {
      left: `${left - side * zoom}px`, width: `${width + 2 * side * zoom}px`, height: `${this.tall * zoom}px`,
      top: `${top - (this.tall - TILE.baseline) * zoom}px`,
    });
    this.drawn = false;
  }
  play(song, from = 0) {
    this.song = song;
    this.t = from;
    this.build();
  }
  frame(dt) {
    if (!painter.ready()) return;
    if (this.playing) this.t += dt;
    this.step?.(dt);
    if (!this.stage) return;
    if (!this.playing && this.drawn && !this.busy) return;
    const box = this.canvas.getBoundingClientRect(), { zoom, side } = this.stage;
    const pointer = {
      x: (mouse.x - box.left) / zoom - side, y: (box.bottom - mouse.y) / zoom - TILE.baseline,
    };
    this.stage.draw(this.t, {
      pointer: pointer.y < 130 ? pointer : null, ridge: this.ridge?.(), paused: this.paused ?? null, opacity: this.alpha,
    });
    this.drawn = true;
  }
}

async function start() {
  requestAnimationFrame(tick);
  const [songs] = await Promise.all([
    fetch("page/songs.json").then(r => r.json()),
    ...Object.values(FACES).flatMap(f => [f[1], f[4]]).map(f => f.split(",")[0]).filter(f => /^[a-z-]+$/.test(f) && f !== "ui-serif")
      .map(f => document.fonts.load(`22px ${f}`).catch(() => {})),
  ]);
  for (const song of songs) {
    song.rows = song.lines.map(([from, to, text]) => ({ exact: false, tokens: estimate(text, from, to) }));
  }
  hero(songs);
  portraits();
  ways(songs);
  board();
  bed();
}

// MARK: The Dock

const APPS = ["finder", "apps", "safari", "messages", "mail", "maps", "photos", "facetime", "calendar", "reminders", "notes", "music", "podcasts", "weather", "settings", "trash"];
/** The Dock of a Mac. */
function fill(dock, apps = APPS) {
  for (const app of apps) {
    if (app === "trash") dock.append(make("<hr>"));
    dock.append(make(`<img src="page/dock/${app}.webp" alt="" width="160" height="160" class="${app}">`));
  }
}
const minutes = t => `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, "0")}`;

function hero(songs) {
  const dock = $("#dock"), canvas = $("#hero"), player = $("#player"), queue = $(".queue", player), hold = $(".hold", player);
  fill(dock);
  let current = -1, next = null;
  const show = new Show(canvas, {
    bar: () => ({ left: dock.offsetLeft, width: dock.offsetWidth, top: dock.offsetTop }),
    zoom: w => w > 900 ? 1.25 : w > 480 ? 1.1 : 0.92,
    size: w => w > 480 ? 22 : 18, tall: 140,
  });

  const sleeves = songs.map((song, i) => {
    const one = make(`<button type="button" aria-pressed="false"><img src="page/covers/${song.id}.webp" alt="" width="480" height="480"></button>`);
    one.setAttribute("aria-label", one.title = `${song.title}, ${song.artist}`);
    one.addEventListener("click", () => { setPlaying(true); choose(i); });
    return one;
  });
  queue.append(...sleeves);
  const setPlaying = on => {
    show.playing = on;
    show.drawn = false;
    show.paused = null;
    show.busy = !on;
    hold.setAttribute("aria-label", on ? "Pause" : "Play");
    hold.innerHTML = `<svg viewBox="0 0 20 20" fill="currentColor" aria-hidden="true"><path d="${on ? "M4 2h4v16H4zM12 2h4v16h-4z" : "M5 2l13 8-13 8z"}"/></svg>`;
  };
  setPlaying(!calm.matches);
  hold.addEventListener("click", () => {
    setPlaying(!show.playing);
    if (!show.playing) show.paused = 0;
  });

  /** One song leaves before the next one comes in. */
  function choose(i) {
    next = i;
    const song = songs[i];
    root.style.setProperty("--a", song.paint[0]);
    root.style.setProperty("--b", song.paint[1]);
    $(".now img", player).src = `page/covers/${song.id}.webp`;
    $("strong", player).textContent = song.title;
    $("span", player).textContent = song.artist;
    $(".time b:last-child", player).textContent = minutes(song.length);
    for (const [k, one] of sleeves.entries()) one.setAttribute("aria-pressed", k === i);
  }
  const clock = $(".time b", player), bar = $(".time em", player);
  let shown = "";
  show.step = dt => {
    if (show.paused !== null && show.paused !== undefined) show.paused += dt;
    show.busy = show.paused !== null || zoomed > 0.01 || next !== null;
    if (next !== null) {
      show.alpha = Math.max(0, show.alpha - dt / 0.24);
      show.drawn = false;
      if (show.alpha === 0 || current < 0) {
        current = next;
        next = null;
        show.alpha = 1;
        // Without motion, show them in the middle of a line.
        show.play({ ...songs[current], enters: true }, show.playing ? 0 : mix(songs[current].lines[1][0], songs[current].lines[1][1], 0.62));
      }
      return;
    }
    const now = minutes(show.t);
    if (now !== shown) clock.textContent = shown = now;
    bar.style.scale = `${unit(show.t / songs[current].length).toFixed(4)} 1`;
    const over = show.t - show.stage.end;
    if (over > 2.6) show.alpha = 1 - unit((over - 2.6) / 0.45);
    if (over > 3.2) choose((current + 1) % songs.length);
  };

  // The icons grow under the pointer, like on a real Dock.
  const all = [...dock.children];
  let zoomed = 0, at = 0, rise = 0;
  dock.addEventListener("pointermove", e => { if (e.pointerType === "mouse") at = e.clientX; });
  show.ridge = () => {
    const { zoom } = show.stage, tile = all[0].offsetWidth, x = (at - dock.getBoundingClientRect().left) / zoom;
    if (rise < 0.1) return null;
    return point => rise * (1 - ease((Math.abs(x - point) / (tile / zoom) - 1.05) / 3.05));
  };
  const magnify = dt => {
    const over = dock.matches(":hover") && matchMedia("(hover: hover)").matches && !calm.matches;
    const was = zoomed;
    zoomed += ((over ? 1 : 0) - zoomed) * (1 - Math.exp(-dt * 16));
    if (zoomed < 0.002 && was < 0.002) return;
    const tile = all[0].offsetWidth, middle = at - dock.getBoundingClientRect().left, more = 0.62 * zoomed;
    const grown = all.map(one => {
      const far = Math.abs(one.offsetLeft + one.offsetWidth / 2 - middle) / tile;
      return one.tagName === "HR" ? 0 : more * (far < 2.8 ? Math.cos(far / 2.8 * Math.PI / 2) ** 2 : 0);
    });
    const total = grown.reduce((a, b) => a + b, 0) * tile;
    let sum = -total / 2;
    all.forEach((one, i) => {
      const own = grown[i] * tile;
      one.style.setProperty("--shift", (sum + own / 2).toFixed(2));
      one.style.setProperty("--zoom", (1 + grown[i]).toFixed(4));
      sum += own;
    });
    dock.style.setProperty("--spread", `${(total / 2).toFixed(2)}px`);
    rise = Math.max(0, tile * more - tile * 0.15) / (show.stage?.zoom ?? 1);
  };
  const step = show.step;
  show.step = dt => { magnify(dt); step(dt); };

  choose(0);
  list(songs, i => {
    setPlaying(true);
    choose(i);
    $("#top").scrollIntoView();
  });
}

/** All of them at once, in their own lettering. */
function list(songs, choose) {
  const place = $(".list");
  for (const [i, song] of songs.entries()) {
    const row = make(`<button type="button"><img src="page/covers/${song.id}.webp" alt="" width="480" height="480" loading="lazy"><span><b></b><i></i></span><canvas aria-hidden="true"></canvas></button>`);
    $("b", row).textContent = song.title;
    $("i", row).textContent = song.artist;
    row.addEventListener("click", () => choose(i));
    place.append(row);
    new Line($("canvas", row), song, row);
  }
}
class Line {
  constructor(canvas, song, row) {
    Object.assign(this, { canvas, song, row, part: 0.62 });
    join(this);
    new ResizeObserver(() => { this.drawn = false; }).observe(canvas);
  }
  frame(dt) {
    const over = this.row.matches(":hover, :focus-visible") && !calm.matches;
    if (over) this.part = this.part > 1.25 ? 0 : this.part + dt / 2.4;
    else if (this.part !== 0.62) this.part = this.part > 0.62 ? Math.max(0.62, this.part - dt) : Math.min(0.62, this.part + dt);
    else if (this.drawn) return;
    this.drawn = true;
    const { canvas, song } = this, dense = Math.min(3, devicePixelRatio || 1);
    this.pen ??= document.createElement("canvas");
    if (this.wide !== canvas.clientWidth) {
      this.wide = canvas.clientWidth;
      const text = song.line;
      this.stage = new Stage(this.pen, { lost: true, ready: () => true }, { face: song.face, paint: song.paint, rows: [{ exact: false, tokens: estimate(text, 0, 1) }] }, { width: 1200, zoom: 1.3, side: 0 });
    }
    this.stage.draw(Math.min(0.999, this.part));
    const s = this.stage.scale, line = this.stage.score.lines[0], zoom = Math.min(1.3, canvas.clientWidth / (line.width + 14));
    const w = canvas.clientWidth / zoom, h = canvas.clientHeight / zoom;
    canvas.width = Math.round(canvas.clientWidth * dense);
    canvas.height = Math.round(canvas.clientHeight * dense);
    const ctx = canvas.getContext("2d");
    ctx.imageSmoothingQuality = "high";
    // The middle of the small letters is in the middle of the row.
    ctx.drawImage(this.pen, (line.x - 6) * s, this.pen.height - (TILE.baseline + 46 + h / 2) * s, w * s, h * s, 0, 0, canvas.width, canvas.height);
  }
}

// MARK: The portraits

const MOVES = {
  [DOG]: [
    ["Write", { writing: 1, stride: 1 }], ["Hold a note", { writing: 1, stride: 0.2, stretch: 1 }],
    ["Erase it", { erase: 1, turn: 1, stride: 1 }], ["Say hello", { paw: 1, attention: 0.9, glance: 1 }],
    ["Doze off", { still: 1 }],
  ],
  [FOX]: [
    ["Paint", { writing: 1, stride: 1 }], ["Hold a note", { writing: 1, stride: 0.2, stretch: 1 }],
    ["Dust it off", { erase: 1, writing: 1, turn: 1, stride: 1 }], ["Say hello", { paw: 0.7, attention: 0.9, glance: 1 }],
    ["Doze off", { still: 1 }],
  ],
};
const REST = { writing: 0, stride: 0, stretch: 0, erase: 0, turn: 0, paw: 0, attention: 0, glance: 0, still: 0 };

class Portrait {
  constructor(canvas, who, { tall = 62, plush = true } = {}) {
    Object.assign(this, { canvas, who, tall, plush });
    this.now = { ...REST };
    this.aim = REST;
    this.clock = who === DOG ? 1.2 : 0.4;
    this.travel = 11;
    this.turned = null;
    this.trail = [];
    this.fine = 3;
    this.ctx = canvas.getContext("2d");
    join(this);
  }
  act(aim) { this.aim = { ...REST, ...aim }; this.turned = null; this.drawn = false; }
  frame(dt) {
    if (!painter.ready(this.plush)) return;
    if (calm.matches) { if (this.drawn) return; dt = 0; }
    this.drawn = true;
    const { now, who } = this, k = calm.matches ? 1 : 1 - Math.exp(-dt * 7);
    const hover = this.canvas.matches(":hover") && !now.still;
    for (const key in now) {
      let to = this.aim[key];
      if (key === "turn" && this.turned !== null) to = this.turned;
      if (key === "glance" && hover) to = Math.max(to, 0.8);
      if (key === "attention" && hover && !this.aim.writing) to = Math.max(to, 0.35);
      now[key] += (to - now[key]) * (key === "turn" && this.held ? 0.5 : k);
      if (Math.abs(to - now[key]) < 0.002) now[key] = to;
    }
    this.clock += dt;
    const pace = 62 * now.stride * dt;
    this.travel += pace;
    // Fewer pixels for a slower graphics chip.
    if (lag > 0.024 && this.fine > 1) { this.fine -= 0.5; lag = 0.016; }
    const box = this.canvas.clientWidth, dense = Math.min(this.fine, devicePixelRatio || 1);
    const scale = Math.min(12, box / TILE.width * dense), w = Math.round(TILE.width * scale), h = Math.round(this.tall * scale);
    if (this.canvas.width !== w || this.canvas.height !== h) [this.canvas.width, this.canvas.height] = [w, h];
    const { ctx } = this, style = getComputedStyle(root);
    const ends = ["--a", "--b"].map(name => rgb(style.getPropertyValue(name)));
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, w, h);

    const p = pose({ ...now, artist: who, clock: this.clock, travel: this.travel });
    p.squint = 0;
    this.paint(p, pace, scale, h, ends);
    const made = painter.draw(p, scale, ends[0].map(c => c / 255), this.plush);
    ctx.drawImage(made.from, made.x, made.y, made.w, made.h, 0, h - made.h, made.w, made.h);
  }
  /** What they draw stays behind as they walk on. */
  paint(p, pace, scale, h, ends) {
    const { ctx, trail } = this, way = Math.cos(yawOf(p)) >= 0 ? -1 : 1;
    for (const dot of trail) dot.x += way * pace;
    if (p.writing > 0.9 && p.erase < 0.05 && pace > 0) {
      const x = TILE.width / 2 + (p.artist === DOG ? 29 + 5 * p.stretch : -17 - 4 * p.stretch);
      const y = 40.4 + 1.5 * Math.sin(this.travel * 0.21) + 0.7 * Math.sin(this.travel * 0.47);
      if (!trail.length || Math.abs(trail.at(-1).x - x) > 0.7) trail.push({ x, y, press: 0.6 + 0.4 * Math.sin(this.travel * 0.33) + p.stretch });
    }
    while (trail.length && (trail[0].x < -6 || trail[0].x > TILE.width + 6 || trail.length > 260)) trail.shift();
    // The rubber eats the line where it touches it.
    if (p.erase > 0.6) {
      const at = TILE.width / 2 + (p.artist === DOG ? 29 : 17);
      while (trail.length && trail.at(-1).x > at - 1) trail.pop();
    }
    if (trail.length < 2) return;
    ctx.save();
    ctx.translate(0, h - TILE.baseline * scale);
    ctx.scale(scale, -scale);
    ctx.lineCap = ctx.lineJoin = "round";
    for (let i = 1; i < trail.length; i++) {
      const a = trail[i - 1], b = trail[i], u = unit(i / 120);
      ctx.strokeStyle = `rgb(${ends[1].map((c, j) => mix(c, ends[0][j], u) | 0).join()})`;
      ctx.lineWidth = 1.5 + 1.1 * b.press;
      ctx.beginPath();
      ctx.moveTo(a.x, a.y);
      ctx.lineTo(b.x, b.y);
      ctx.stroke();
    }
    ctx.restore();
  }
}
const pen = document.createElement("canvas").getContext("2d", { willReadFrequently: true });
const seen = new Map();
/** Any color that CSS knows, as three numbers. */
function rgb(text) {
  if (!seen.has(text)) {
    if (seen.size > 400) seen.clear();
    pen.fillStyle = text;
    pen.fillRect(0, 0, 1, 1);
    seen.set(text, [...pen.getImageData(0, 0, 1, 1).data.slice(0, 3)]);
  }
  return seen.get(text);
}

function portraits() {
  for (const figure of $$("figure[data-who]")) {
    const who = figure.dataset.who, canvas = $("canvas", figure), one = new Portrait(canvas, who), row = $(".moves", figure);
    MOVES[who].forEach(([name, aim], i) => {
      const button = make(`<button type="button" aria-pressed="${i === 0}">${name}</button>`);
      button.addEventListener("click", () => {
        for (const other of row.children) other.setAttribute("aria-pressed", other === button);
        one.act(aim);
      });
      row.append(button);
    });
    one.act(MOVES[who][0][1]);
    let from = null;
    canvas.addEventListener("pointerdown", e => {
      from = { x: e.clientX, turn: one.now.turn };
      one.held = true;
      canvas.setPointerCapture(e.pointerId);
    });
    canvas.addEventListener("pointermove", e => {
      if (from) one.turned = unit(from.turn - (e.clientX - from.x) / canvas.clientWidth * 1.7);
    });
    for (const end of ["pointerup", "pointercancel"]) {
      canvas.addEventListener(end, () => { from = null; one.held = false; });
    }
  }
}

// MARK: Any song

const WAYS = {
  fast: { song: "tonight", rest: 1.2 },
  held: {
    paint: ["#ffcf8f", "#ffa3ac"], face: "Valentine",
    rows: () => beats([["And", .5], ["the", .35], ["sea", 3.4], ["goes", .7], ["on", 4.2]], 1.1),
    from: 0.6, rest: 1.6,
  },
  // The first two lines, with a guitar in between.
  break: { song: "still", rest: 1.4, rows: song => [song.rows[0], later(song.rows[1], song.rows[0], 16)] },
  pause: { song: "kyoto", rest: 1.4, stops: 0.55, for: 3.7 },
};
function later(row, last, gap) {
  const by = last.tokens.at(-1).end + gap - row.tokens[0].start;
  return { ...row, tokens: row.tokens.map(t => ({ ...t, start: t.start + by, end: t.end + by })) };
}
/** A line with a length for every word. */
function beats(words, from) {
  let t = from;
  return [{
    exact: true,
    tokens: words.map(([text, long], i) => ({ text: text + (i + 1 < words.length ? " " : ""), start: t, end: t += long })),
  }];
}
const SMALL = ["finder", "apps", "safari", "messages", "mail", "maps", "photos", "calendar", "notes", "music", "podcasts", "settings"];
function ways(songs) {
  for (const article of $$("[data-way]")) {
    const way = { ...WAYS[article.dataset.way] }, view = $(".view", article), bar = $("i", view);
    const song = songs.find(s => s.id === way.song);
    if (song) {
      const [from, to] = song.lines[0], rows = way.rows?.(song) ?? song.rows;
      Object.assign(way, { paint: song.paint, face: song.face, rows: () => rows, from: from - 0.7, stops: way.stops && mix(from, to, way.stops) });
      const label = make(`<p class="song"><img src="page/covers/${song.id}.webp" alt="" width="480" height="480" loading="lazy"><b></b> <span></span></p>`);
      $("b", label).textContent = song.title;
      $("span", label).textContent = song.artist;
      view.append(label);
    }
    fill(bar, SMALL);
    view.style.setProperty("--a", way.paint[0]);
    const lay = () => {
      const inset = Math.round(view.clientWidth * 0.045);
      Object.assign(bar.style, { left: `${inset}px`, right: `${inset}px` });
      return { left: inset, width: view.clientWidth - 2 * inset, top: view.clientHeight - bar.offsetHeight - 6 };
    };
    const show = new Show($("canvas", view), { bar: lay, zoom: w => (w > 420 ? 1 : 0.84) * (way.song === "tonight" ? 1 : 0.88), size: w => w > 420 ? 22 : 18 });
    show.play({ rows: way.rows(), paint: way.paint, face: way.face }, calm.matches ? 2 : way.from);
    let stopped = false;
    show.step = dt => {
      if (calm.matches) return;
      if (way.stops && !stopped && show.t > way.stops) { stopped = true; show.playing = false; show.busy = true; show.paused = 0; }
      if (show.paused != null) {
        show.paused += dt;
        if (show.paused > way.for) { show.paused = null; show.playing = true; }
        return;
      }
      const over = show.t - show.stage.end - way.rest;
      show.alpha = Math.min(1 - unit(over / 0.3), unit((show.t - way.from) / 0.25));
      if (over > 0.4) { show.t = way.from; stopped = false; }
    };
  }
}

// MARK: Your own line

const PAINTS = [["#43d3ff", "#c29aff"], ["#ff976d", "#ffcd80"], ["#ffda61", "#ffa473"], ["#5be9ba", "#6bc9ff"], ["#c3a1ff", "#ff95c6"], ["#ff83ac", "#f9bd8d"]];
const PAINT_NAMES = ["Hydrangea", "Apricot", "Marigold", "Sea glass", "Wisteria", "Rosewater"];

function board() {
  const view = $(".board"), bar = $("i", view), words = $("#words"), pace = $("#pace");
  const song = { face: "Fable", paint: PAINTS[1], enters: true };
  const tint = () => view.style.setProperty("--a", song.paint[0]);
  fill(bar);
  tint();
  const show = new Show($("#board"), {
    bar: () => {
      const width = Math.min(1100, view.clientWidth - 32), left = Math.round((view.clientWidth - width) / 2);
      Object.assign(bar.style, { left: `${left}px`, width: `${width}px` });
      return { left, width, top: view.clientHeight - bar.offsetHeight - 6 };
    },
    zoom: w => w > 900 ? 1.55 : w > 600 ? 1.5 : w > 480 ? 1.2 : 0.95, size: w => w > 480 ? 22 : 18,
  });
  const again = (from = 0) => {
    const lines = words.value.split("\n").map(s => s.trim()).filter(Boolean);
    const each = 0.19 * 0.2 ** Number(pace.value);
    song.rows = sing(lines.length ? lines : ["…"], { from: 1.2, pace: each, breath: 0.05 });
    show.alpha = 1;
    show.play(song, calm.matches ? 1.2 + (song.rows[0].tokens.at(-1).end - 1.2) * 0.7 : from);
  };
  show.step = () => {
    if (calm.matches) return;
    const over = show.t - show.stage.end - 1.8;
    show.alpha = 1 - unit(over / 0.35);
    if (over > 0.6) again();
  };
  let typing;
  words.addEventListener("input", () => { clearTimeout(typing); typing = setTimeout(again, 420); });
  pace.addEventListener("input", () => again());

  choice($(".hands"), Object.keys(FACES).map(name => {
    const [weight, family] = FACES[name], button = make(`<button type="button">${name}</button>`);
    button.style.font = `${weight} 1.2rem ${family}`;
    return button;
  }), Object.keys(FACES).indexOf(song.face), i => { song.face = Object.keys(FACES)[i]; again(1); });
  choice($(".paints"), PAINTS.map(([one, two], i) =>
    make(`<button type="button" aria-label="${PAINT_NAMES[i]}" title="${PAINT_NAMES[i]}" style="--one:${one};--two:${two}"></button>`)),
    1, i => { song.paint = PAINTS[i]; tint(); again(1); });
  again();
}
/** Radio buttons, with arrow keys. */
function choice(row, buttons, first, pick) {
  const set = i => buttons.forEach((b, k) => { b.setAttribute("aria-checked", k === i); b.tabIndex = k === i ? 0 : -1; });
  buttons.forEach((button, i) => {
    button.setAttribute("role", "radio");
    button.addEventListener("click", () => { set(i); pick(i); });
    button.addEventListener("keydown", e => {
      const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key];
      if (!step) return;
      e.preventDefault();
      const to = (i + step + buttons.length) % buttons.length;
      buttons[to].focus();
      buttons[to].click();
    });
  });
  set(first);
  row.append(...buttons);
}

// MARK: Good night

/** They sleep at the end of the page. Reach for the button, and they wake up. */
function bed() {
  const canvas = $("#bed"), ctx = canvas.getContext("2d");
  const one = { canvas, wake: 0, clock: 0 }, link = $("#get [data-download]");
  let up = false;
  for (const [on, off] of [["pointerenter", "pointerleave"], ["focus", "blur"]]) {
    link.addEventListener(on, () => { up = true; one.drawn = false; });
    link.addEventListener(off, () => { up = false; one.drawn = false; });
  }
  one.frame = dt => {
    if (!painter.ready() || (calm.matches && one.drawn)) return;
    one.drawn = true;
    one.clock += calm.matches ? 0 : dt;
    one.wake += ((up ? 1 : 0) - one.wake) * (calm.matches ? 1 : 1 - Math.exp(-dt * 6));
    const scale = canvas.clientWidth / 208 * Math.min(3, devicePixelRatio || 1), w = Math.round(208 * scale), h = Math.round(52 * scale);
    if (canvas.width !== w) [canvas.width, canvas.height] = [w, h];
    ctx.clearRect(0, 0, w, h);
    const paint = channels(root.style.getPropertyValue("--a") || "#ff948c").map(c => c / 255);
    for (const [who, x] of [[FOX, 118], [DOG, 44]]) {
      const p = pose({
        artist: who, clock: one.clock, writing: 0, stride: 0, still: 1 - ease(one.wake), attention: one.wake * 0.8,
        glance: one.wake, paw: one.wake * (who === DOG ? 1 : 0.5),
      });
      const made = painter.draw(p, scale, paint);
      ctx.drawImage(made.from, made.x, made.y, made.w, made.h, (x - TILE.width / 2) * scale, h - made.h, made.w, made.h);
    }
  };
  join(one);
}
