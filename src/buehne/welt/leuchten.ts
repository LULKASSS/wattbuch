/* Schein und Sonnenstrahlen (Wunsch von Lukas, 31.12.2026). Die Welt wird erst in ein Bild gezeichnet; ihr Deckfeld sagt, was
   von selbst leuchtet: Sonne, Glitzern, Laternen, Glühwürmchen, der Rand der Wolken. Daraus wird ein kleines Bild, das in Stufen
   weicher wird (Schein) und von der Sonne weg verwischt (Strahlen: Was vor ihr steht, wirft einen Schatten hinein). Am Ende
   kommt beides weich zur Welt dazu, nachts und im Tunnel kräftiger. Farben ändert hier nichts, das macht `ton` in stoff.ts.
   Kosten: wenige volle Bilder, alles andere läuft in einem Viertel der Größe und kleiner. */
import * as THREE from 'three';
import { SONNE } from './stoff';
import { smooth } from './rauschen';

/* 0 = nur die Welt, 1 = dazu der Schein, 2 = dazu die Strahlen */
export type Leuchtstufe = 0 | 1 | 2;
const STUFEN = 4, VERT = 'varying vec2 u; void main(){ u=uv; gl_Position=vec4(position.xy,0.,1.); }';
const pass = (frag: string, uniforms: Record<string, { value: unknown }>, plus = false) => new THREE.ShaderMaterial({
  vertexShader: VERT, fragmentShader: 'varying vec2 u; uniform sampler2D bild; uniform vec2 punkt;\n' + frag, uniforms: { bild: { value: null }, punkt: { value: new THREE.Vector2() }, ...uniforms },
  depthTest: false, depthWrite: false, ...(plus ? { transparent: true, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendSrcAlpha: THREE.OneFactor, blendDstAlpha: THREE.OneFactor } : {})
});

/* Wo die Sonne im Bild steht (0…1) und wie stark die Strahlen dort sind: hinter der Kamera 0, am Bildrand läuft es aus */
export function sonneImBild(cam: THREE.PerspectiveCamera, out: { x: number; y: number }): number {
  const l = Math.hypot(SONNE.x, .2, SONNE.z), p = new THREE.Vector4(cam.position.x + SONNE.x / l * 5000, cam.position.y + .2 / l * 5000, cam.position.z + SONNE.z / l * 5000, 1).applyMatrix4(cam.matrixWorldInverse).applyMatrix4(cam.projectionMatrix);
  if (p.w <= 0) { out.x = out.y = .5; return 0; }
  out.x = p.x / p.w * .5 + .5; out.y = p.y / p.w * .5 + .5;
  return 1 - smooth(.55, 1.05, Math.max(Math.abs(out.x - .5), Math.abs(out.y - .5)));
}

export class Leuchten {
  private voll: THREE.WebGLRenderTarget; private klein: THREE.WebGLRenderTarget[] = []; private strahl: THREE.WebGLRenderTarget[] = [];
  private netz: THREE.Mesh; private szene = new THREE.Scene(); private cam = new THREE.Camera(); private wo = { x: .5, y: .5 };
  /* Vier Griffe decken jeden Bildpunkt ab: Kleine Lichter flackern nicht, wenn die Kamera fährt */
  private raus = pass('void main(){ vec3 s=vec3(0.); for(int i=0;i<4;i++){ vec4 c=texture2D(bild,u+punkt*(vec2(float(i%2),float(i/2))*2.-1.)); s+=c.rgb*c.rgb*c.a; } gl_FragColor=vec4(s*.25,1.); }', {});
  private runter = pass('void main(){ vec3 s=texture2D(bild,u).rgb*4.; for(int i=0;i<4;i++) s+=texture2D(bild,u+punkt*(vec2(float(i%2),float(i/2))*2.-1.)).rgb; gl_FragColor=vec4(s*.125,1.); }', {});
  private hoch = pass('uniform float k; void main(){ vec3 s=vec3(0.); for(int i=0;i<4;i++){ vec2 q=vec2(float(i%2),float(i/2))*2.-1.; s+=texture2D(bild,u+punkt*q).rgb*2.; s+=texture2D(bild,u+punkt*(i<2?vec2(q.x*2.,0.):vec2(0.,(float(i)-2.5)*4.))).rgb; } gl_FragColor=vec4(s/12.*k,1.); }', { k: { value: 1 } }, true);
  /* Verwischen zur Sonne hin, zweimal: erst fein, dann in großen Schritten, zusammen 64 Griffe weit */
  private wisch = pass('uniform vec2 sonne; uniform float weit; void main(){ vec2 d=(sonne-u)*weit; vec3 s=vec3(0.); float w=0.; for(int i=0;i<8;i++){ float g=1.-float(i)*.07; s+=texture2D(bild,u+d*float(i)).rgb*g; w+=g; } gl_FragColor=vec4(s/w,1.); }', { sonne: { value: new THREE.Vector2() }, weit: { value: 0 } });
  private ende = pass(`uniform sampler2D schein,strahlen; uniform vec2 k; uniform vec3 farbe;
    float zuf(vec2 p){ return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453); }
    void main(){ vec3 c=texture2D(bild,u).rgb,l=texture2D(schein,u).rgb*k.x; if(k.y>.001){ vec3 s=texture2D(strahlen,u).rgb; l+=farbe*dot(s,vec3(.34))*k.y; }
      l=1.-exp(-l); c=1.-(1.-c)*(1.-l); gl_FragColor=vec4(c+(zuf(gl_FragCoord.xy)-.5)/255.,1.); }`, { schein: { value: null }, strahlen: { value: null }, k: { value: new THREE.Vector2() }, farbe: { value: new THREE.Color() } });

