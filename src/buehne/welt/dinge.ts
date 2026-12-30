/* Die Modelle aus dinge.bin auf der Grafikkarte, und Vorräte davon: Jede Sorte wird in einem Zug gezeichnet, egal wie oft
   sie dasteht. Nah am Fahrer das feine Modell, weiter weg das einfache (`_fern`). */
import * as THREE from 'three';
import { liesDinge } from '../../kern/dinge';
import { dingStoff, type Dingart } from './stoff';
import type { RGB } from './netz';
import type { Schattenart } from './schatten';
import url from './dinge.bin?url';

let geladen: Promise<Record<string, THREE.BufferGeometry>> | null = null;
export const dinge = () => geladen ??= fetch(url).then(r => r.arrayBuffer()).then(b => Object.fromEntries(Object.entries(liesDinge(b)).map(([n, t]) => {
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(t.pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(t.nor, 4, true)); g.setAttribute('farbe', new THREE.BufferAttribute(t.farbe, 4, true)); g.setAttribute('mal', new THREE.BufferAttribute(t.mal, 4, true)); g.setIndex(new THREE.BufferAttribute(t.idx, 1)); g.computeBoundingSphere(); return [n, g];
})));

/* Ein Ding, das irgendwo steht: Sorte, Lage, zwei Farben, wie weit man es sieht, sein Schatten (Höhe, halbe Breite, Form) */
export interface Satz { t: string; m: Float32Array; a: RGB; b: RGB; weit: number; sch?: [number, number, Schattenart] }
export const WEISS: RGB = [1, 1, 1];
/* Lage aus Ort, Blickrichtung in der Ebene (das Modell schaut nach +z) und Größe */
export function lage(x: number, y: number, z: number, fx: number, fz: number, g = 1, gy = g): Float32Array {
  const l = Math.hypot(fx, fz) || 1, a = fx / l, b = fz / l; return new Float32Array([b * g, 0, -a * g, 0, 0, gy, 0, 0, a * g, 0, b * g, 0, x, y, z, 1]);
}

class Vorrat {
  mesh: THREE.InstancedMesh; private n = 0; private a!: THREE.InstancedBufferAttribute; private b!: THREE.InstancedBufferAttribute; private platz = 0;
  constructor(private geo: THREE.BufferGeometry, private mat: THREE.Material, private group: THREE.Group) { this.mesh = this.neu(32); }
  private neu(platz: number) {
    const g = new THREE.BufferGeometry(); for (const [n, x] of Object.entries(this.geo.attributes)) g.setAttribute(n, x); g.setIndex(this.geo.index);
    const alt = this.mesh, a = this.a, b = this.b; this.platz = platz; this.a = new THREE.InstancedBufferAttribute(new Float32Array(platz * 3), 3); this.b = new THREE.InstancedBufferAttribute(new Float32Array(platz * 3), 3); g.setAttribute('iA', this.a); g.setAttribute('iB', this.b);
    const m = new THREE.InstancedMesh(g, this.mat, platz); m.frustumCulled = false; m.matrixAutoUpdate = false; m.instanceMatrix.setUsage(THREE.DynamicDrawUsage); this.a.setUsage(THREE.DynamicDrawUsage); this.b.setUsage(THREE.DynamicDrawUsage);
    if (alt) { m.instanceMatrix.array.set(alt.instanceMatrix.array); this.a.array.set(a.array); this.b.array.set(b.array); this.group.remove(alt); alt.dispose(); }
    this.group.add(m); return this.mesh = m;
  }
  leer() { this.n = 0; }
  dazu(s: Satz) { if (this.n === this.platz) this.neu(this.platz * 2); const i = this.n++; this.mesh.instanceMatrix.array.set(s.m, i * 16); this.a.array.set(s.a, i * 3); this.b.array.set(s.b, i * 3); }
  fertig() { const m = this.mesh; m.count = this.n; m.visible = this.n > 0; if (this.n) { m.instanceMatrix.needsUpdate = true; this.a.needsUpdate = true; this.b.needsUpdate = true; } }
  weg() { this.group.remove(this.mesh); this.mesh.dispose(); }
}
export class Vorraete {
  readonly group = new THREE.Group(); private v = new Map<string, Vorrat>(); private mat: THREE.ShaderMaterial;
  constructor(private netze: Record<string, THREE.BufferGeometry>, art: Dingart = 'fest') { this.mat = dingStoff(true, art); }
  /* 0…1: alles wächst aus dem Boden (Lobby zu Fahrt) */
  set gross(g: number) { this.mat.uniforms.uGross.value = g; }
  beginne() { for (const v of this.v.values()) v.leer(); }
  dazu(s: Satz, t = s.t) { let v = this.v.get(t); if (!v) { const g = this.netze[t]; if (!g) return; this.v.set(t, v = new Vorrat(g, this.mat, this.group)); } v.dazu(s); }
  fertig() { for (const v of this.v.values()) v.fertig(); }
  hat(t: string) { return !!this.netze[t]; }
  dispose() { for (const v of this.v.values()) v.weg(); this.mat.dispose(); }
}
