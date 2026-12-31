#!/usr/bin/env node
// Draws the icon of the app and of the page: node Tools/icon.mjs
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { visit } from "./chrome.mjs";

process.chdir(path.join(import.meta.dirname, ".."));
const folder = "build/Lyridoodle.iconset";
fs.rmSync(folder, { recursive: true, force: true });
fs.mkdirSync(folder, { recursive: true });

await visit("Tools/icon.html", async ({ run, send }) => {
  await send("Emulation.setDefaultBackgroundColorOverride", { color: { r: 0, g: 0, b: 0, a: 0 } });
  const draw = async (file, size, pixels) => {
    await run(`document.body.innerHTML = icon(${size}, ${pixels})`);
    const { data } = await send("Page.captureScreenshot", { format: "png", captureBeyondViewport: true, clip: { x: 0, y: 0, width: pixels, height: pixels, scale: 1 } });
    fs.writeFileSync(file, Buffer.from(data, "base64"));
  };
  for (const size of [16, 32, 128, 256, 512]) {
    await draw(`${folder}/icon_${size}x${size}.png`, size, size);
    await draw(`${folder}/icon_${size}x${size}@2x.png`, size, size * 2);
  }
  await draw("docs/icon.png", 64, 256);
}, { ready: "window.set", scale: 1 });

execFileSync("iconutil", ["-c", "icns", folder, "-o", "App/Lyridoodle.icns"]);
