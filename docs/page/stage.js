// One song on a Dock: the words, the paint and the two animals, on a canvas.
// Everything is measured in points, like in the app. See Stage and Lettering.
import { DOG, FOX, TILE, ease, mix, partner, puppet, unit } from "./animals.js";
import { heldOf, makeOpening, makePlan, makeScore, pause, restAt, solo, typeset } from "./song.js";

const { min, max, abs, sin, PI, ceil } = Math;

// MARK: Lettering

/** The twelve hands. `by` is for the name of the artist. */
export const FACES = {
  Novel: ["700", "Georgia, 'Gelasio', serif", 1.045, "italic 700", "Georgia, serif"],
  Poem: ["700", "Palatino, 'Palatino Linotype', 'Book Antiqua', serif", 1.04, "italic 700", "Palatino, 'Palatino Linotype', serif"],
  Verse: ["italic 700", "Palatino, 'Palatino Linotype', 'Book Antiqua', serif", 1.055, "700", "Palatino, 'Palatino Linotype', serif"],
  Column: ["600", "ui-serif, 'New York', Georgia, serif", 1.065, "italic 700", "Georgia, serif"],
  Essay: ["700", "Charter, 'Bitstream Charter', Cambria, serif", 1.06, "italic 700", "Charter, Cambria, serif"],
  Sonnet: ["600", "Baskerville, 'Libre Baskerville', serif", 1.15, "italic 600", "Baskerville, serif"],
  Butter: ["400", "butter, Georgia, serif", 1.09, "400", "butter-by, Georgia, serif"],
  Valentine: ["400", "valentine, Georgia, serif", 1.11, "400", "valentine-by, Georgia, serif"],
  Fable: ["400", "fable, Georgia, serif", 1.13, "italic 700", "Palatino, Georgia, serif"],
  Marquee: ["400", "marquee, Georgia, serif", 1.0, "400", "marquee-by, Georgia, serif"],
  Opera: ["400", "opera, Georgia, serif", 1.03, "600", "Baskerville, Georgia, serif"],
  Gothic: ["400", "gothic, Georgia, serif", 1.24, "italic 700", "Palatino, Georgia, serif"],
};
const PAPER = "#fffcf5", PAD = 7;
export const channels = hex => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16));
const css = (rgb, a = 1) => `rgba(${rgb.map(Math.round).join()},${a})`;
const between = (a, b, t) => a.map((x, i) => mix(x, b[i], t));

export function makeStyle({ face = "Novel", size = 22, paint = ["#43d3ff", "#43d3ff"] } = {}) {
  const [weight, family, scale, byWeight, byFamily] = FACES[face], ends = paint.map(channels);
  const font = points => `${weight} ${Math.round(points * scale * 2) / 2}px ${family}`;
  const pen = document.createElement("canvas").getContext("2d");
  pen.font = font(size);
  const known = new Map(), tall = pen.measureText("H"), small = pen.measureText("x");
  return {
    size, font: font(size), small: font(max(15, Math.round(size * 1.4) / 2)),
    by: `${byWeight} ${max(15, Math.round(size * 1.4) / 2)}px ${byFamily}`,
    ink: ends[0], end: ends[1], edge: between([23, 21, 40], ends[0], 0.074),
    weight: max(1.05, size * 0.048), tint: u => between(ends[0], ends[1], unit(u)),
    ascent: tall.fontBoundingBoxAscent ?? size, cap: tall.actualBoundingBoxAscent,
    x: small.actualBoundingBoxAscent,
    measure: text => {
      if (!known.has(text)) known.set(text, pen.measureText(text).width);
      return known.get(text);
    },
  };
}

const sheet = (w, h, scale) => {
  const canvas = document.createElement("canvas");
  canvas.width = max(1, ceil(w * scale));
  canvas.height = max(1, ceil(h * scale));
  const ctx = canvas.getContext("2d");
  ctx.scale(scale, scale);
  return ctx;
};

