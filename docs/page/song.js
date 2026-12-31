// The whole performance, worked out before the first note. The same rules as in
// the app: see Score, Plan, Trip, Opening and Acting. All of it is a function of
// the time in the song.
import { DOG, FOX, ease, mix, nib, partner, pose, rubber, swell, unit, writer } from "./animals.js";

const { min, max, abs, sin, PI, ceil, floor } = Math;
export const INTERVAL = 9, INSET = 105, MARGIN = 58;

// MARK: Timing

/** Spread a line over its words. */
export function estimate(text, from, to) {
  const pieces = text.match(/[\u3040-\u9fff\uac00-\ud7af]\s*|[^\s\u3040-\u9fff\uac00-\ud7af]+\s*/g) ?? [];
  const weights = pieces.map(p => Math.sqrt([...p.trim()].length + 1));
  const total = weights.reduce((a, b) => a + b, 0);
  let t = from;
  return pieces.map((piece, i) => {
    const start = t;
    t += (to - from) * weights[i] / total;
    return { text: piece, start, end: t };
  });
}
// MARK: The score

function tipOf(line, t) {
  const words = line.words, i = words.findIndex(w => t < w.end);
  if (i < 0) return line.right;
  const w = words[i];
  if (i > 0 && t < w.start) {
    const before = words[i - 1], crossing = min(0.28, w.start - before.end);
    return mix(before.right, w.left, ease(1 - (w.start - t) / crossing));
  }
  const u = unit((t - w.start) / (w.end - w.start));
  if (line.exact) return mix(w.left, w.right, 0.68 * u + 0.32 * ease(u));
  const speed = b => b ? (b.right - b.left) / max(0.001, b.end - b.start) : 0;
  const v = speed(w), join = other => other * v > 0 ? 2 * v * other / (v + other) : 0;
  const a = join(speed(words[i - 1])), b = join(speed(words[i + 1]));
  return mix(w.left, w.right, ease(u)) + (w.end - w.start) * u * (1 - u) * ((1 - u) * a - u * b);
}
function breathOf(line, t) {
  if (!line.exact) return 0;
  const next = line.words.findIndex(w => t < w.end);
  if (next < 1) return 0;
  return ease((t - line.words[next - 1].end - 0.07) / 0.26)
    * ease((line.words[next].start - t - 0.22) / 0.35);
}

const startOf = row => row.tokens[0].start, endOf = row => row.tokens.at(-1).end;
const textOf = row => row.tokens.map(t => t.text).join("").trimEnd();

/** Only a line longer than the whole Dock is split, and at a natural place. */
function split(rows, room, measure) {
  const sections = [];
  for (const [index, row] of rows.entries()) {
    if (!row.tokens.length) continue;
    const next = rows[index + 1]?.tokens[0]?.start ?? Infinity, first = sections.length;
    if (measure(textOf(row)) <= room) { sections.push(row); continue; }
    const tokens = [];
    for (const word of row.tokens) {
      if (measure(word.text) <= room) { tokens.push(word); continue; }
      const letters = [...word.text], span = (word.end - word.start) / letters.length;
      letters.forEach((text, i) =>
        tokens.push({ text, start: word.start + span * i, end: word.start + span * (i + 1) }));
    }
    let i = 0;
    while (i < tokens.length) {
      let j = i + 1, phrase = tokens[i].text, clause;
      while (j < tokens.length) {
        if (/[,;:!?，。！？、]$/.test(phrase.trim())) clause = j;
        if (measure((phrase + tokens[j].text).trim()) > room) break;
        phrase += tokens[j++].text;
      }
      if (j < tokens.length) {
        const ends = k => /\s$/.test(tokens[k - 1].text);
        const last = to => { for (let k = to; k > i; k--) if (ends(k)) return k; };
        const boundary = last(j);
        if (clause > i + 1) j = clause;
        else if (boundary) {
          j = boundary;
          if (j === tokens.length - 1 && j > i + 2) j = last(j - 1) ?? j;
        }
      }
      if (j < tokens.length && tokens[j].start >= min(next, endOf(row)) - 0.15) {
        while (j > i + 1 && measure(tokens.slice(j - 1).map(t => t.text).join("").trim()) <= room) {
          if (tokens[--j].start < min(next, endOf(row)) - 0.15) break;
        }
      }
      sections.push({ exact: row.exact, tokens: tokens.slice(i, j) });
      i = j;
    }
    if (sections.length > first + 1 && startOf(sections.at(-1)) >= next && next > startOf(row)) {
      let from = sections.length - 1;
      while (from > first && startOf(sections[from]) >= next) from--;
      const anchor = startOf(sections[from]), ratio = (next - anchor) / max(0.001, endOf(row) - anchor);
      for (let k = from; k < sections.length; k++) {
        sections[k].tokens = sections[k].tokens.map(t => ({ ...t, start: anchor + (t.start - anchor) * ratio, end: anchor + (t.end - anchor) * ratio }));
      }
    }
  }
  return sections;
}

