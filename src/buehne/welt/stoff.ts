/* Licht, Himmel und Stoffe der Welt. Alles ist weich und matt wie der Fuchs: eine warme Sonne, blaues Licht von oben, ein
   samtiger Rand und Dunst, der in den Himmel übergeht. Ein Tag dauert 44 Minuten Fahrt: Tag, Abend, Nacht. Dieselben
   Farben und dieselbe Rechnung stehen in apple/Wattbuch/Welt/Stoffe.swift. */
import * as THREE from 'three';
import { smooth } from './rauschen';

export const SONNE = new THREE.Vector3(-.62, .42, -.66).normalize();
interface Zeit { hor: THREE.Color; mit: THREE.Color; zen: THREE.Color; sonne: THREE.Color; oben: THREE.Color; unten: THREE.Color; glanz: THREE.Color }
const F = (h: number, k = 1) => new THREE.Color(h).multiplyScalar(k);
const ZEITEN: Zeit[] = [
  { hor: F(0xEFF6F6), mit: F(0xA9DCF6), zen: F(0x3E97F0), sonne: F(0xFFEBC8, 1.28), oben: F(0xC6D8FF, .62), unten: F(0xF4E3C0, .60), glanz: F(0xFFD9A0, .55) },
  { hor: F(0xFFD08E), mit: F(0xFFAE94), zen: F(0x7F86D6), sonne: F(0xFFC58C, 1.28), oben: F(0xD2C2EE, .60), unten: F(0xF6C8A4, .60), glanz: F(0xFF9850, .80) },
  { hor: F(0x6A7AC4), mit: F(0x3C4A9C), zen: F(0x171E52), sonne: F(0xA9C2FF, .42), oben: F(0x8696EE, .42), unten: F(0x6A68AC, .26), glanz: F(0x9DB4FF, .30) }
];
/* 0 Tag, 1 Abend, 2 Nacht; t = Sekunden der Fahrt */
export function tageslicht(t: number): { abend: number; nacht: number } {
  const u = (t / 2640) % 1; return { abend: smooth(.12, .34, u) * (1 - smooth(.90, 1, u)), nacht: smooth(.42, .56, u) * (1 - smooth(.74, .88, u)) };
}

/* Kachelbares Rauschen: große Flecken, feine Halme, Körnung */
function wiese() {
  const N = 256, px = new Uint8Array(N * N * 4), h = (x: number, y: number, s: number) => { const n = Math.sin(x * 127.1 + y * 311.7 + s * 74.7) * 43758.5453; return n - Math.floor(n); };
  const rausch = (x: number, y: number, p: number, s: number) => { const a = x / N * p, b = y / N * p, i = Math.floor(a), j = Math.floor(b), u = smooth(0, 1, a - i), v = smooth(0, 1, b - j), w = (q: number, r: number) => h((i + q) % p, (j + r) % p, s); return (w(0, 0) * (1 - u) + w(1, 0) * u) * (1 - v) + (w(0, 1) * (1 - u) + w(1, 1) * u) * v; };
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
    const o = (y * N + x) * 4, r = (p: number, s: number) => rausch(x, y, p, s);
    px[o] = 255 * (r(4, 1) * .5 + r(8, 2) * .3 + r(16, 3) * .2); px[o + 1] = 255 * (r(32, 4) * .45 + r(64, 5) * .55); px[o + 2] = 255 * r(128, 6); px[o + 3] = 255;
  }
  const t = new THREE.DataTexture(px, N, N); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.magFilter = THREE.LinearFilter; t.minFilter = THREE.LinearMipmapLinearFilter; t.generateMipmaps = true; t.anisotropy = 4; t.needsUpdate = true; return t;
}

/* Was alle Stoffe teilen: einmal gesetzt, gilt überall */
export const U = {
  uHor: { value: new THREE.Color() }, uMit: { value: new THREE.Color() }, uZen: { value: new THREE.Color() }, uSonne: { value: new THREE.Color() }, uOben: { value: new THREE.Color() }, uUnten: { value: new THREE.Color() }, uGlanz: { value: new THREE.Color() },
  uSonneDir: { value: SONNE }, uZeit: { value: new THREE.Vector4() }, uDunst: { value: new THREE.Vector3(1800, .92, 0) }, uWiese: { value: wiese() }, uSchatten: { value: null as THREE.Texture | null }, uMitte: { value: new THREE.Vector3(0, 0, 0) }
};
export function setzeZeit(abend: number, nacht: number, dunkel: number, uhr: number) {
  const [a, b, c] = ZEITEN;
  for (const [u, k] of [[U.uHor, 'hor'], [U.uMit, 'mit'], [U.uZen, 'zen'], [U.uSonne, 'sonne'], [U.uOben, 'oben'], [U.uUnten, 'unten'], [U.uGlanz, 'glanz']] as [{ value: THREE.Color }, keyof Zeit][]) u.value.copy(a[k]).lerp(b[k], abend).lerp(c[k], nacht);
  U.uZeit.value.set(Math.max(abend * .75, nacht, dunkel), nacht, dunkel, uhr);
}