const grains = new Map();
/** The tooth of the paper under a pencil. */
function grain(scale) {
  if (grains.has(scale)) return grains.get(scale);
  const ctx = sheet(96, 40, scale);
  let seed = 831;
  const random = () => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return (seed >>> 16) / 65536;
  };
  ctx.lineWidth = 0.55;
  ctx.lineCap = "round";
  for (const color of ["rgba(0,0,0,.098)", "rgba(255,255,255,.26)"]) {
    ctx.strokeStyle = color;
    for (let i = 0; i < 565; i++) {
      const x = random() * 96, y = random() * 40, long = 0.65 + random() * 3.6;
      for (const dx of [0, -96]) {
        for (const dy of [0, -40]) {
          if (x + dx + long < 0 || y + dy + long < 0) continue;
          ctx.beginPath();
          ctx.moveTo(x + dx, y + dy);
          ctx.lineTo(x + dx + long * 0.75, y + dy + long);
          ctx.stroke();
        }
      }
    }
  }
  grains.set(scale, ctx.canvas);
  return ctx.canvas;
}

/** A line on paper, and the same line in paint. */
function letter(line, style, artist, scale, plain) {
  const wide = line.width + 2 * PAD, tall = ceil(style.ascent + 22), base = tall - 13;
  const paper = sheet(wide, tall, scale), paint = sheet(wide, tall, scale);
  outline(paper, style, scale, style.weight * 2);
  paper.font = paint.font = style.font;
  paper.strokeText(line.text, PAD, base);
  paper.shadowColor = "transparent";
  paper.fillStyle = PAPER;
  paper.fillText(line.text, PAD, base);

  paint.fillText(line.text, PAD, base);
  paint.globalCompositeOperation = "source-in";
  const tint = paint.createLinearGradient(PAD, 0, wide - PAD, 0);
  tint.addColorStop(0, css(style.ink));
  tint.addColorStop(1, css(style.end));
  paint.fillStyle = tint;
  paint.fillRect(0, 0, wide, tall);
  paint.globalCompositeOperation = "source-atop";
  const wash = paint.createLinearGradient(0, base + 3, 0, base - style.cap), brush = artist === FOX && !plain;
  [[0, `rgba(0,0,0,${brush ? .17 : .08})`], [.37, "rgba(255,255,255,0)"],
    [.84, `rgba(255,255,255,${brush ? .43 : .16})`], [1, "rgba(255,255,255,.08)"]]
    .forEach(([at, color]) => wash.addColorStop(at, color));
  paint.fillStyle = wash;
  paint.fillRect(0, 0, wide, tall);
  if (plain) return { paper: paper.canvas, paint: paint.canvas, wide, tall };
  if (brush) {
    paint.strokeStyle = "rgba(255,255,255,.23)";
    paint.lineWidth = 0.72;
    paint.beginPath();
    for (let x = 0; x < wide; x += 29) {
      paint.moveTo(x, base - style.x * 0.7);
      paint.quadraticCurveTo(x + 9, base - style.x * 0.92, x + 21, base - style.x * 0.78);
    }
    paint.stroke();
  } else {
    const tooth = grain(scale);
    for (let x = 0; x < wide; x += 96) paint.drawImage(tooth, x, 0, 96, 40);
  }
  return { paper: paper.canvas, paint: paint.canvas, wide, tall };
}
function outline(ctx, style, scale, width) {
  ctx.lineJoin = "round";
  ctx.lineWidth = width;
  ctx.strokeStyle = css(style.edge);
  ctx.shadowColor = "rgba(0,0,0,.57)";
  ctx.shadowBlur = 1.3 * scale;
  ctx.shadowOffsetY = 0.58 * scale;
}
/** Cut a long name short, at a word if possible. */
/** A guest who is in the credit already isn't named again. */
const headline = ({ title, artist = "" }) => title.replace(/\s*[([]?\b(?:feat\.?|featuring|ft\.?)\s+([^)\]]+)[)\]]?/i,
  (all, guest) => artist.toLowerCase().includes(guest.trim().toLowerCase()) ? "" : all) || title;