/** Lyrics are typed with straight apostrophes. In large letters they look like a mistake. */
export const typeset = text => text.replaceAll("'", "’");

/** The whole song, laid out along the Dock. `measure` gives the width of a text. */
export function makeScore(width, rows, measure, { centered = false, alone = false, first = DOG } = {}) {
  centered ||= alone;
  const limit = width - MARGIN;
  const sections = split(rows.map(row => ({ ...row, tokens: row.tokens.map(t => ({ ...t, text: typeset(t.text) })) })), alone ? width - 2 * MARGIN : limit - INSET, measure);
  const widths = sections.map(row => ceil(measure(textOf(row))));
  const home = centered ? max(alone ? MARGIN : INSET, floor((width - max(0, ...widths)) / 2)) : INSET;
  const lines = [];
  let pass = 0, x = home;
  sections.forEach((row, i) => {
    const w = widths[i], text = textOf(row), after = sections[i + 1], start = startOf(row);
    const rested = i > 0 && start - endOf(sections[i - 1]) >= INTERVAL;
    if (x > home && (centered || rested || x + w > limit)) { pass++; x = home; }
    if (alone) x = floor((width - w) / 2);
    const over = endOf(row), next = after ? startOf(after) : over;
    const gutter = row.exact ? mix(13, 32, ease((next - over) / 0.18)) : 32;
    const linked = !centered && after && next - over < INTERVAL
      && x + w + gutter + widths[i + 1] <= limit;
    if (!linked && !alone && x > home && after) {
      const clear = home + widths[i + 1] + 16;
      if (clear + w <= limit) x = max(x, clear);
    }
    let offset = 0;
    let words = row.tokens.map((token, n) => {
      const a = measure(text.slice(0, offset));
      offset += token.text.length;
      const b = measure(text.slice(0, offset)), more = n + 1 < row.tokens.length;
      const until = more ? row.tokens[n + 1].start : max(next, over);
      const spaces = token.text.length - token.text.trimEnd().length;
      const parted = row.exact && spaces > 0 && more;
      const stop = parted ? measure(text.slice(0, offset - spaces)) : b;
      const crossing = parted ? min(0.034, (until - token.start) * 0.07) : 0;
      return {
        start: token.start, end: max(token.start + 0.001, min(until - crossing, token.end)),
        left: x + min(w, a), right: x + min(w, stop),
      };
    });
    const join = linked && !row.exact ? min(0.16, (next - start) * 0.06) : 0;
    const end = after ? max(start + 0.001, min(over, next - join)) : over;
    if (over > end) {
      const k = (end - start) / max(0.001, over - start), at = t => start + (t - start) * k;
      words = words.map(b => ({ ...b, start: at(b.start), end: at(b.end) }));
    }
    lines.push({
      text, x, width: w, right: x + w, start, end, pass, words, exact: row.exact,
      gap: after ? max(0, next - end) : 0,
    });
    x += w + gutter;
  });
  return finish({ lines, home, centered, first });
}
export function finish(score) {
  const { lines, first } = score;
  score.passes = [];
  lines.forEach((line, i) => {
    line.right = line.x + line.width;
    (score.passes[line.pass] ??= [i, i])[1] = i + 1;
  });
  score.artist = pass => pass % 2 === 0 ? first : partner(first);
  score.index = t => {
    let lo = 0, hi = lines.length;
    while (lo < hi) {
      const m = (lo + hi) >> 1;
      if (lines[m].start <= t) lo = m + 1; else hi = m;
    }
    return max(0, lo - 1);
  };
  score.cue = t => {
    const index = score.index(t), line = lines[index], next = lines[index + 1];
    let tip = tipOf(line, t);
    if (next && next.pass === line.pass && t >= line.end) {
      const crossing = max(0.001, min(0.45, line.gap));
      tip = mix(line.right, next.x, ease((t - next.start + crossing) / crossing));
    }
    const w = line.exact ? line.words.find(w => t < w.end) : null;
    const lift = w ? sin(PI * unit((t - w.start) / (w.end - w.start)))
      * unit((w.end - w.start - 0.46) / 0.42) : 0;
    return { index, artist: score.artist(line.pass), time: t, tip, lift };
  };
  return score;
}
/** When a line has the Dock to itself, if nobody writes. */
export function solo({ lines }, i) {
  const enter = i => {
    if (!i) return lines[0].start - 1;
    return lines[i].start - min(1, max(0.1, (lines[i].start - lines[i - 1].end) * 0.45));
  };
  const from = enter(i), next = i + 1 < lines.length ? enter(i + 1) : Infinity;
  const end = lines[i].end, wait = next - end;
  const leave = Number.isFinite(wait) ? next - max(0, wait - 1.6) * ease((wait - 5) / 3) : end + 1.6;
  return { enter: from, rise: min(0.3, max(0.14, (lines[i].start - from) * 0.9)), leave };
}
/** Words that are sung for a long time. They rise a little with the voice. */
export function heldOf(line) {
  if (!line.exact) return [];
  const found = [], { words } = line;
  let from = 0;
  words.forEach((word, i) => {
    if (i + 1 < words.length && words[i + 1].left - word.right <= 0.5) return;
    const parts = words.slice(from, i + 1), note = parts.reduce((a, b) => b.end - b.start > a.end - a.start ? b : a);
    from = i + 1;
    const { start, end } = note;
    if (parts.length > 6 || end - start < 1) return;
    found.push({ left: parts[0].left, right: word.right, rise: t => ease((t - start - 0.2) / min(1.1, (end - start) * 0.6))
      * (1 - ease((t - end) / 0.5)) * ease((end - start - 0.7) / 0.8) });
  });
  return found;
}
/** Three dots keep the place of the next line during a long break. */
export function restAt({ lines: rows }, plan, opening, t) {
  let i = -1, since;
  if (t < rows[0].start) {
    if (!opening) return null;
    since = opening.clear + 0.6;
  } else {
    i = rows.findLastIndex(row => row.start <= t);
    if (i + 1 >= rows.length || rows[i + 1].start - rows[i].end < INTERVAL) return null;
    const { gone } = plan.lines[i];
    since = (Number.isFinite(gone) ? gone : rows[i].end + 2) + 0.6;
  }
  const until = plan.lines[i + 1].appear;
  return until - since > 1.5 && t >= since && t < until ? { since, until, x: rows[i + 1].x } : null;
}
const departure = line => {
  const last = line.words.at(-1);
  return line.gap === 0 && last && abs(last.end - line.end) < 0.0001 ? last.right : line.right;
};

