// El dedo del robot. Se queda abierto y obedece una orden por línea, así no se arranca un programa en cada toque.
//   node dedo.mjs <wsUrl>     entrada: toca x y | desliza x1 y1 x2 y2 | boton home      salida: ok, o mal y el motivo
// Las coordenadas van de 0 a 1. Todo por una conexión: con una orden de serve-sim por punto, en un Mac lento iOS ve una pulsación larga.
import { createInterface } from "node:readline";
const url = process.argv[2]; const espera = (ms) => new Promise((r) => setTimeout(r, ms));
let ws, turno = 0; const avisos = new Map();
function conecta() {
  return new Promise((bien, mal) => {
    ws = new WebSocket(url); ws.binaryType = "arraybuffer";
    ws.onopen = () => bien(); ws.onerror = () => mal(new Error("no conecta")); ws.onclose = () => { ws = null; for (const f of avisos.values()) f(false); avisos.clear(); };
    ws.onmessage = ({ data }) => {
      const b = Buffer.from(data);
      try { const r = JSON.parse(b.subarray(b.indexOf("{")).toString()); if (r.ack && avisos.has(r.ack)) { avisos.get(r.ack)(r.ok); avisos.delete(r.ack); } } catch { /* otro aviso */ }
    };
  });
}
const manda = (tipo, m) => ws.send(Buffer.concat([Buffer.from([tipo]), Buffer.from(JSON.stringify(m))]));
const confirma = (tipo, m) => new Promise((bien, mal) => {      // la última pieza de cada orden pide respuesta
  const n = ++turno; const t = setTimeout(() => { avisos.delete(n); mal(new Error("sin respuesta")); }, 20000);
  avisos.set(n, (ok) => { clearTimeout(t); ok ? bien() : mal(new Error("no llegó al iPhone")); }); manda(tipo, { ...m, ack: n });
});
const ordenes = {
  async toca(x, y) { manda(3, { type: "begin", x, y }); await espera(60); await confirma(3, { type: "end", x, y }); },
  async desliza(x1, y1, x2, y2) {
    manda(3, { type: "begin", x: x1, y: y1 });
    const pasos = 18, t = Date.now();
    for (let i = 1; i <= pasos; i++) {
      await espera(Math.max(0, t + i * 16 - Date.now()));
      manda(3, { type: "move", x: x1 + ((x2 - x1) * i) / pasos, y: y1 + ((y2 - y1) * i) / pasos });
    }
    // Quieto antes de soltar, o la lista sigue por inercia y se salta filas. En un Mac lento, 60 ms no bastaban.
    for (let i = 0; i < 6; i++) { await espera(60); manda(3, { type: "move", x: x2, y: y2 + (i % 2) * 0.0005 }); }
    await confirma(3, { type: "end", x: x2, y: y2 });
  },
  boton: (button) => confirma(4, { button }),
};
for await (const linea of createInterface({ input: process.stdin })) {
  const [que, ...a] = linea.trim().split(" ");
  try { if (!ws) await conecta(); await ordenes[que](...(que === "boton" ? a : a.map(Number))); console.log("ok"); }
  catch (e) { console.log(`mal ${e.message}`); }
}
process.exit(0);