const KOPF = /* glsl */`
uniform vec3 uHor,uMit,uZen,uSonne,uOben,uUnten,uGlanz,uSonneDir,uMitte; uniform vec4 uZeit; uniform vec3 uDunst; uniform sampler2D uWiese,uSchatten;
vec3 lin(vec3 c){return pow(c,vec3(2.2));}
vec3 himmel(vec3 d){
  float y=max(d.y,0.)+uDunst.z; vec3 c=mix(uHor,uMit,smoothstep(-.03,.085,y)); c=mix(c,uZen,smoothstep(.05,.60,y));
  float s=max(dot(d,normalize(vec3(uSonneDir.x,.20,uSonneDir.z))),0.); return c+uGlanz*(pow(s,5.)*.40+pow(s,48.)*.45);
}
vec3 licht(vec3 n,vec3 v,float schatten){
  float w=smoothstep(-.35,.95,dot(n,uSonneDir))*(1.-schatten); float r=1.-max(dot(n,v),0.);
  return uSonne*w+mix(uUnten,uOben,n.y*.5+.5)*(1.+.7*r*r*r);
}
float schattenAn(vec3 p){ float d=distance(p.xz,uMitte.xz); if(d>150.) return 0.; return texture2D(uSchatten,p.xz/320.).r*(1.-smoothstep(100.,148.,d))*uMitte.y; }
vec3 ton(vec3 c){ c*=1.06; c=mix(c,1.-exp(-c*1.15),.55); return pow(clamp(c,0.,1.),vec3(1./2.2)); }
vec3 fertig(vec3 c,vec3 p){
  vec3 r=p-cameraPosition; float d=length(r); r/=d; float f=uDunst.y*(1.-exp(-pow(d/uDunst.x,1.35)));
  return ton(mix(c,himmel(normalize(vec3(r.x,max(r.y,0.)*.7+.015,r.z))),f));
}`;
const NORMALE = 'vec3 normale(mat4 M,vec3 n){return normalize(mat3(M)*(n/vec3(dot(M[0].xyz,M[0].xyz),dot(M[1].xyz,M[1].xyz),dot(M[2].xyz,M[2].xyz))));}';
const stoff = (vert: string, frag: string, mehr: THREE.ShaderMaterialParameters = {}, uniforms: Record<string, { value: unknown }> = {}) =>
  new THREE.ShaderMaterial({ ...mehr, uniforms: { ...U, ...uniforms }, vertexShader: NORMALE + '\nuniform vec4 uZeit;\n' + vert, fragmentShader: KOPF + '\n' + frag });

