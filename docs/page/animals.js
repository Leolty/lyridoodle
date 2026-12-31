// The two animals, posed and drawn exactly as in the app. See Puppet.swift.
import coat from "./coat.js";

export const unit = x => Math.min(1, Math.max(0, x));
export const ease = x => { const t = unit(x); return t * t * (3 - 2 * t); };
export const mix = (a, b, t) => a + (b - a) * t;
export const swell = x => x <= 0 || x >= 1 ? 0 : Math.sin(Math.PI * x);
const { sin, cos, abs, max, min, PI, hypot, floor } = Math;

const V = (x, y, z) => [x, y, z];
const add = (...all) => all.reduce((a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]]);
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const by = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) =>
  [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const norm = a => by(a, 1 / hypot(...a));
const blend = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];

// MARK: A pose

export const DOG = "pencil", FOX = "brush";
export const partner = who => who === DOG ? FOX : DOG;
/** Where the tool is, and where a row is rubbed out, from the middle of the animal. */
export const nib = who => who === DOG ? 29 : -17;
export const rubber = who => who === DOG ? 29 : 17;
const QUARTER = 0.44, LENS = 230, EYE = 48, TILT = (40 - EYE) / LENS;
const PAD = 2.3, CAP = 4.48, POINT = 0.55;
export const TILE = { width: 112, height: 58, baseline: 9 };

export const pose = given => ({
  artist: DOG, center: 0, clock: 0, travel: 0, writing: 1, turn: 0, erase: 0, stride: 1,
  stretch: 0, size: 1, air: 0, opacity: 1, still: 0, attention: 0, paw: 0, glance: 0, squint: 0,
  ...given,
});
export const writer = (cue, clock) => pose({
  artist: cue.artist, clock, travel: cue.tip, stride: 1 - cue.lift * 0.8, stretch: cue.lift,
  center: cue.tip - nib(cue.artist) + (cue.artist === DOG ? -5 : 4) * cue.lift,
});
export const yawOf = p => mix(QUARTER, PI - QUARTER, p.turn);
const cycle = who => who === DOG ? 28 : 26;
const rem = (a, b) => a % b;

function blink(p) {
  const t = rem(p.clock + (p.artist === DOG ? 0 : 1.58), 6.8);
  const natural = (1 - p.still) * (1 - p.squint)
    * min(1, ease(abs(t - 2.21) / 0.094), ease(abs(t - 5.72) / 0.082), ease(abs(t - 5.98) / 0.07));
  return max(natural, p.attention * (1 - p.still));
}

/** The axes of a head: towards the nose, out of the crown and across the ears. */
function skull(aim, tilt) {
  const forward = norm(aim);
  const level = norm(sub(V(0, 1, 0), by(forward, forward[1])));
  const up = add(by(level, cos(tilt)), by(cross(forward, level), sin(tilt)));
  const side = cross(forward, up);
  return {
    forward, up, side,
    out: v => add(by(forward, v[0]), by(up, v[1]), by(side, v[2])),
    local: v => V(dot(v, forward), dot(v, up), dot(v, side)),
  };
}

const SHEET = { [DOG]: 0.139, [FOX]: 0.135 };
const muzzleOf = (who, flex) =>
  by(who === DOG ? V(123.69, -14.3 + 45 * flex, 0) : V(87, -15.7 + 35 * flex, 0), SHEET[who]);
const tipOf = (who, pitch) => {
  const [x, y] = who === DOG ? [10.8, 10.8] : [8.2, 8.8];
  return hypot(x * sin(pitch), y * cos(pitch)) * SHEET[who];
};