function fit(text, font, room, pen) {
  pen.font = font;
  const width = s => pen.measureText(s).width;
  text = typeset(text);
  if (width(text) <= room) return text;
  const words = text.split(" ");
  while (words.length > 2) {
    words.pop();
    const s = words.join(" ").replace(/[\s.,;:!?(&-]+$/, "") + "…";
    if (width(s) <= room) return s;
  }
  let s = words.join(" ");
  while (s.length > 1 && width(s + "…") > room) s = s.slice(0, -1);
  return s.trim() + "…";
}

// MARK: The stage

export class Stage {
  /**
   * @param canvas  Covers the Dock and everything above it.
   * @param song    { title, artist, rows, face, paint }. Without a title, the lines begin at once.
   * @param width   Of the Dock, in points.
   * @param side    Free space beside the Dock.
   */
  constructor(canvas, painter, song, { width, height = 112, side = 40, zoom = 1, size = 22, centered = false, alone = false, first = DOG }) {
    Object.assign(this, { alone, canvas, painter, song, width, height, side, zoom });
    this.scale = zoom * min(3, window.devicePixelRatio || 1);
    this.ctx = canvas.getContext("2d");
    const style = this.style = makeStyle({ ...song, size });
    canvas.width = Math.round((width + 2 * side) * this.scale);
    canvas.height = Math.round(height * this.scale);
    this.score = makeScore(width, song.rows, style.measure, { centered, alone, first });
    this.opening = null;
    if (song.title) {
      const room = width - 163;
      const name = fit(headline(song), style.font, room > 560 ? room * 0.66 : room, this.ctx);
      this.opening = makeOpening(name, { width, measure: style.measure, first: this.score.lines[0].start });
    }
    this.plan = makePlan(this.score, width, { opening: this.opening, arrival: song.enters ? 0 : null });
    this.end = this.score.lines.at(-1).end;
    this.letters = new Map();
    this.shine = sheet(1, 1, 1);
    this.fading = 0;
    this.last = 0;
  }

  lettering(key, line, artist) {
    let made = this.letters.get(key);
    if (!made) this.letters.set(key, made = letter(line, this.style, artist, this.scale, this.alone));
    return made;
  }

  /**
   * @param pointer  { x, y } in points from the left end of the Dock and its top edge, or null.
   * @param ridge    How far the icons rise at a place along the Dock.
   * @param paused   For how many seconds, or null.
   */
  draw(t, { pointer = null, ridge = null, paused = null, opacity = 1 } = {}) {
    const { ctx, scale, plan, score, opening, width } = this;
    this.ridge = ridge ?? (() => 0);
    this.follow(pointer);
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, this.canvas.width, this.canvas.height);
    // The origin is the left end of the Dock, at its top edge. Up is positive.
    this.home = [scale, 0, 0, -scale, this.side * scale, this.canvas.height - TILE.baseline * scale];
    ctx.setTransform(...this.home);

    if (this.alone) return this.speak(t, opacity, pointer);
    const singer = score.artist(score.lines[score.index(t)].pass);
    const poses = [plan.animal(singer, t), plan.animal(partner(singer), t)];
    poses.forEach((p, i) => {
      if (paused !== null) pause(p, paused, i === 0);
      p.ridge = ridge;
    });
    const floor = this.ridge(poses[0].center);
    this.after = [];
    ctx.globalAlpha = opacity;
    this.write(t, floor, opacity);
    this.dots(restAt(score, plan, opening, t), t, floor, opacity);
    if (this.fading > 0.005 && pointer) this.clear(pointer.x);
    // The paint on his nose and on her tail is the paint of the word.
    for (const p of poses.toReversed()) this.animal(p, opacity);
    ctx.setTransform(...this.home);
    for (const step of this.after) step();
    const dozing = poses.find(p => p.still > 0.3 && p.turn === 0 && p.air === 0);
    if (dozing) this.dream(dozing);
    ctx.globalAlpha = 1;
    this.poses = poses;
  }

  // Leave whatever is under the pointer readable, as on the Dock.
  follow(pointer) {
    const now = performance.now() / 1000, dt = min(0.1, now - this.last);
    this.last = now;
    const near = pointer && pointer.x >= -40 && pointer.x <= this.width + 40 && pointer.y > -60;
    const target = near ? 1 - ease((pointer.y - 70) / 52) : 0;
    this.fading += (target - this.fading) * (1 - Math.exp(-dt * 19));
    this.pointer = pointer;
  }
  clear(x) {
    const { ctx } = this, veil = ctx.createLinearGradient(x - 148, 0, x + 148, 0);
    const gone = `rgba(0,0,0,${0.94 * this.fading})`;
    veil.addColorStop(0, "rgba(0,0,0,0)");
    veil.addColorStop(0.314, gone);
    veil.addColorStop(0.686, gone);
    veil.addColorStop(1, "rgba(0,0,0,0)");
    ctx.globalCompositeOperation = "destination-out";
    ctx.fillStyle = veil;
    ctx.globalAlpha = 1;
    ctx.fillRect(x - 148, -10, 296, this.height + 10);
    ctx.globalCompositeOperation = "source-over";
  }
  away(x) {
    return this.pointer ? 1 - 0.94 * this.fading * (1 - ease((abs(this.pointer.x - x) - 55) / 93)) : 1;
  }

  /** Only the words, one line at a time. */
  speak(t, opacity, pointer) {
    const { score, opening, ctx, style, song } = this, i = score.index(t);
    this.poses = [];
    ctx.globalAlpha = 1;
    if (opening && t < opening.trip.leave + 0.35) {
      const alpha = ease((t - opening.began - 0.3) / 0.5) * (1 - ease((t - opening.trip.leave) / 0.35)) * opacity;
      ctx.font = style.by;
      const wide = song.artist ? ctx.measureText(song.artist).width + 14 : 0, { title } = opening;
      ctx.save();
      ctx.translate(this.width / 2 - (title.x + title.right + wide) / 2, 0);
      this.show("title", title, DOG, { fill: Infinity, alpha, until: Infinity, floor: 0, time: null });
      this.byline(alpha, title, 0);
      ctx.restore();
      return;
    }
    for (let k = max(0, i - 2); k <= min(score.lines.length - 1, i + 1); k++) {
      const line = score.lines[k], { enter, rise, leave } = solo(score, k), sung = t >= line.start;
      const come = ease((t - enter) / rise), go = ease((t - leave) / 0.26);
      if (come <= 0 || go >= 1) continue;
      this.show(k, line, DOG, {
        fill: !sung ? -Infinity : t < line.end ? score.cue(t).index === k ? score.cue(t).tip : Infinity : Infinity,
        alpha: come * (1 - go) * mix(0.7, 1, sung ? 1 : ease(1 - (line.start - t) / 0.32)) * opacity,
        until: Infinity, floor: 8 * go - 6 * (1 - come), time: sung && t < line.end ? t : null, clock: t,
      });
    }
    this.dots(restAt(score, this.plan, opening, t), t, 0, opacity, this.width / 2);
    if (this.fading > 0.005 && pointer) this.clear(pointer.x);
  }

  dots(rest, t, floor, opacity, middle = null) {
    if (!rest) return;
    const { ctx, style } = this, u = style.size / 22, done = (t - rest.since) / max(0.1, rest.until - rest.since - 0.5) * 3;
    ctx.save();
    ctx.globalAlpha = 0.92 * ease((t - rest.since) / 0.7) * ease((rest.until - t) / 0.4) * opacity;
    ctx.translate(middle === null ? rest.x : middle - 19 * u, floor + 40 + 5 * u);
    const alpha = ctx.globalAlpha;
    for (let i = 0; i < 3; i++) {
      const r = 2.9 * u * (1 + 0.05 * sin(t * 1.7 - i * 0.55)), x = (i * 15 + 4) * u;
      const dot = r => { ctx.beginPath(); ctx.arc(x, 0, r, 0, 2 * PI); };
      ctx.globalAlpha = alpha;
      dot(r + style.weight * 0.55);
      ctx.shadowColor = "rgba(0,0,0,.5)";
      ctx.shadowBlur = 1.3 * this.scale;
      ctx.shadowOffsetY = 0.6 * this.scale;
      ctx.fillStyle = css(style.edge);
      ctx.fill();
      ctx.shadowColor = "transparent";
      dot(r - style.weight * 0.55);
      ctx.fillStyle = PAPER;
      ctx.fill();
      ctx.globalAlpha = alpha * ease(done - i);
      ctx.fillStyle = css(style.tint(i / 2));
      ctx.fill();
    }
    ctx.restore();
  }

  write(t, floor, opacity) {
    const { opening, plan, score, style } = this;
    this.tint = style.ink;
    if (opening && t < opening.clear) {
      const { title, trip } = opening, tip = t < opening.wrote ? opening.tip(t) : Infinity;
      const edge = t >= trip.leave ? trip.edge(t, title.right) : Infinity;
      this.show("title", title, DOG, { fill: tip, alpha: opening.titleAlpha(t) * opacity, until: edge, floor, time: t });
      this.byline(opening.artistAlpha(t) * opacity, title, floor);
      if (t >= title.start && t < opening.wrote) {
        this.stroke(title, { tip, time: t, lift: 0, artist: DOG }, floor);
      } else if (t > trip.leave) this.crumbs(edge, title, opening.dog(t), t, floor);
      return;
    }
    const index = score.index(t);
    for (let i = max(0, index - 9); i <= min(score.lines.length - 1, index + 3); i++) {
      const line = score.lines[i], edge = plan.edge(i, t), alpha = plan.alpha(i, t);
      if (alpha <= 0 || edge <= line.x + 0.8) continue;
      const sung = t >= line.start, current = i === index && sung;
      const ready = sung ? 1 : ease(1 - (line.start - t) / 0.32);
      this.show(i, line, score.artist(line.pass), {
        fill: current ? score.cue(t).tip : sung ? Infinity : -Infinity, until: edge,
        alpha: alpha * mix(0.7, 1, ready) * opacity, time: current ? t : null, clock: t,
        floor: floor + plan.raised(i, t) * (style.size * 1.3 + 5),
      });
      if (edge < line.right) {
        const p = plan.animal(score.artist(plan.lines[i].turn), t);
        if (p.air === 0) this.crumbs(edge, line, p, t, floor);
      }
    }
    const line = score.lines[index];
    if (t >= line.start && t < line.end) this.stroke(line, score.cue(t), floor);
  }

  /** Two still pictures, and an edge that travels between them. */
  show(key, line, artist, o) {
    if (o.alpha <= 0) return;
    const held = (line.held ??= heldOf(line)).filter(h => o.clock !== undefined && h.rise(o.clock) > 0.001);
    if (!held.length) return this.piece(key, line, artist, o);
    // Cut the line around a held word, so that it can rise with the voice.
    const { ctx } = this, put = (from, to, up) => {
      ctx.save();
      ctx.beginPath();
      ctx.rect(from, -20, to - from, 200);
      ctx.clip();
      this.piece(key, line, artist, { ...o, floor: o.floor + up });
      ctx.restore();
    };
    let from = line.x - PAD;
    for (const h of held) {
      const before = line.words.findLast(w => w.right < h.left - 0.4), after = line.words.find(w => w.left > h.right + 0.4);
      const a = before ? (before.right + h.left) / 2 : line.x - PAD, b = after ? (h.right + after.left) / 2 : line.right + PAD;
      if (a > from) put(from, a, 0);
      put(a, b, h.rise(o.clock) * 1.7 * this.style.size / 22);
      from = b;
    }
    if (from < line.right + PAD) put(from, line.right + PAD, 0);
  }
  piece(key, line, artist, { fill, alpha, until, floor, time }) {
    const { ctx, scale, style } = this, made = this.lettering(key, line, artist);
    const { wide, tall } = made, seen = max(0, min(wide, until - line.x + PAD));
    if (seen <= 0) return;
    const left = line.x - PAD, bottom = floor + 27;
    const put = (picture, from, to) => {
      const w = min(seen, to) - from;
      if (w <= 0) return;
      ctx.save();
      ctx.translate(left, bottom + tall);
      ctx.scale(1, -1);
      ctx.drawImage(picture, from * scale, 0, w * scale, picture.height, from, 0, w, picture.height / scale);
      ctx.restore();
    };
    ctx.save();
    ctx.globalAlpha = alpha;
    put(made.paper, 0, wide);
    if (fill > line.x) {
      if (fill >= (line.words.at(-1)?.right ?? line.right)) put(made.paint, 0, wide);
      else {
        // A held space must never leave a half-painted letter hanging.
        const done = time === null ? null : line.words.findLast(w => w.end <= time);
        if (done) {
          ctx.globalAlpha = alpha * ease((time - done.end) / 0.055);
          put(made.paint, 0, min(done.right, fill) - line.x + PAD);
          ctx.globalAlpha = alpha;
        }
        const front = fill - line.x + PAD;
        if (this.alone) return void (this.soft(made, front, put), ctx.restore());
        ctx.save();
        ctx.translate(left + front, bottom);
        ctx.beginPath();
        this.advance(front, tall, artist);
        ctx.clip();
        ctx.translate(-left - front, -bottom);
        put(made.paint, 0, front + 1);
        const travel = time === null ? style.size : fill - this.before(line, key, time);
        if (travel > 0.05) {
          const long = min(2 * style.size, 10 + travel);
          this.glint(made, front - long, long, ease(travel / 3), artist, put);
        }
        ctx.restore();
      }
    }
    ctx.restore();
  }
  /** Without a pencil, the color arrives with a soft edge. */
  soft(made, front, put) {
    const { scale } = this, pen = this.shine, long = this.style.size * 0.7, to = front + long / 2 * ease((front - PAD) / this.style.size);
    pen.canvas.width = made.paint.width;
    pen.canvas.height = made.paint.height;
    pen.setTransform(1, 0, 0, 1, 0, 0);
    pen.drawImage(made.paint, 0, 0);
    pen.globalCompositeOperation = "destination-in";
    const veil = pen.createLinearGradient((to - long) * scale, 0, to * scale, 0);
    veil.addColorStop(0, "#000");
    veil.addColorStop(1, "transparent");
    pen.fillStyle = veil;
    pen.fillRect(0, 0, made.paint.width, made.paint.height);
    put(pen.canvas, 0, min(made.wide, to));
  }
  before(line, key, t) {
    if (key === "title") return this.opening.tip(max(line.start, t - 0.28));
    return t - 0.28 < line.start ? line.x : this.score.cue(t - 0.28).tip;
  }
  /** Light on the wet paint never leaves the letter. */
  glint(made, from, long, strength, artist, put) {
    const { scale } = this, pen = this.shine, w = ceil(long * scale), h = made.paint.height;
    if (pen.canvas.width < made.paint.width || pen.canvas.height < h) {
      pen.canvas.width = max(pen.canvas.width, made.paint.width);
      pen.canvas.height = max(pen.canvas.height, h);
    }
    const x = from * scale;
    pen.setTransform(1, 0, 0, 1, 0, 0);
    pen.globalCompositeOperation = "source-over";
    pen.clearRect(x - 2, 0, w + 4, h);
    pen.drawImage(made.paint, x, 0, w, h, x, 0, w, h);
    pen.globalCompositeOperation = "source-in";
    const light = pen.createLinearGradient(x, 0, x + w, 0);
    [[0, 0], [.52, .10], [.83, artist === FOX ? .62 : .38], [1, .05]]
      .forEach(([at, a]) => light.addColorStop(at, `rgba(255,255,255,${a * strength})`));
    pen.fillStyle = light;
    pen.fillRect(x, 0, w, h);
    put(pen.canvas, max(0, from), from + long);
  }
  /** The outline of what is painted already. The front is at x = 0. */
  advance(full, tall, artist) {
    const { ctx } = this, u = this.style.size / 22, at = (x, y) => [x * u, 13 + y * u];
    ctx.moveTo(-full, 0);
    ctx.lineTo(...at(-6, -13 / u));
    ctx.quadraticCurveTo(...at(-2, -5), ...at(0, 0));
    if (artist === FOX) {
      ctx.bezierCurveTo(...at(-0.15, 7), ...at(-3, 5), ...at(-2.3, 10));
      ctx.bezierCurveTo(...at(-1, 15), ...at(-9, 16), ...at(-10, 26));
    } else {
      for (let i = 1; i <= 16; i++) {
        const y = i * 1.48;
        ctx.lineTo(...at(-0.31 * y - [2, 3.8, 2.4, 4.4, 3.1][i % 5], y - 0.55));
        ctx.lineTo(...at(-0.27 * y, y));
      }
    }
    ctx.lineTo(-13, tall);
    ctx.lineTo(-full, tall);
    ctx.closePath();
  }

  byline(alpha, title, floor) {
    const { ctx, style, song } = this, room = this.width - title.right - 44;
    if (alpha <= 0 || room < 60 || !song.artist) return;
    this.by ??= (() => {
      const text = fit(song.artist, style.by, room, ctx);
      const wide = ctx.measureText(text).width + 16, pen = sheet(wide, 40, this.scale);
      outline(pen, style, this.scale, 1.9);
      pen.font = style.by;
      pen.strokeText(text, 8, 28);
      pen.shadowColor = "transparent";
      pen.fillStyle = PAPER;
      pen.fillText(text, 8, 28);
      return { canvas: pen.canvas, wide };
    })();
    ctx.save();
    ctx.globalAlpha = alpha;
    ctx.translate(title.right + 6, floor + 40 + 28);
    ctx.scale(1, -1);
    ctx.drawImage(this.by.canvas, 0, 0, this.by.canvas.width / this.scale, 40);
    ctx.restore();
  }

  animal(p, opacity) {
    if (p.opacity < 0.01 || p.air < -48 || this.painter.lost) return;
    const { ctx } = this, floor = this.ridge(p.center), scale = this.scale;
    ctx.save();
    if (p.air !== 0) {
      // Behind the edge of the Dock.
      ctx.beginPath();
      ctx.rect(-this.side, floor - 1, this.width + 2 * this.side, 260);
      ctx.clip();
    }
    const made = this.painter.draw(p, scale, this.tint.map(c => c / 255));
    ctx.globalAlpha = p.opacity * opacity;
    ctx.translate(p.center, floor + p.air);
    ctx.scale(p.size, -p.size);
    // Keep to whole pixels when nothing is scaled, so the fur stays crisp.
    ctx.drawImage(made.from, made.x, made.y, made.w, made.h,
      -TILE.width / 2, TILE.baseline - TILE.height, made.w / scale, made.h / scale);
    ctx.restore();
  }

  /** The wet stroke under the tool. It grows on a held note. */
  stroke(line, cue, floor) {
    const { style } = this, u = style.size / 22, { tip: x, time, lift: hold } = cue;
    const brush = cue.artist === FOX;
    this.tint = style.tint((x - line.x) / max(1, line.width));
    const word = line.words.find(w => w.start <= time && w.end > time);
    if (!word) return;
    const phase = unit((time - word.start) / (word.end - word.start));
    const long = min(max(0, x - word.left) / u, brush ? 36 + 35 * hold : 31 + 19 * hold)
      * (1 - ease((phase - 0.78) / 0.22));
    if (long < 0.8) return;
    const tint = this.tint, press = ease(long / 9) * (0.72 + 0.28 * sin(PI * phase));
    const at = (t, h) => [-long * t, h * press];
    this.after.push(() => {
      const { ctx } = this;
      ctx.save();
      ctx.globalAlpha *= this.away(x);
      ctx.translate(x, floor + 40);
      ctx.scale(u, u);
      ctx.fillStyle = css(tint);
      ctx.shadowColor = "rgba(25,20,44,.68)";
      ctx.shadowBlur = 1.5 * this.scale;
      ctx.shadowOffsetY = 0.65 * this.scale;
      ctx.beginPath();
      const oval = (x, y, w, h) => {
        if (w <= 0 || h <= 0) return;
        ctx.moveTo(x + w, y + h / 2);
        ctx.ellipse(x + w / 2, y + h / 2, w / 2, h / 2, 0, 0, 2 * PI);
      };
      const bow = brush ? 1.4 * hold + 0.35 * sin(phase * PI * 2) : 0.56 * sin(time * 8);
      if (brush) {
        ctx.moveTo(...at(1, -2.15));
        ctx.bezierCurveTo(...at(0.71, -3.5 - bow), ...at(0.27, -3.6 - bow), ...at(0, 0.9));
        ctx.bezierCurveTo(...at(0.12, -8.7 - bow), ...at(0.67, -6.7 - bow), ...at(1, -2.15));
        ctx.moveTo(...at(0.88, -4.5));
        ctx.quadraticCurveTo(...at(0.30, -10.8 - bow), ...at(0.09, -1.65));
        ctx.quadraticCurveTo(...at(0.31, -9 - bow), ...at(0.88, -4.5));
        oval(-2.35 * press, -2.5 * press, 4.12 * press, 4.32 * press);
        const bead = unit((long - 14) / 25) * sin(PI * phase);
        oval(-long * 0.88, -6.4 - bow, 2.7 * bead, 1.9 * bead);
      } else {
        ctx.moveTo(...at(1, -2.5));
        ctx.quadraticCurveTo(...at(0.41, bow - 2.7), 0.9, 0.62);
        ctx.quadraticCurveTo(...at(0.25, bow - 6.4), ...at(1, -2.5));
        ctx.moveTo(...at(0.97, -4.6));
        for (const p of [[0.13, -2.2], [0.79, -5.2], [0.94, -5.0]]) ctx.lineTo(...at(...p));
        ctx.closePath();
        oval(-1.48 * press, -1.8 * press, 2.5 * press, 2.9 * press);
        for (let i = 0; i < 4; i++) {
          const f = (phase * 3 + i * 0.25) % 1, r = press * (1 - f) * 1.05;
          oval(-min(long, 3 + i * 2 + f * 5), -2.8 - f * 4, r * 1.6, r);
        }
      }
      ctx.fill();
      ctx.shadowColor = "transparent";
      ctx.fillStyle = "rgba(255,255,255,.79)";
      ctx.beginPath();
      if (brush) {
        ctx.moveTo(...at(0.65, -3.74 - 0.68 * bow));
        ctx.quadraticCurveTo(...at(0.28, -3.99 - bow), ...at(0.085, -1.22));
        ctx.quadraticCurveTo(...at(0.33, -5.8 - bow), ...at(0.65, -3.74 - 0.68 * bow));
      }
      oval(-1.48 * press, 0, 1.55 * press, 0.88 * press);
      if (hold > 0.42) {
        const r = (hold - 0.42) * 3.1, y = 1.88 + hold;
        [[0, 1.45], [.21, .21], [1, 0], [.21, -.21], [0, -1.45], [-.21, -.21], [-1, 0], [-.21, .21]]
          .forEach(([dx, dy], i) => ctx[i ? "lineTo" : "moveTo"](3.35 + dx * r, y + dy * r));
        ctx.closePath();
      }
      ctx.fill();
      ctx.restore();
    });
  }

  /** Bits of pink rubber, or flecks of wet color. */
  crumbs(edge, line, p, t, floor) {
    if (edge >= line.right || p.erase <= 0.05) return;
    const tint = p.artist === DOG ? [255, 136, 145] : this.style.tint((edge - line.x) / max(1, line.width));
    this.after.push(() => {
      const { ctx } = this;
      ctx.save();
      ctx.globalAlpha *= p.erase;
      ctx.fillStyle = css(tint);
      ctx.beginPath();
      for (let i = 0; i < 5; i++) {
        const u = (t * 2.3 + i * 0.2) % 1, r = (1 - u) * (i % 2 ? 0.92 : 1.24);
        const x = edge + u * (12 + i * 2), y = floor + 40 + sin(PI * u) * i - 10 * u * u;
        ctx.moveTo(x + r, y);
        ctx.arc(x, y, r, 0, 2 * PI);
      }
      ctx.fill();
      ctx.restore();
    });
  }

  /** One paint bubble, tethered to a sleeping nose. */
  dream(p) {
    const { ctx } = this, phase = (p.clock / 2.36) % 1;
    const r = (1.15 + 3.15 * ease(phase / 0.79) * (1 - ease((phase - 0.9) / 0.1))) * p.still;
    const [front, up] = puppet(p).nose;
    ctx.save();
    ctx.globalAlpha *= ease((p.still - 0.32) / 0.61);
    ctx.translate(p.center + front + r * 0.82 + 1.3, this.ridge(p.center) + up + r * 0.72 + 1.6);
    ctx.beginPath();
    ctx.arc(0, 0, r, 0, 2 * PI);
    ctx.fillStyle = css(this.style.ink, 0.46);
    ctx.fill();
    ctx.lineWidth = 0.74;
    ctx.strokeStyle = "rgba(255,255,255,.84)";
    ctx.stroke();
    ctx.beginPath();
    ctx.ellipse(-r * 0.375, r * 0.37, r * 0.205, r * 0.2, 0, 0, 2 * PI);
    ctx.fillStyle = "#fff";
    ctx.fill();
    ctx.restore();
  }
}
