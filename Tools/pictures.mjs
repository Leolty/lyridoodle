#!/usr/bin/env node
// Draws the pictures of the README and the page.
//   node Tools/pictures.mjs                 everything into docs, and the background of the disk image into App
//   node Tools/pictures.mjs banner songs    only these
//   node Tools/pictures.mjs --draft         with private/site/page/songs.json, into private/site
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { visit } from "./chrome.mjs";

process.chdir(path.join(import.meta.dirname, ".."));
const flags = process.argv.slice(2).filter(a => a.startsWith("--")), names = process.argv.slice(2).filter(a => !a.startsWith("--"));
const draft = flags.includes("--draft"), target = draft ? "private/site" : "docs";
const wants = name => !names.length || names.includes(name);
const save = (file, data) => {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.from(data, "base64"));
};

const drawn = { ready: "window.set" };
await visit(`Tools/pictures.html?songs=/${target}/page`, async ({ run, send }) => {
  const set = { banner: "pictures/banner.webp", songs: "pictures/songs.webp", card: "page/card.jpg", still: "pictures/still.webp" };
  for (const name of ["clear", "doodless"]) set[name] = `pictures/${name}.webp`;
  if (!draft) for (const name of ["pencil", "brush"]) set[name] = `pictures/${name}.webp`;
  for (const [name, file] of Object.entries(set)) if (wants(name)) save(`${target}/${file}`, await run(`return pictures.${name}()`));
  if (!draft && wants("disk")) {
    save("build/disk/large.png", await run("return pictures.disk()"));
    // Finder takes the size in points from the resolution.
    execFileSync("sips", ["-s", "dpiWidth", "144", "-s", "dpiHeight", "144", "build/disk/large.png"], { stdio: "ignore" });
    execFileSync("sips", ["-z", "400", "600", "-s", "dpiWidth", "72", "-s", "dpiHeight", "72", "build/disk/large.png", "--out", "build/disk/small.png"], { stdio: "ignore" });
    execFileSync("tiffutil", ["-cathidpicheck", "build/disk/small.png", "build/disk/large.png", "-out", "App/dmg-background.tiff"], { stdio: "ignore" });
  }
  if (!draft && wants("buttons")) {
    await send("Emulation.setDefaultBackgroundColorOverride", { color: { r: 0, g: 0, b: 0, a: 0 } });
    for (const name of ["download", "demo"]) {
      const { width, height } = await run(`document.body.style.background = "none"; document.documentElement.style.background = "none";
        document.body.innerHTML = '<div style="padding:4px;width:max-content">' + pictures.buttons.${name} + '</div>';
        await document.fonts.ready; const { width, height } = document.body.firstChild.getBoundingClientRect(); return { width, height };`);
      const { data } = await send("Page.captureScreenshot", { format: "png", clip: { x: 0, y: 0, width, height, scale: 1 } });
      save(`docs/pictures/${name}.png`, data);
    }
  }
}, drawn);

// img2webp (libwebp) reads RGBA frames incrementally. JPEG would flatten
// the corners before the animation reached GitHub.
for (const name of draft ? ["film"] : ["wordmark", "film"]) {
  if (!wants(name)) continue;
  await visit(`Tools/pictures.html?songs=/${target}/page`, async ({ run }) => {
    const frames = fs.mkdtempSync(path.join(os.tmpdir(), "lyridoodle-film-")), rate = 20;
    try {
      let end = 1;
      const files = [];
      for (let i = 0; i / rate < end; i++) {
        const made = await run(`return pictures.${name}({ rate: ${rate} }, ${i})`);
        end = made.end;
        const file = `${frames}/${String(i).padStart(4, "0")}.png`;
        save(file, made.data);
        files.push(file);
      }
      fs.mkdirSync(`${target}/pictures`, { recursive: true });
      execFileSync("img2webp", ["-kmax", "60", "-kmin", "30", "-d", String(1000 / rate),
        "-lossy", "-q", name === "wordmark" ? "86" : "75", ...files, "-o", `${target}/pictures/${name}.webp`]);
    } finally {
      fs.rmSync(frames, { recursive: true, force: true });
    }
  }, drawn);
}
