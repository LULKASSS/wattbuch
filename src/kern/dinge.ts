/* Liest `dinge.bin`: alle Modelle der Welt (Bäume, Häuser, Tiere, Schilder), gebaut mit apple/scripts/welt.py, dieselbe
   Datei wie am Apple TV. Aufbau: Länge des Kopfes (4 Byte), Kopf als JSON (Stelle und Anzahl je Feld), dann die Felder. */
export interface Dingnetz { pos: Float32Array; nor: Int8Array; farbe: Uint8Array; mal: Uint8Array; idx: Uint16Array }   // mal: Glut, Wiegen im Wind, Fach zum Einfärben
export function liesDinge(b: ArrayBuffer): Record<string, Dingnetz> {
  const n = new DataView(b).getUint32(0, true), k = JSON.parse(new TextDecoder().decode(new Uint8Array(b, 4, n))), ab = 4 + n, out: Record<string, Dingnetz> = {};
  for (const [name, t] of Object.entries<any>(k)) out[name] = {
    pos: new Float32Array(b, ab + t.pos[0], t.pos[1]), nor: new Int8Array(b, ab + t.nor[0], t.nor[1]), farbe: new Uint8Array(b, ab + t.farbe[0], t.farbe[1]),
    mal: new Uint8Array(b, ab + t.mal[0], t.mal[1]), idx: new Uint16Array(b, ab + t.idx[0], t.idx[1])
  };
  return out;
}