// MARK: The way back

const EASY = 165, BRISK = 250, TURNING = 0.28, SETTLING = 0.30;

/** With enough time it is a walk. Otherwise it is a hop off the Dock and back on. */
export function makeTrip(artist, { from, leave, spot, mark, next = Infinity, ready = 0.9, room, exits = false }) {
  const distance = abs(from - rubber(artist) - spot);
  const time = next - leave - ready - TURNING - SETTLING;
  const walks = distance <= BRISK * time;
  let seconds, pace = 1, arrive, sits;
  if (walks) {
    seconds = distance / min(BRISK, max(EASY, distance / (time * 0.85)));
    arrive = leave + TURNING + seconds + SETTLING;
    sits = !exits && spot !== mark;
  } else {
    pace = min(1, max(0.35, (next - leave - 0.12) / 1.5));
    seconds = 0.5 * pace;
    arrive = leave + 1.38 * pace;
    sits = next - arrive >= 1.1 && spot !== mark;
    if (!sits) spot = mark;
  }
  const along = t => {
    const u = unit((t - leave - TURNING) / max(0.001, seconds));
    return exits ? u : u * 0.7 + ease(u) * 0.3;
  };
  const center = t => mix(from - rubber(artist), spot, along(t))
    + (rubber(artist) - nib(artist)) * (1 - ease((t - leave) / TURNING));
  const edge = (t, right) => {
    if (!walks) return mix(right + 8, 0, unit((t - leave) / (0.42 * pace)) ** 1.6);
    return t < leave + TURNING ? right + 8 : min(right + 8, center(t) + rubber(artist));
  };
  const clears = x => {
    if (!walks) return leave + 0.42 * pace;
    let a = leave + TURNING, b = a + seconds;
    if (edge(b, from) > x + 1) return b;
    for (let i = 0; i < 24; i++) {
      const m = (a + b) / 2;
      if (edge(m, from) > x + 1) a = m; else b = m;
    }
    return b;
  };
  function leap(t, tool) {
    const height = u => 97 * u - 149 * u * u, off = from - nib(artist);
    const out = unit((t - leave - 0.06 * pace) / seconds), back = unit((t - arrive + seconds) / seconds);
    if (back <= 0) {
      return pose({
        artist, clock: t, center: off + min(40, max(0, room - 34 - off)) * out, air: height(out),
        writing: tool * (1 - ease((t - leave) / (0.2 * pace))), travel: from + 9 * out,
        opacity: 1 - ease((out - 0.86) / 0.12), stride: ease(out / 0.2),
      });
    }
    return pose({
      artist, clock: t, center: spot - 34 * (1 - back), air: height(1 - back), writing: 0,
      size: sits ? 0.88 : 1, opacity: (sits ? 0.8 : 1) * ease(back / 0.14),
      travel: spot - 9 * (1 - back), stride: 1 - ease((back - 0.8) / 0.2),
    });
  }
  function at(t, { tool, moving, pressing }) {
    if (!walks) return leap(t, tool);
    const age = t - leave, u = unit((age - TURNING) / max(0.001, seconds)), x = center(t);
    const done = leave + TURNING + seconds;
    const turned = ease(age / 0.32) * (exits ? 1 : 1 - ease((t - done + 0.04) / SETTLING));
    const walking = ease((age - 0.2) / 0.16) * (exits ? 1 : 1 - ease((t - done + 0.05) / 0.16));
    const p = pose({
      artist, center: x, clock: t, travel: from + from - nib(artist) - x,
      writing: tool * (1 - ease(age / 0.26)), turn: turned,
      stride: max(moving * (1 - ease(age / 0.18)), walking),
      erase: ease((age - 0.06) / 0.24) * pressing,
    });
    if (artist === FOX) p.writing = max(p.writing, p.erase);
    const rest = sits ? ease((u - 0.7) / 0.3) : 0;
    p.size = 1 - 0.12 * rest;
    p.opacity = exits ? 1 - ease((u - 0.86) / 0.14) : 1 - 0.2 * rest;
    if (artist === DOG && age < 0.36) {
      p.squint = ease((turned - 0.07) / 0.16) * (1 - ease((turned - 0.47) / 0.18));
    }
    return p;
  }
  return { leave, arrive, spot, edge, clears, pose: at };
}