/** The joints of a posed animal, and a face that belongs to its skull. */
export function puppet(p) {
  const dog = p.artist === DOG;
  const { still, attention: perk, erase: rub, stretch: hold, writing: up, stride: motion } = p;
  const yaw = yawOf(p), time = rem(p.clock, 600);
  const phase = rem(p.travel, 3600) * 2 * PI / cycle(p.artist);
  const breath = sin(time * mix(3.1, 2.1, still)) * (1 - motion);
  const front = cos(yaw) / cos(QUARTER), pivoting = sin(p.turn * PI);
  const bones = [], ears = [];
  let face;

  const link = (a, r, b, s) => bones.push([...a, r, ...b, s]);
  const aim = (pitch, look) => V(cos(look) * cos(pitch), sin(pitch), sin(look) * cos(pitch));
  const reach = (x, z = 0) => (x + z * sin(QUARTER)) / cos(QUARTER);
  const depth = v => v[0] * sin(yaw) + v[2] * cos(yaw);
  const across = v => v[0] * cos(yaw) - v[2] * sin(yaw);
  const pulse = (every, at, long) => {
    const t = rem(p.clock, every) - at;
    return ease(t / 0.28) * (1 - ease((t - long + 0.34) / 0.34));
  };
  const step = (side, pair) => {
    const k = phase / (2 * PI) + (side > 0 ? 0 : 0.5) + (pair === 0 ? 0.48 : 0);
    const u = k - floor(k), support = 0.39;
    const v = max(0, (u - support) / (1 - support));
    const run = u < support ? 1 - 2 * u / support : -cos(v * PI);
    return [cycle(p.artist) * 0.195 * run / cos(QUARTER), sin(v * PI)];
  };
  const wave = (foot, to) => add(foot, by(to, p.paw), V(0, p.paw * sin(time * 13), 0));
  const plant = foot => {
    if (!p.ridge) return foot;
    const x = p.center + p.size * across(foot);
    const rise = (p.ridge(x) - p.ridge(p.center)) / p.size;
    return V(foot[0], foot[1] + min(6.5, max(-6.5, rise)), foot[2]);
  };
  const leg = (a, ra, knee, rk, foot, rf, curl) => {
    link(a, ra, knee, rk);
    link(knee, rk, add(foot, V(-0.12, 1.8, 0)), rf);
    link(foot, PAD, add(foot, V(2.1, -0.05 + curl, 0)), PAD - 0.35);
  };
  const tail = (s, a, b, end, radii) => {
    const curve = u => {
      const v = 1 - u;
      return add(by(s, v * v * v), by(a, 3 * v * v * u), by(b, 3 * u * u * v), by(end, u * u * u));
    };
    for (let i = 0; i < 7; i++) link(curve(i / 7), radii[i], curve((i + 1) / 7), radii[i + 1]);
  };
  const ear = (root, axis, length, open, bend, viewer = V(0, 0, 0)) => {
    const facing = add(norm(open), viewer);
    const ahead = norm(sub(facing, by(axis, dot(facing, axis))));
    ears[root[2] < 0 ? 0 : 1] = [...root, length, ...axis, 0, ...ahead, 0, ...bend, 0];
  };
  const express = (frame, { jaw, flex, meet, joy, brows, gaze, us }) => {
    const shut = blink(p) * (1 - ease(joy * 1.6 - 0.35)), rest = mix(meet, 0.05, joy);
    const ahead = norm(V(gaze[0], gaze[1], gaze[2] * cos(yaw)));
    const viewer = V(sin(yaw), 0.08, cos(yaw));
    const target = frame.local(
      norm(blend(ahead, viewer, max(us, 0.5, 0.8 * sin(p.turn * PI)))));
    face = {
      forward: [...frame.forward, 0], up: [...frame.up, 0], side: [...frame.side, 0],
      mood: [jaw, still, joy, rub],
      lids: [mix(rest - 0.02, 1.25, shut), mix(rest + 0.02, -1.25, shut), ...brows],
      gaze: [...norm(target), flex],
    };
  };

  if (dog) dachshund(); else vixen();
  face.level = [
    ...norm(add(V(0, 1, 0), by(V(sin(yaw), 0, cos(yaw)), TILT))), min(1, abs(p.air) / 5)];
  face.ears = ears;
  const rubbing = bones[22].slice(4), writing = bones[dog ? 15 : 22].slice(4);
  const pivot = mix(depth(writing) * up, depth(rubbing), rub);
  settle();
  return { bones, face, pivot, nose: [across(bones[15].slice(4)), bones[15][5]] };

  /** Lower the body until the paws stand on the Dock. The tools stay put. */
  function settle() {
    const ground = -EYE * pivot / LENS;
    const [head, brush] = dog ? [up * (1 - rub), rub] : [0, max(up, rub)];
    const drop = (i, start, end) => {
      bones[i][1] += ground * (1 - start);
      bones[i][5] += ground * (1 - end);
    };
    for (let i = 0; i < 14; i++) drop(i, 0, 0);
    drop(14, 0, head);
    for (const i of [15, 23, 24]) drop(i, head, head);
    for (let i = 16; i < 23; i++) drop(i, brush * (i - 16) / 7, brush * (i - 15) / 7);
  }

  function dachshund() {
    const beat = -cos(2 * phase - 0.6), wiggle = rub * sin(time * 17);
    const hips = V(
      mix(-10.03 - 2.4 * hold - 6 * rub, -9.5, still),
      mix(10.17 + 0.62 * motion * sin(2 * phase + 1.1) + 0.3 * breath + 2.6 * rub + 0.9 * wiggle,
        6.5 + 0.35 * breath, still),
      1.7 * wiggle + 0.8 * motion * sin(phase));
    const chest = V(
      mix(8.21 + 3.4 * up + 2.6 * hold - 2.0 * rub, 9.5, still),
      mix(11.29 + 0.72 * motion * beat + 0.35 * breath + 0.7 * perk + 1.9 * up + 0.9 * hold
        - 1.2 * rub, 7.6 + 0.5 * breath, still), -0.6 * motion * sin(phase));
    const middle = add(by(add(hips, chest), 0.5),
      V(0, mix(-1.0 - 0.3 * hold + 0.6 * motion * sin(2 * phase - 0.7), 0.2, still), 0));
    [hips, chest].forEach((root, i) => {
      for (const side of [-1, 1]) {
        const fore = i === 0 ? -1 : 1, [run, lift] = step(side, i);
        const stance = mix(-1.13 * front, 0.55, motion);
        let foot = V(
          root[0] + side * stance + (i === 0 ? -3.29 : 2.14) + run * motion - 1.2 * fore * rub,
          PAD + 3.4 * lift * motion, side * 4.74);
        if (i === 1) foot[0] += hold;
        if (i === 1 && side > 0) foot = wave(foot, V(5.0, 6.4, 1.6));
        const sprawl = V(
          i === 0 ? root[0] - 5.5 : root[0] + 11.0 + side * 1.2, PAD, side * (i === 0 ? 8.2 : 5.2));
        foot = plant(blend(foot, sprawl, still));
        const shoulder = add(root, V(i === 0 ? -0.4 : 0.4, mix(-1.4, -1.0, still), side * 5.38));
        const knee = add(blend(shoulder, foot, 0.55),
          V(-fore * (0.58 + lift * 1.3 * motion), 0, side * 0.35));
        leg(shoulder, 4.45, knee, 2.66, foot, 2.28, lift * run / 5 * motion);
      }
    });
    link(hips, 5.32, middle, 6.5);
    link(middle, 6.5, chest, 7.21);

    const awake = 1 - still;
    const peek = pulse(7.4, 4.1, 1.25) * motion * (1 - hold) * (1 - rub);
    const interest = max(perk, 0.82 * peek);
    const glance = mix(0.52, 0.24 - 0.14 * hold, up) * interest;
    const look = front * (0.546 + 0.05 * up + glance + 0.035 * sin(time * 1.3) - 0.06 * still);
    const dip = 1.6 * pivoting * (1 - up);
    const pitch = mix(
      mix(0.069 + 0.02 * perk - 0.02 * dip, 0.52 + 0.11 * hold + 0.022 * motion * beat, up),
      -0.03 + 0.012 * breath, still);
    const listening = mix(0.16, 0.17, up) + 0.19 * perk * (1 - up * 0.22);
    const frame = skull(aim(pitch, look),
      front * (mix(listening, 0.13, still) + 0.035 * motion * sin(phase)));
    const flex = (0.67 + 0.09 * hold) * up * awake;
    const muzzle = frame.out(muzzleOf(DOG, flex)), ball = tipOf(DOG, pitch);
    const level = 28.11 + 0.65 * motion * beat + 0.6 * breath + 0.9 * perk - dip - 4.2 * rub;
    const deep = muzzle[2] * 0.55;
    const nose = V(
      mix(mix(10.56 + muzzle[0] - 5 * rub, reach(nib(DOG) + 5 * hold, deep), up),
        15.5 + muzzle[0], still),
      mix(mix(level + muzzle[1], 40 - ball, up), 11.6 + muzzle[1] + 0.3 * breath, still), deep);
    const head = sub(nose, muzzle);
    link(add(chest, V(1.55, 0.95, 0)), 7.31, add(head, frame.out(V(-0.8, -3.4, 0))), 5.2);
    link(head, 10.2, nose, ball);

    const wag = (1 - rub) * (1 - still);
    const swing = sin(time * mix(7.5, 15, perk)) * (1 - 0.35 * motion);
    const end = V(
      mix(mix(-21.63 - 2.2 * hold + 0.9 * motion * sin(phase - 0.9) + 0.7 * perk * swing,
        -reach(rubber(DOG)) - 4 * hold, rub), -22.5, still),
      mix(mix(23.86 + 1.1 * motion * sin(2 * phase - 1.7) + 0.5 * breath + 1.2 * perk, 40 - CAP,
        rub), 12.6 + 0.3 * breath, still), wag * (1.4 + 1.6 * perk) * swing);
    tail(
      add(hips, V(1.0, 0.7, 0)),
      add(hips, V(mix(mix(-11.73, -8.5, rub), -8.5, still), mix(-0.83, -1.4, still) + wiggle, 0)),
      add(end, V(mix(mix(5.19, 0.6, rub), 3.5, still), mix(mix(-6.76, -11.3, rub), -7.0, still),
        -wag * swing)), end, [5.05, 4.01, 4.25, 4.1, 4.05, 4.0, 3.6, CAP]);

    const flop = motion * sin(2 * phase - 1.9);
    for (const side of [-1, 1]) {
      const root = V(10.1, 10.4, side * 63.21);
      const lifted = max(0, flop) * 0.34 + 0.26 * perk + 0.10 * perk * sin(time * 11 + side);
      const hang = add(
        V(0, 0.45 * still - 1, 0), by(frame.side, side * (0.17 + 0.54 * lifted + 1.10 * still)),
        by(frame.forward, -(0.05 * motion + 0.10 * flop + 0.10 * hold - 0.08 - 0.10 * still)));
      const axis = norm(frame.local(hang)), lag = motion * sin(2 * phase - 2.8);
      ear(root, axis, 75.1, V(0.24, 0.05, side),
        V(-4 * lag - 3 * hold, 6 * perk + 5 * lag, side * (8 * lifted - 1)));
      const base = add(head, frame.out(by(root, SHEET[DOG])));
      link(base, 3.8, add(base, frame.out(by(axis, 75.1 * SHEET[DOG]))), 6.7);
    }
    const pant = motion * (0.5 + 0.5 * sin(2 * phase - 1.2));
    express(frame, {
      jaw: awake * (1 - 0.55 * rub)
        * min(1.25, 0.94 + 0.06 * pant - 0.10 * motion + 0.36 * hold + 0.12 * perk),
      flex, meet: 0.06, joy: hold, brows: [0.5 * perk + 0.5 * hold, 0.9 * perk + 0.5 * hold],
      gaze: V(0.95, 0.10 + 0.25 * up, 0.18), us: max(peek, p.glance),
    });
  }

  function vixen() {
    const beat = -cos(2 * phase - 0.6), lift = 1 - still, flick = rub * sin(time * 15);
    const hips = V(
      mix(-8.65, -7, still),
      mix(9.19 + 0.75 * motion * beat + 0.25 * breath + 0.9 * hold, 6.3, still),
      1.2 * motion * sin(phase + 0.3) + 0.7 * flick);
    const chest = V(
      mix(5.72, 5.5, still),
      mix(9.68 + 0.5 * motion * sin(2 * phase - 1.3) + 0.4 * breath + 0.6 * perk + 1.3 * hold,
        7.0 + 0.45 * breath, still), -0.7 * motion * sin(phase));
    const middle = add(by(add(hips, chest), 0.5), V(0, mix(-0.8, 0.8, still), 0));
    [hips, chest].forEach((root, i) => {
      for (const side of [-1, 1]) {
        const fore = i === 0 ? -1 : 1, [run, raised] = step(side, i);
        const stance = mix(-1.19 * front, 0.44, motion);
        let foot = V(
          root[0] + side * stance + (i === 0 ? -4.44 : 1.17) + run * motion,
          PAD + 3.5 * raised * motion, side * mix(4.45, 4.5, motion));
        if (i === 1 && side > 0) foot = wave(foot, V(4.8, 7.4, 1.8));
        foot = plant(blend(foot, V(root[0] + (i === 0 ? 3 : 8.0), PAD, side * 5.0), still));
        const shoulder = add(root, V(i === 0 ? -0.8 : 0, mix(-1.0, -0.6, still), side * 5.21));
        const knee = add(blend(shoulder, foot, 0.55),
          V(-fore * (i === 0 ? 0.5 : 0) - fore * raised * 1.6 * motion, 0, side * 0.2));
        leg(shoulder, i === 0 ? 3.91 : 3.71, knee, 2.61, foot, 2.15, raised * run / 5 * motion);
      }
    });
    link(hips, 5.6, middle, 5.44);
    link(middle, 5.44, chest, 6.13);

    const peek = pulse(6.3, 3.2, 1.5) * (1 - rub) * lift * (0.35 + 0.65 * motion);
    const look = front
      * mix(0.665 + 0.26 * perk + 0.28 * peek + 0.03 * sin(time * 1.1), 0.72, still);
    const pitch = mix(
      0.069 + 0.022 * sin(time * 2.1) + 0.05 * perk + 0.12 * hold - 0.03 * up + 0.13 * rub,
      -0.05, still);
    const frame = skull(aim(pitch, look), front * (0.105 * lift - 0.10 * perk - 0.12 * peek
      + 0.04 * motion * sin(phase - 0.6) - 0.16 * still));
    const muzzle = frame.out(muzzleOf(FOX, 0)), button = tipOf(FOX, pitch);
    const level = 24.21 - 2.2 * up - 1.1 * hold + 0.28 * motion * beat + 0.45 * breath
      + 0.3 * perk * (1 - up);
    const nose = V(
      mix(7.51 + muzzle[0], 11.0 + muzzle[0], still),
      mix(level + muzzle[1], 10.4 + muzzle[1] + 0.35 * breath, still), muzzle[2] * 0.55);
    const head = sub(nose, muzzle);
    link(add(chest, V(1.3, 1.0, 0)), 5.45, add(head, frame.out(V(-0.6, -2.8, 0))), 4.85);
    link(head, 8.4, nose, button);

    const sweep = sin(time * 2.4) * (1 - up);
    const rise = V(
      mix(-13.4 + 1.1 * sweep * lift, reach(nib(FOX) - 4 * hold) - 2.6 * flick, up),
      mix(33.47 - 0.30 * abs(sweep), 40 - POINT, up), 0);
    const end = blend(rise, V(11.5, 4.4, 11.8), still), sway = motion * sin(phase - 1.1);
    const a = add(hips, blend(
      V(-6.49 - 0.8 * hold, 1.67 + 0.8 * sway, -1.4 * sway), V(-16, 0.6, 4), still));
    const b = add(end, blend(
      V(-9.62 - 1.2 * hold - 1.0 * sway, -7.28 + 0.8 * breath, 1.6 * sway), V(-20, 0.8, 5), still));
    const nap = mix(1, 0.74, still);
    tail(add(hips, V(-1.6, -0.6, 0)), a, b, end,
      [1.65, 4.1 * nap, 4.4 * nap, 6.01 * nap, 5.9 * nap, 4.38 * nap, 2.508, POINT]);

    for (const side of [-1, 1]) {
      const swivel = 0.35 * pulse(5.1, side > 0 ? 1.4 : 3.6, 0.7) * lift;
      const back = 0.5 * rub + 0.45 * still + 0.25 * hold + 0.08 * motion * sin(2 * phase - 1.4);
      const root = V(-27, 24, side * 51);
      const axis = norm(V(-0.031 - 0.42 * back, 1,
        side * (0.241 + 0.22 * back + 0.08 * perk + 0.08 * swivel)));
      ear(root, axis, 65.2, V(0.84 - swivel, 0, side * (0.54 + swivel)), V(2, 0, -side * 5),
        by(frame.local(V(sin(yaw), 0, cos(yaw))), 0.62));
      const base = add(head, frame.out(by(root, SHEET[FOX])));
      link(base, 5.6, add(base, frame.out(by(axis, 65.2 * SHEET[FOX]))), 2.4);
    }
    const hum = max(0, sin(time * 5)) * hold;
    express(frame, {
      jaw: lift * (0.42 * hold + 0.12 * hum + 0.14 * perk), flex: 0, meet: 0.02,
      joy: 0.38 * hold + 0.3 * rub,
      brows: [0.8 * hold + 0.3 * perk, 0.8 * hold + 0.9 * perk + 0.5 * peek],
      gaze: blend(V(0.95, 0.08, 0.20), V(-0.35, 0.55, 0.75), peek * up), us: p.glance,
    });
  }
}

