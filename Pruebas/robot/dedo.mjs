// Pasa el dedo de un punto a otro (0 a 1) en 0,3 s: node dedo.mjs <wsUrl> x1 y1 x2 y2
// Va todo por una conexión. Con una orden de serve-sim por punto, en un Mac lento iOS ve una pulsación larga.
const [url, ...n] = process.argv.slice(2); const [x1, y1, x2, y2] = n.map(Number);
const ws = new WebSocket(url); const espera = (ms) => new Promise((r) => setTimeout(r, ms));
setTimeout(() => { console.error("sin respuesta"); process.exit(1); }, 20000).unref();
const manda = (m) => ws.send(Buffer.concat([Buffer.from([3]), Buffer.from(JSON.stringify(m))]));
ws.binaryType = "arraybuffer";
ws.onerror = () => { console.error("no conecta"); process.exit(1); };
ws.onmessage = ({ data }) => {
  const b = Buffer.from(data); const i = b.indexOf("{");
  try { const r = JSON.parse(b.subarray(i).toString()); if (r.ack === 1) process.exit(r.ok ? 0 : 1); } catch { /* otro aviso */ }
};
ws.onopen = async () => {
  manda({ type: "begin", x: x1, y: y1 });
  const pasos = 18, t = Date.now();
  for (let i = 1; i <= pasos; i++) {
    await espera(Math.max(0, t + i * 16 - Date.now()));
    manda({ type: "move", x: x1 + ((x2 - x1) * i) / pasos, y: y1 + ((y2 - y1) * i) / pasos });
  }
  // Quieto antes de soltar, o la lista sigue por inercia y se salta filas. En un Mac lento, 60 ms no bastaban.
  for (let i = 0; i < 6; i++) { await espera(60); manda({ type: "move", x: x2, y: y2 + (i % 2) * 0.0005 }); }
  manda({ type: "end", x: x2, y: y2, ack: 1 });
};