// MARK: The name of the song

const ENTERING = 0.85;
/** Every song begins with a walk to the mark. */
const enter = (t, began, mark) => {
  const u = unit((t - began) / 0.7), x = mix(-40, mark, ease(u));
  return pose({
    center: x, clock: t, travel: x + nib(DOG), writing: ease((t - began - 0.55) / 0.28),
    stride: swell(ease(u)), opacity: ease(u / 0.3),
  });
};
/** The title is the first thing he writes. Returns null when there is no time for it. */
export function makeOpening(name, { width, measure, began = 0, first }) {
  const long = min(2.2, max(0.95, name.length * 0.085)), start = began + ENTERING;
  const title = makeScore(width, [{ exact: false, tokens: estimate(name, start, start + long) }], measure).lines[0];
  const wrote = title.end, mark = title.x - nib(DOG);
  const walk = TURNING + title.width / BRISK * 1.18 + SETTLING + 0.2, latest = first - walk;
  let leave;
  if (latest >= wrote + 0.6) {
    const spare = latest - wrote;
    leave = wrote + min(spare, 4.5, max(0.8, spare * 0.6));
  } else if (first - 0.95 >= wrote + 0.3) leave = first - 0.95;
  else return null;
  const trip = makeTrip(DOG, {
    from: title.right, leave, spot: mark, mark, next: first, ready: 0.15, room: width,
  });
  const opening = { began, title, wrote, trip, ready: trip.arrive, clear: trip.clears(title.x) + 0.12 };
  opening.tip = t => tipOf(title, t);
  opening.dog = t => {
    if (t < title.start) return enter(t, began, mark);
    if (t < wrote) {
      const tip = tipOf(title, t);
      return pose({ center: tip - nib(DOG), clock: t, travel: tip, stride: ease((t - title.start) / 0.1) });
    }
    if (t < leave) {
      const age = t - wrote;
      const proud = swell((age - 0.1) / min(1.5, max(0.7, leave - wrote))), again = swell((age - 3) / 1.7);
      return pose({
        center: title.right - nib(DOG), clock: t, travel: title.right,
        writing: 1 - ease((age - 0.08) / 0.3), stride: 1 - ease(age / 0.16),
        attention: max(proud, 0.7 * again), glance: max(proud, again), squint: swell((age - 0.75) / 0.36),
      });
    }
    return trip.pose(t, {
      tool: 0, moving: 0, pressing: ease((trip.edge(t, title.right) - title.x - 0.8) / 14),
    });
  };
  opening.titleAlpha = t => t < opening.clear ? ease((t - began - 0.55) / 0.25) : 0;
  opening.artistAlpha = t => ease((t - wrote + 0.15) / 0.3) * (1 - ease((t - leave + 0.1) / 0.24));
  return opening;
}

