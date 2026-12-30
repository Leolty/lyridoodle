// A private Chrome without a window, and a small server for this folder.
import { spawn } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";

const app = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const kinds = { html: "text/html", js: "text/javascript", css: "text/css", json: "application/json", webp: "image/webp", png: "image/png", woff2: "font/woff2" };
const nap = s => new Promise(done => setTimeout(done, s * 1000));

/** Opens a page of this project and hands over `run`, which evaluates code in it. */
export async function visit(address, work, { width = 1440, height = 900, scale = 2, ready = "true" } = {}) {
  const server = http.createServer((ask, answer) => {
    const file = path.join(process.cwd(), path.normalize(decodeURI(ask.url.split("?")[0])));
    if (!fs.existsSync(file) || !fs.statSync(file).isFile()) return answer.writeHead(404).end();
    answer.writeHead(200, { "content-type": kinds[path.extname(file).slice(1)] ?? "application/octet-stream" });
    fs.createReadStream(file).pipe(answer);
  });
  await new Promise(done => server.listen(0, "127.0.0.1", done));
  const home = fs.mkdtempSync(path.join(os.tmpdir(), "lyridoodle-"));
  const chrome = spawn(app, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${home}`, "--use-angle=metal",
    "--no-first-run", "--hide-scrollbars", "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
  try {
    const port = await new Promise((done, fail) => {
      let text = "";
      chrome.stderr.on("data", d => { text += d; const m = text.match(/127\.0\.0\.1:(\d+)/); if (m) done(m[1]); });
      chrome.once("exit", () => fail(new Error("Chrome didn’t start.\n" + text)));
    });
    const tab = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: "PUT" })).json();
    const line = new WebSocket(tab.webSocketDebuggerUrl), waiting = new Map();
    await new Promise(done => { line.onopen = done; });
    let id = 0;
    line.onmessage = ({ data }) => {
      const { id, result, error } = JSON.parse(data), [done, fail] = waiting.get(id) ?? [];
      waiting.delete(id);
      if (error) fail?.(new Error(error.message)); else done?.(result);
    };
    const send = (method, params = {}) => new Promise((...both) => {
      waiting.set(++id, both);
      line.send(JSON.stringify({ id, method, params }));
    });
    const run = async code => {
      const { result, exceptionDetails: bad } = await send("Runtime.evaluate",
        { expression: `(async () => { ${code} })()`, awaitPromise: true, returnByValue: true });
      if (bad) throw new Error(bad.exception?.description ?? bad.text);
      return result.value;
    };
    await send("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: scale, mobile: false });
    await send("Page.navigate", { url: `http://127.0.0.1:${server.address().port}/${address}` });
    for (let i = 0; !await run(`return location.pathname !== "blank" && document.readyState === "complete" && ${ready}`).catch(() => false); i++) {
      if (i > 600) throw new Error(`${address} isn’t ready.`);
      await nap(0.1);
    }
    await work({ run, send, nap });
    line.close();
  } finally {
    const gone = new Promise(done => chrome.once("exit", done));
    chrome.kill();
    await gone;
    chrome.stderr.destroy(); // Chrome's crash reporter can outlive it and hold this open.
    server.close();
    fs.rmSync(home, { recursive: true, force: true, maxRetries: 8, retryDelay: 200 });
  }
}