/* Modelle aus dinge.bin und gebaute Netze (Tunnel, Brücken): Farbe je Ecke, Fach 1 und 2 färbt die App ein */
export type Dingart = 'fest' | 'wolke';
export function dingStoff(viele: boolean, art: Dingart = 'fest') {
  return stoff(`
    attribute vec4 farbe,mal; varying vec3 vP,vN,vF; varying float vG;
    ${viele ? 'attribute vec3 iA,iB; uniform float uGross;' : 'uniform vec3 uA,uB;'}
    void main(){
      mat4 M=modelMatrix; ${viele ? 'M=modelMatrix*instanceMatrix; vec3 A=iA,B=iB;' : 'vec3 A=uA,B=uB;'}
      vec4 w=M*vec4(position${viele ? '*uGross' : ''},1.); vN=normale(M,normal);
      vec3 o=M[3].xyz; float z=uZeit.w; w.xz+=mal.y*vec2(sin(z*1.5+o.x*.13+w.y*.35)+.5*sin(z*3.1+o.z*.4+w.x),.8*sin(z*1.2+o.z*.17+w.y*.3))*.13;
      float f=mal.z*255.; vF=pow(farbe.rgb*(f>1.5?B:f>.5?A:vec3(1.)),vec3(2.2)); vG=mal.x; vP=w.xyz; gl_Position=projectionMatrix*viewMatrix*w;
    }`, art === 'wolke' ? `
    varying vec3 vP,vN,vF; varying float vG;
    void main(){ vec3 r=normalize(vP-cameraPosition),n=normalize(vN),h=himmel(r); vec3 c=vF*(uSonne*(.35+.65*smoothstep(-.6,.8,dot(n,uSonneDir)))*.75+uOben*.8+uHor*.25); gl_FragColor=vec4(ton(mix(c,h,.14+.34*(1.-smoothstep(.0,.16,r.y)))),1.); }` : `
    varying vec3 vP,vN,vF; varying float vG;
    void main(){ vec3 n=normalize(vN),v=normalize(cameraPosition-vP); vec3 c=vF*licht(n,v,0.); float g=vG>.96?1.:vG*uZeit.x; gl_FragColor=vec4(fertig(mix(c,vF*1.7,g),vP),1.); }`,
    art === 'wolke' ? { depthWrite: true } : {}, viele ? { uGross: { value: 1 } } : { uA: { value: new THREE.Vector3(1, 1, 1) }, uB: { value: new THREE.Vector3(1, 1, 1) } });
}
/* Gelände: Farbe je Ecke, darüber Flecken und feine Halme, die in der Ferne verschwinden */
export const bodenStoff = () => stoff(`
    attribute vec3 farbe; varying vec3 vP,vN,vF;
    void main(){ vec4 w=modelMatrix*vec4(position,1.); vN=normale(modelMatrix,normal); vF=pow(farbe,vec3(2.2)); vP=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; }`, `
    varying vec3 vP,vN,vF;
    void main(){
      vec3 n=normalize(vN),v=normalize(cameraPosition-vP); float d=distance(vP,cameraPosition);
      float a=texture2D(uWiese,vP.xz/170.).r,b=texture2D(uWiese,vP.xz/31.).r,h=texture2D(uWiese,vP.xz/7.3).g;
      float nah=1.-smoothstep(20.,120.,d); vec3 c=vF*(1.+(a-.5)*.34+(b-.5)*.26*(1.-smoothstep(200.,900.,d))+(h-.5)*.42*nah);
      c*=licht(n,v,schattenAn(vP)*.80); gl_FragColor=vec4(fertig(c,vP),1.);
    }`);
/* Straße: heller weicher Belag, runde Mittelstriche, Rand in der Farbe der Steigung */
export const strassenStoff = () => stoff(`
    attribute vec3 bahn; varying vec3 vP,vN,vB;
    void main(){ vec4 w=modelMatrix*vec4(position,1.); vN=normale(modelMatrix,normal); vB=bahn; vP=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; }`, `
    varying vec3 vP,vN,vB; uniform float uZiel;
    void main(){
      vec3 n=normalize(vN),v=normalize(cameraPosition-vP); float q=vB.x,s=vB.y,g=vB.z,aq=abs(q),w=max(fwidth(q),.004),d=distance(vP,cameraPosition);
      float korn=texture2D(uWiese,vP.xz/5.).g,fleck=texture2D(uWiese,vP.xz/43.).r;
      vec3 c=lin(vec3(.60,.575,.605))*(1.+(fleck-.5)*.30+(korn-.5)*.16*(1.-smoothstep(10.,70.,d)));
      c*=1.+.10*exp(-pow((aq-2.1)*1.5,2.));                                          // Fahrspuren etwas heller
      vec3 creme=lin(vec3(1.,.965,.89));
      float m=mod(s,9.)-4.5,strich=1.-smoothstep(.12-w,.12+w,length(vec2(q,max(abs(m)-1.65,0.)*1.0)));
      c=mix(c,creme,strich);
      vec3 bord=mix(creme*.92,lin(vec3(1.,.72,.30)),smoothstep(2.,3.2,g)); bord=mix(bord,lin(vec3(.95,.36,.30)),smoothstep(5.2,6.6,g)); bord=mix(bord,lin(vec3(.47,.74,.93)),smoothstep(-1.8,-3.2,g));
      c=mix(c,bord,smoothstep(4.12-w,4.12+w,aq));
      float z=uZiel+900.-s; if(z>0.&&z<1.6&&aq<4.1){ vec2 k=floor(vec2(q/.8,z/.8)); c=mix(lin(vec3(.24,.20,.28)),creme,mod(k.x+k.y,2.)); }
      c*=licht(n,v,schattenAn(vP)*.78); gl_FragColor=vec4(fertig(c,vP),1.);
    }`, { side: THREE.DoubleSide }, { uZiel: { value: -99 } });