// MARK: Drawing

/** One WebGL surface draws every animal on the page. Pictures of it are copied
 *  to wherever they are needed. */
export class Painter {
  constructor() {
    this.canvas = document.createElement("canvas");
    const gl = this.canvas.getContext("webgl2", {
      alpha: true, premultipliedAlpha: true, antialias: false, depth: false, powerPreference: "low-power",
    });
    if (!gl) throw new Error("There is no WebGL here.");
    this.gl = gl;
    this.lost = false;
    this.canvas.addEventListener("webglcontextlost", () => { this.lost = true; });
    // Compiling can take a while, so ask for everything first and wait later.
    this.programs = {};
    this.parallel = gl.getExtension("KHR_parallel_shader_compile");
    for (const plush of [false, true]) {
      for (const who of [DOG, FOX]) this.programs[who + plush] = this.compile(who, plush);
    }
  }
  compile(who, plush) {
    const gl = this.gl, program = gl.createProgram();
    const vertex = "#version 300 es\nvoid main(){gl_Position="
      + "vec4(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.,0.,1.);}";
    const pixel = `#version 300 es\n#define dog ${who === DOG}\n#define plush ${plush}\n${coat}`;
    for (const [kind, text] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, pixel]]) {
      const shader = gl.createShader(kind);
      gl.shaderSource(shader, text);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    return { program, at: null };
  }
  ready(plush = false) {
    if (!this.parallel) return true;
    return [DOG, FOX].every(who => this.gl.getProgramParameter(
      this.programs[who + plush].program, this.parallel.COMPLETION_STATUS_KHR));
  }
  use(who, plush) {
    const gl = this.gl, made = this.programs[who + plush];
    if (!made.at) {
      if (!gl.getProgramParameter(made.program, gl.LINK_STATUS)) {
        const [, shader] = gl.getAttachedShaders(made.program);
        throw new Error(gl.getProgramInfoLog(made.program) + gl.getShaderInfoLog(shader));
      }
      made.at = new Proxy({}, {
        get: (known, name) => known[name] ??= gl.getUniformLocation(made.program, name),
      });
    }
    gl.useProgram(made.program);
    return made.at;
  }
  /** Draw one animal at a number of pixels per point. Returns a canvas that is
   *  valid until the next call, with the picture in its lower left corner. */
  draw(p, scale, paint, plush = false) {
    const gl = this.gl, at = this.use(p.artist, plush), { bones, face, pivot } = puppet(p);
    const w = Math.round(TILE.width * scale), h = Math.round(TILE.height * scale);
    if (this.canvas.width < w || this.canvas.height < h) {
      this.canvas.width = max(w, this.canvas.width);
      this.canvas.height = max(h, this.canvas.height);
    }
    gl.viewport(0, 0, w, h);
    gl.enable(gl.SCISSOR_TEST);
    // A bigger stage may have left something just outside this picture.
    gl.scissor(0, 0, w + 2, h + 2);
    gl.clear(gl.COLOR_BUFFER_BIT);
    gl.scissor(0, 0, w, h);
    const yaw = yawOf(p);
    gl.uniform1f(at.tall, h);
    gl.uniform4f(at.info, pivot, scale, TILE.width / 2, TILE.height - TILE.baseline);
    gl.uniform4f(at.face, cos(yaw), sin(yaw), LENS, EYE);
    gl.uniform4f(at.paint, ...paint, p.glance);
    bones.forEach((bone, i) => {
      gl.uniform4f(at[`b[${i}].a`], ...bone.slice(0, 4));
      gl.uniform4f(at[`b[${i}].b`], ...bone.slice(4));
    });
    for (const name of ["forward", "up", "side", "mood", "lids", "gaze", "level"]) {
      gl.uniform4f(at["k." + name], ...face[name]);
    }
    face.ears.forEach((ear, i) => ["root", "axis", "face", "bend"].forEach((name, j) =>
      gl.uniform4f(at[`k.ear[${i}].${name}`], ...ear.slice(j * 4, j * 4 + 4))));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    return { from: this.canvas, x: 0, y: this.canvas.height - h, w, h };
  }
}