// MARK: The plan

export function makePlan(score, width, { opening = null, arrival = null } = {}) {
  const rows = score.lines, count = score.passes.length;
  const markOf = who => score.home - nib(who);
  const seatOf = who => score.home - INSET + (who === DOG ? 52 : 26);
  const turns = score.passes.map(([from, to], p) => {
    const who = score.artist(p), last = rows[to - 1];
    const starts = q => q < count ? rows[score.passes[q][0]].start : Infinity;
    const handover = starts(p + 1), next = starts(p + 2), gap = handover - last.end;
    const leave = last.end + max(0, min(gap, 0.9 + 0.8 * ease((gap - 1) / 6)));
    const spot = p < count - 1 || count === 1
      ? seatOf(who) : seatOf(partner(who)) + (who === DOG ? 62 : 64);
    return {
      start: rows[from].start, end: last.end, handover, next, last: to - 1,
      trip: makeTrip(who, { from: departure(last), leave, spot, mark: markOf(who), next, room: width }),
    };
  });

  const begin = rows[0].start;
  const lines = rows.map(() => ({ appear: -Infinity, rise: 0.35, fade: null, turn: null, gone: Infinity, drop: null }));
  rows.forEach((row, i) => {
    const turn = turns[row.pass], mine = lines[i], after = rows[i + 1];
    if (i !== turn.last) {
      const length = min(0.6, max(0.12, (after.end - after.start) * 0.5));
      mine.fade = [after.start, length];
      mine.gone = after.start + length;
    } else {
      mine.turn = row.pass;
      mine.gone = turn.trip.clears(row.x);
      const gap = turn.handover - row.end;
      if (after) {
        if (after.right + 10 > row.x && gap < INTERVAL) {
          const quick = min(0.1, (after.start - row.start) * 0.32);
          mine.fade = gap > 0.5
            ? [row.end + (gap >= 1.3 ? min(1.65, gap * 0.36, gap - min(0.4, gap * 0.25) - 0.9) : gap * 0.36), min(0.4, gap * 0.25)] : [after.start - quick, quick];
        } else {
          const end = turns[row.pass + 1]?.last ?? i;
          for (let j = i + 2; j <= end; j++) {
            if (rows[j].right + 10 <= row.x) continue;
            const limit = max(rows[j - 1].start, rows[j].start - 1.2);
            if (limit < mine.gone) {
              const length = min(0.4, max(0.1, (limit - row.end) * 0.6));
              mine.fade = [max(row.end, limit - length), length];
            }
            break;
          }
        }
        if (mine.fade) mine.gone = min(mine.gone, mine.fade[0] + mine.fade[1]);
      }
    }
    let at;
    const near = (k, test) => { for (let j = max(0, i - 8); j < i; j++) if (test(j)) k(j); };
    if (i === 0) at = max(opening?.clear ?? -Infinity, begin - 2.4);
    else {
      at = rows[i - 1].start + 0.05;
      const breathGap = row.start - rows[i - 1].end;
      if (breathGap > 6) at = max(at, rows[i - 1].end + (breathGap - 2.4) * ease((breathGap - 6) / (INTERVAL - 6)));
      near(k => { at = max(at, lines[k].gone - 0.06); },
        k => rows[k].x < row.right + 10 && rows[k].right + 10 > row.x);
    }
    const early = i === 0 ? Infinity : rows[i - 1].start + 0.12;
    if (!score.centered && row.start - at < 0.9 && row.start - early > 0.4) {
      near(k => {
        const from = lines[k].fade[0];
        lines[k].fade = [row.start - 0.04, 0.12];
        lines[k].gone = max(from, row.start - 0.04) + 0.12;
      }, k => lines[k].fade && lines[k].gone > row.start - 0.05);
      mine.drop = [min(at, row.start - 0.05), 0.18];
      at = early;
    }
    mine.appear = min(at, row.start - 0.06);
    mine.rise = min(0.35, max(0.05, (row.start - mine.appear) * 0.8));
  });

  let entrance = arrival === null ? null : [arrival + 0.4, 0.9];
  if (opening) {
    const first = min(turns[0].end, turns[0].handover);
    entrance = begin - opening.ready > 5
      ? [opening.ready + 0.9, 1.1]
      : [begin + min(0.55, max(0, (first - begin) * 0.2)), min(0.95, max(0.3, (first - begin) * 0.4))];
  }

  const alpha = (i, t) => {
    const { appear, gone, fade, rise } = lines[i];
    if (t < appear || t >= gone) return 0;
    return min(ease((t - appear) / max(0.001, rise)),
      fade ? 1 - ease((t - fade[0]) / max(0.001, fade[1])) : 1);
  };
  const raised = (i, t) => lines[i].drop ? 1 - ease((t - lines[i].drop[0]) / lines[i].drop[1]) : 0;
  const edge = (i, t) => {
    const trip = lines[i].turn === null ? null : turns[lines[i].turn].trip;
    return trip && t >= trip.leave ? trip.edge(t, rows[i].right) : Infinity;
  };

  function hush(t) {
    if (t < begin) {
      const since = opening?.ready ?? begin - 60;
      return begin - since > 3 && t >= since ? [since, begin] : null;
    }
    const i = score.index(t), line = rows[i];
    if (t <= line.end) return null;
    const until = rows[i + 1]?.start ?? Infinity;
    return until - line.end >= INTERVAL ? [line.end, until] : null;
  }

  function write(who, t, turn) {
    const cue = score.cue(t), line = rows[cue.index], p = writer(cue, t), breath = breathOf(line, t);
    p.stride *= 1 - breath;
    p.glance = breath * 0.6;
    p.attention = breath * 0.65;
    if (t <= line.end) return p;
    const age = t - line.end, ends = cue.index === turn.last;
    const until = ends ? turn.trip.leave : line.end + line.gap - 0.45, pause = until - line.end;
    if (pause > 0.12) p.stride = 1 - ease(age / 0.18) + (ends ? 0 : ease((t - until) / 0.15));
    if (pause > 0.7) {
      const down = ease((age - 0.12) / 0.4) * (ends ? 1 : ease((until + 0.12 - t) / 0.4));
      const look = swell((age - 0.4) / min(2.4, pause));
      p.writing = 1 - down;
      p.attention = max(p.attention, 0.8 * look * down);
      p.glance = max(p.glance, look * down);
    }
    if (cue.index === rows.length - 1) {
      p.attention = p.glance = swell((age - 0.05) / 1.5);
      p.squint = swell((age - 0.7) / 0.4);
    }
    return p;
  }

  function animal(who, t) {
    const current = rows[score.index(t)].pass;
    const mine = score.artist(current) === who ? current : current - 1;
    if (mine < 0 || turns[mine].start > t) return before(who, t);
    const turn = turns[mine], { trip } = turn;
    if (t < trip.leave) return write(who, t, turn);
    if (t < trip.arrive) {
      const line = rows[turn.last];
      const p = trip.pose(t, {
        tool: write(who, trip.leave - 0.0001, turn).writing, moving: trip.leave - turn.end > 0.15 ? 0 : 1,
        pressing: ease((edge(turn.last, t) - line.x - 0.8) / 14) * ease((alpha(turn.last, t) - 0.1) / 0.5),
      });
      return pass(p, t);
    }
    return wait(who, t, { spot: trip.spot, since: trip.arrive, next: turn.next });
  }
  /** Slip behind the one who is drawing. */
  function pass(p, t) {
    const singer = score.artist(rows[score.index(t)].pass);
    if (singer === p.artist || p.air !== 0) return p;
    const near = 1 - ease((abs(p.center - score.cue(t).tip + nib(singer)) - 14) / 40);
    p.opacity *= 1 - 0.3 * near;
    p.size *= 1 - 0.1 * near;
    return p;
  }
  function before(who, t) {
    const turn = turns.findIndex((_, p) => score.artist(p) === who);
    const next = turn < 0 ? Infinity : turns[turn].start;
    if (who === score.first) {
      if (opening && t < opening.ready) return opening.dog(t);
      const mark = markOf(who);
      if (arrival !== null && t < arrival + 0.7) {
        if (next >= arrival + 0.7) return enter(t, arrival, mark);
        const p = enter(mix(arrival, arrival + 0.83, unit((t - arrival) / max(0.1, next - arrival))), arrival, mark);
        p.clock = t;
        return p;
      }
      return wait(who, t, { spot: mark, since: opening?.ready ?? arrival ?? -Infinity, next });
    }
    const spot = seatOf(who);
    if (entrance) {
      const u = unit((t - entrance[0]) / entrance[1]);
      if (u < 1) {
        const x = mix(-36, spot, ease(u));
        return pose({
          artist: who, center: x, clock: t, travel: x, writing: 0, stride: swell(ease(u)), size: 0.88,
          opacity: 0.8 * ease(u / 0.25),
        });
      }
    }
    return wait(who, t, { spot, since: entrance ? entrance[0] + entrance[1] : -Infinity, next });
  }
  /** Out of the way, until it is time to step up to the mark. */
  function wait(who, t, { spot, since, next }) {
    const mark = markOf(who), there = spot === mark;
    let step = next - 1;
    const turn = turns.find(turn => turn.handover === next && next - turn.end > 1.8);
    if (turn) step = min(step, turn.trip.leave + 0.1);
    step = max(step, since);
    const u = ease((t - step) / min(0.8, max(0.1, next - step - 0.1))), here = there ? 1 : u;
    const x = mix(spot, mark, here);
    const p = pose({
      artist: who, center: x, clock: t, travel: score.home + x - mark,
      writing: ease((t - next + 0.62) / 0.42), stride: there ? 0 : swell(u),
      size: mix(0.88, 1, here), opacity: mix(0.8, 1, here),
    });
    p.stride = max(p.stride, ease(1 - (next - t) / 0.14));
    if (p.stride > 0 || p.writing > 0) return p;
    const quiet = hush(t);
    if (quiet) {
      const settled = t > step + 0.9;
      settle(p, t - (settled ? step + 0.9 : max(since, quiet[0])),
        (settled ? min(quiet[1], next - 0.62) : min(quiet[1], step)) - t);
    } else idle(p, t - since, step - t);
    return p;
  }
  return { score, turns, lines, opening, alpha, raised, edge, animal };
}