  constructor(private r: THREE.WebGLRenderer) {
    const bild = (x: THREE.RenderTargetOptions) => new THREE.WebGLRenderTarget(4, 4, { generateMipmaps: false, minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter, ...x });
    this.voll = bild({ samples: 4, depthBuffer: true });
    for (let i = 0; i < STUFEN; i++) this.klein.push(bild({ type: THREE.HalfFloatType, depthBuffer: false })); for (let i = 0; i < 2; i++) this.strahl.push(bild({ type: THREE.HalfFloatType, depthBuffer: false }));
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute([-1, -1, 0, 3, -1, 0, -1, 3, 0], 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute([0, 0, 2, 0, 0, 2], 2));
    this.netz = new THREE.Mesh(g, this.ende); this.netz.frustumCulled = false; this.szene.add(this.netz); this.szene.matrixWorldAutoUpdate = false;
  }
  groesse(w: number, h: number) {
    this.voll.setSize(w, h); this.klein.forEach((k, i) => k.setSize(Math.max(2, Math.ceil(w / (4 << i))), Math.max(2, Math.ceil(h / (4 << i))))); for (const s of this.strahl) s.setSize(this.klein[0].width, this.klein[0].height);
  }
  private zug(m: THREE.ShaderMaterial, von: THREE.WebGLRenderTarget, nach: THREE.WebGLRenderTarget | null, weite: number) {
    m.uniforms.bild.value = von.texture; (m.uniforms.punkt.value as THREE.Vector2).set(weite / von.width, weite / von.height); this.netz.material = m; this.r.setRenderTarget(nach); this.r.render(this.szene, this.cam);
  }
  /* hell = wie viel von der Sonne da ist (nachts und im Tunnel 0), farbe = Farbe der Strahlen */
  zeichne(sc: THREE.Scene, cam: THREE.PerspectiveCamera, stufe: Leuchtstufe, hell: number, farbe: THREE.Color) {
    const r = this.r, k = this.klein; r.info.autoReset = false; r.info.reset(); r.autoClear = true; r.setRenderTarget(this.voll); r.render(sc, cam); r.autoClear = false;
    let da = 0;
    if (stufe > 0) {
      this.zug(this.raus, this.voll, k[0], 1);
      da = stufe > 1 ? sonneImBild(cam, this.wo) * hell : 0;
      if (da > .004) { const w = this.wisch.uniforms; (w.sonne.value as THREE.Vector2).set(this.wo.x, this.wo.y); w.weit.value = .88 / 64; this.zug(this.wisch, k[0], this.strahl[0], 1); w.weit.value = .88 / 8; this.zug(this.wisch, this.strahl[0], this.strahl[1], 1); }
      for (let i = 1; i < STUFEN; i++) this.zug(this.runter, k[i - 1], k[i], 1);
      for (let i = STUFEN - 1; i > 0; i--) { this.hoch.uniforms.k.value = 1.05; this.zug(this.hoch, k[i], k[i - 1], .5); }
    }
    const e = this.ende.uniforms; e.schein.value = k[0].texture; e.strahlen.value = this.strahl[1].texture; (e.k.value as THREE.Vector2).set(stufe > 0 ? .42 + .50 * (1 - hell) : 0, da * 6.5); (e.farbe.value as THREE.Color).copy(farbe); this.zug(this.ende, this.voll, null, 1);
  }
  /* Wohin die Welt gezeichnet wird: Stoffe übersetzen sich für dieses Ziel */
  get ziel() { return this.voll; }
}