export const wasserStoff = () => stoff(`
    attribute float tiefe; varying vec3 vP; varying float vT; void main(){ vec4 w=modelMatrix*vec4(position,1.); vP=w.xyz; vT=tiefe; gl_Position=projectionMatrix*viewMatrix*w; }`, `
    varying vec3 vP; varying float vT;
    void main(){
      vec3 v=normalize(cameraPosition-vP); float t=uZeit.w; vec2 p=vP.xz;
      float a=texture2D(uWiese,p/21.+vec2(t*.012,t*.007)).r,b=texture2D(uWiese,p/13.-vec2(t*.010,-t*.013)).r,k=smoothstep(.565,.60,(a+b)*.5)*(1.-smoothstep(.60,.64,(a+b)*.5));
      vec3 n=normalize(vec3((a-.5)*.35,1.,(b-.5)*.35)),r=reflect(-v,n); r.y=abs(r.y); float f=pow(1.-max(dot(n,v),0.),3.);
      vec3 c=mix(lin(vec3(.55,.86,.84)),lin(vec3(.22,.60,.70)),vT)*(uSonne*.62+uOben*.9); c=mix(c,himmel(r),.18+.55*f); c+=k*(uSonne+uOben)*.22; c=mix(c,(uSonne+uOben)*.75,(1.-smoothstep(.0,.10,vT+(a-.5)*.10))*.8);
      gl_FragColor=vec4(fertig(c,vP),1.);
    }`, { side: THREE.DoubleSide });
/* Himmel mit Sonne oder Mond, nachts Sterne */
export const himmelStoff = () => stoff('varying vec3 vD; void main(){ vD=position; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }', `
    varying vec3 vD; float zuf(vec3 p){ return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453); }
    void main(){
      vec3 d=normalize(vD),c=himmel(d); float tag=1.-uZeit.y;
      float s=dot(d,normalize(vec3(uSonneDir.x,.20,uSonneDir.z))); c=mix(c,vec3(1.6,1.45,1.15),smoothstep(.9972,.9980,s)*tag);
      if(uZeit.y>.01){
        vec3 md=normalize(vec3(uSonneDir.x,.36,uSonneDir.z)); float m=dot(d,md),m2=dot(d,normalize(md+vec3(.022,.010,.0))); c+=uGlanz*pow(max(m,0.),90.)*.8*uZeit.y; c=mix(c,vec3(1.15,1.12,.98),smoothstep(.99885,.99905,m)*(1.-smoothstep(.99885,.99905,m2)*.85)*uZeit.y);
        vec3 g=d*70.,z=floor(g); float h=zuf(z); if(h>.965){ vec3 o=vec3(zuf(z+1.),zuf(z+2.),zuf(z+3.))*.6+.2; float r=length(g-z-o); c+=vec3(1.,.97,.88)*(1.-smoothstep(.04,.11+.10*zuf(z+5.),r))*uZeit.y*smoothstep(.05,.35,d.y)*(.6+.4*sin(uZeit.w*2.+h*900.)); }
      }
      c+=(zuf(gl_FragCoord.xyz)-.5)/300.; gl_FragColor=vec4(ton(c),1.);
    }`, { side: THREE.BackSide, depthWrite: false, depthTest: false });