// MARK: Acting

/** Nobody sings for a while. Look around, and doze off. */
export function settle(p, age, left) {
  const late = p.artist === DOG ? 0 : 0.7, wake = ease((left - 1) / 0.9);
  const sniff = swell((age - 0.3 - late) / 1.5), again = swell((age - 3 - late) / 1.6);
  p.attention = max(sniff, 0.8 * again) * wake;
  p.glance = max(sniff, again) * wake;
  p.paw = swell((age - 1.7 - late) / 1.2) * (p.artist === DOG ? 1 : 0.5) * wake;
  p.still = ease((age - 5.2 - late) / 1.5) * wake * (left > 1 ? 1 : 0);
}
/** The one who isn't drawing steals a look now and then, and rests its eyes. */
function idle(p, age, left) {
  if (!isFinite(age)) return;
  const beat = age % 12, wake = ease((left - 0.6) / 0.78);
  const stretch = wake * swell((beat - 4.8) / 1.8);
  const drowse = wake * ease((beat - 7.6) / 1.6) * (1 - ease((beat - 10.7) / 1.15));
  p.glance = stretch;
  p.attention = stretch * 0.45;
  p.paw = stretch * 0.34;
  p.still = drowse * 0.8;
  p.squint = drowse;
}
/** The music stopped here, this many seconds ago. */
export function pause(p, age, lead) {
  const t = min(3.8, age), dog = p.artist === DOG;
  const listen = ease((t - 0.14) / 0.32) * (1 - ease((t - 1.33) / 0.65));
  p.clock += t;
  p.stride *= 1 - ease(t / 0.31);
  if (!lead) { p.squint = ease((t - 1.6) / 1.5); return; }
  p.attention = listen;
  p.paw = ease((t - 0.34) / 0.43) * (1 - ease((t - 1.43) / 0.38)) * (dog ? 1 : 0.57);
  p.glance = listen * (0.63 + 0.37 * ease((t - 0.8) / 0.18));
  p.squint = swell((t - 1.83) / 0.5);
}
