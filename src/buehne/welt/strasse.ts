/* Straße der Welt: Belag mit runder Kante, Rand in der Farbe der Steigung, dazu die Leuchtlinie, die in der Lobby die
   Strecke nachzeichnet. In Stücken, damit nur gezeichnet wird, was zu sehen ist. */
import * as THREE from 'three';
import { AUSLAUF, rund, type Kurve } from '../../kern/kurve';
import { strassenStoff } from './stoff';

export const HALB = 4.3;
/* Querschnitt: Meter von der Mitte, Höhe, Neigung der Kante */
const QUER: [number, number, number][] = [[-5.05, -.42, -1], [-4.86, .02, -.9], [-4.55, .125, -.25], [-4.12, .12, 0], [4.12, .12, 0], [4.55, .125, .25], [4.86, .02, .9], [5.05, -.42, 1]];

export class Strasse {
  readonly group = new THREE.Group();
  private linie: THREE.ShaderMaterial; private belag = strassenStoff(); private lange: THREE.Mesh;

  constructor(k: Kurve, ziel: number) {
    const n = k.n, S = QUER.length, STUECK = 160, aus = rund(k) ? 0 : AUSLAUF, m1 = n - 1; this.belag.uniforms.uZiel.value = ziel;
    for (let ab = -aus; ab < m1 + aus; ab += STUECK) {
      const m = Math.min(STUECK, m1 + aus - ab) + 1, pos = new Float32Array(m * S * 3), nor = new Float32Array(m * S * 3), bahn = new Float32Array(m * S * 3), idx: number[] = [];
      for (let q = 0; q < m; q++) {
        const e = ab + q, i = Math.min(m1, Math.max(0, e)), weiter = (e - i) * k.ds, nx = -k.tz[i], nz = k.tx[i], x = k.x[i] + k.tx[i] * weiter, z = k.z[i] + k.tz[i] * weiter, a = Math.max(0, i - 3), b = Math.min(m1, i + 3), steig = (k.y[b] - k.y[a]) / ((b - a) * k.len / m1) * 100;
        QUER.forEach(([w, h, c], j) => {
          const o = (q * S + j) * 3; pos[o] = x + nx * w; pos[o + 1] = k.y[i] + h; pos[o + 2] = z + nz * w; nor[o] = nx * c; nor[o + 1] = 1 - Math.abs(c) * .5; nor[o + 2] = nz * c; bahn[o] = w; bahn[o + 1] = e / m1 * k.len + 900; bahn[o + 2] = steig;
          if (q < m - 1 && j < S - 1) { const v = q * S + j; idx.push(v, v + 1, v + S, v + 1, v + S + 1, v + S); }
        });
      }
      const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(nor, 3)); g.setAttribute('bahn', new THREE.BufferAttribute(bahn, 3)); g.setIndex(idx); g.computeBoundingSphere();
      const e = new THREE.Mesh(g, this.belag); e.matrixAutoUpdate = false; this.group.add(e);
    }
    /* Leuchtlinie: Breite kommt aus der Kameraentfernung, damit sie von weit oben sichtbar bleibt */
    const lp = new Float32Array(n * 6), lq = new Float32Array(n * 6), lu = new Float32Array(n * 2), idx = new Uint32Array((n - 1) * 6);
    for (let i = 0; i < n; i++) {
      const nx = -k.tz[i], nz = k.tx[i];
      lp.set([k.x[i], k.y[i], k.z[i], k.x[i], k.y[i], k.z[i]], i * 6); lq.set([-nx, 0, -nz, nx, 0, nz], i * 6); lu.set([i / (n - 1), i / (n - 1)], i * 2);
      if (i < n - 1) { const a = i * 2; idx.set([a, a + 1, a + 2, a + 1, a + 3, a + 2], i * 6); }
    }
    const lg = new THREE.BufferGeometry();
    lg.setAttribute('position', new THREE.BufferAttribute(lp, 3)); lg.setAttribute('quer', new THREE.BufferAttribute(lq, 3)); lg.setAttribute('u', new THREE.BufferAttribute(lu, 1)); lg.setIndex(new THREE.BufferAttribute(idx, 1));
    this.linie = new THREE.ShaderMaterial({
      transparent: true, depthWrite: false, depthTest: false, side: THREE.DoubleSide,
      uniforms: { breite: { value: 6 }, hub: { value: 2 }, kopf: { value: 0 }, kraft: { value: 1 } },
      vertexShader: 'attribute vec3 quer;attribute float u;uniform float breite;uniform float hub;varying float vu;varying float vq;void main(){vu=u;vq=float(gl_VertexID%2)*2.-1.;vec4 mv=modelViewMatrix*vec4(position,1.);float b=breite*length(mv.xyz);vec3 p=position+quer*b+vec3(0.,hub+b*.5,0.);gl_Position=projectionMatrix*modelViewMatrix*vec4(p,1.);}',
      fragmentShader: 'uniform float kopf;uniform float kraft;varying float vu;varying float vq;void main(){float gez=step(vu,kopf);float spur=gez*exp(-(kopf-vu)*9.);float aus=1.-smoothstep(1.05,1.35,kopf);vec3 c=mix(vec3(1.,.97,.90),vec3(1.,.55,.20),gez*aus*.85);c=mix(c,vec3(1.,.93,.70),spur*aus);float a=(1.-smoothstep(.62,1.,abs(vq)))*(.80+.20*gez*aus);gl_FragColor=vec4(c,a*kraft);}'
    });
    const l = this.lange = new THREE.Mesh(lg, this.linie); l.frustumCulled = false; l.renderOrder = 5; this.group.add(l);
  }
  /* kopf 0…1,35: wie weit die Linie gezeichnet ist; kraft 0…1: Deckkraft; breite in m */
  leuchte(kopf: number, kraft: number, breite: number) { const u = this.linie.uniforms; u.kopf.value = kopf; u.kraft.value = kraft; u.breite.value = breite; u.hub.value = 1; this.lange.visible = kraft > .01; }
  dispose() { this.group.traverse(o => { const g = (o as THREE.Mesh).geometry; if (g) g.dispose(); }); this.belag.dispose(); this.linie.dispose(); }
}