/* Figuren mit Haut und Farbbild: dasselbe Licht, dazu ein weicher Glanz */
export const figurStoff = (farbe: THREE.Texture, geist: boolean) => stoff(`
    #include <common>
    #include <skinning_pars_vertex>
    varying vec3 vP,vN; varying vec2 vU;
    void main(){ vU=uv; vec3 objectNormal=normal,transformed=position;
      #ifdef USE_SKINNING
      #include <skinbase_vertex>
      #include <skinnormal_vertex>
      #include <skinning_vertex>
      #endif
      vec4 w=modelMatrix*vec4(transformed,1.); vN=normale(modelMatrix,objectNormal); vP=w.xyz; gl_Position=projectionMatrix*viewMatrix*w; }`, geist ? `
    varying vec3 vP,vN; varying vec2 vU; uniform sampler2D uFarbe;
    void main(){ vec3 n=normalize(vN),v=normalize(cameraPosition-vP); float r=1.-max(dot(n,v),0.),g=dot(texture2D(uFarbe,vU).rgb,vec3(.3,.5,.2)); vec3 c=mix(vec3(.62,.82,1.),vec3(1.),r)*(.55+.6*g)*(1.-uZeit.y*.25); gl_FragColor=vec4(ton(c*1.3),.42+.5*r*r); }` : `
    varying vec3 vP,vN; varying vec2 vU; uniform sampler2D uFarbe;
    void main(){ vec3 n=normalize(vN),v=normalize(cameraPosition-vP),f=texture2D(uFarbe,vU).rgb,h=normalize(v+uSonneDir);
      float hell=1.-uZeit.y*.35; vec3 c=f*(licht(n,v,uZeit.z*.8)*hell+vec3(1.,.92,.82)*.34*max(uZeit.y,uZeit.z)*(.5+.5*max(dot(n,v),0.)))+uSonne*pow(max(dot(n,h),0.),26.)*.10; gl_FragColor=vec4(ton(c*1.06),1.); }`,
    geist ? { transparent: true, depthWrite: false } : {}, { uFarbe: { value: farbe } });
/* Weicher Fleck: Schatten unter Figuren, Lichtkegel, Lichtschein */
export const fleckStoff = (farbe: number, kraft: number, hoch = 1.4, plus = false) => new THREE.ShaderMaterial({ transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: plus ? THREE.AdditiveBlending : THREE.NormalBlending,
  uniforms: { f: { value: new THREE.Color(farbe).convertLinearToSRGB() }, k: { value: kraft } }, vertexShader: `varying vec2 u; void main(){ u=uv*2.-1.; mat4 M=modelMatrix;
#ifdef USE_INSTANCING
 M=M*instanceMatrix;
#endif
 gl_Position=projectionMatrix*viewMatrix*M*vec4(position,1.); }`,
  polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -4,
  fragmentShader: `varying vec2 u; uniform vec3 f; uniform float k; void main(){ gl_FragColor=vec4(f,k*pow(max(0.,1.-length(u)),${hoch.toFixed(2)})); }` });
/* Die leuchtende Linie der Strecke in der Vorschau */
export const linienStoff = () => new THREE.ShaderMaterial({
  transparent: true, depthWrite: false, depthTest: false, side: THREE.DoubleSide,
  uniforms: { breite: { value: 6 }, hub: { value: 2 }, kopf: { value: 0 }, kraft: { value: 1 } },
  vertexShader: 'attribute vec3 quer;attribute float u;uniform float breite;uniform float hub;varying float vu;varying float vq;void main(){vu=u;vq=float(gl_VertexID%2)*2.-1.;vec4 mv=modelViewMatrix*vec4(position,1.);float b=breite*length(mv.xyz);vec3 p=position+quer*b+vec3(0.,hub+b*.5,0.);gl_Position=projectionMatrix*modelViewMatrix*vec4(p,1.);}',
  fragmentShader: 'uniform float kopf;uniform float kraft;varying float vu;varying float vq;void main(){float gez=step(vu,kopf);float spur=gez*exp(-(kopf-vu)*9.);float aus=1.-smoothstep(1.05,1.35,kopf);vec3 c=mix(vec3(1.,.97,.90),vec3(1.,.55,.20),gez*aus*.85);c=mix(c,vec3(1.,.93,.70),spur*aus);float a=(1.-smoothstep(.62,1.,abs(vq)))*(.80+.20*gez*aus);gl_FragColor=vec4(c,a*kraft);}'
});
/* Je Stoff ein Netz, das nie gezeichnet wird und immer bleibt. Verschwindet der letzte Stoff einer Sorte, wirft three.js auch
   sein übersetztes Programm weg, und die nächste Runde übersetzt es neu (gemessen: bis 400 ms Hänger beim Wechsel). */
export function alleStoffe(): THREE.Scene {
  const s = new THREE.Scene(), g = new THREE.BoxGeometry();
  for (const m of [dingStoff(false), bodenStoff(), strassenStoff(), wasserStoff(), linienStoff(), fleckStoff(0, 1, 1.5, true)]) s.add(new THREE.Mesh(g, m));
  for (const m of [dingStoff(true), dingStoff(true, 'wolke'), fleckStoff(0, 1, .8)]) s.add(new THREE.InstancedMesh(g, m, 1));
  return s;
}
