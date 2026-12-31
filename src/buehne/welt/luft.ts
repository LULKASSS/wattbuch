/* Was in der Luft liegt (Wunsch von Lukas, 31.12.2026): Pollen, die gegen die Sonne aufleuchten, Blätter im Wind, die sich
   ab und zu zu einem Wirbel sammeln, und Fahrtwind, wenn es schnell wird. Jedes Teilchen hat nur vier gewürfelte Zahlen, wo es
   gerade ist, rechnet die Grafikkarte aus der Uhr. Die Wolke wandert mit der Kamera mit: Wer hinten hinausfällt, kommt vorn
   wieder herein, steht aber fest in der Welt, solange man ihn sieht. Reines Bild; im Tunnel ist nichts, in der Pause legt sich
   der Fahrtwind. */
import * as THREE from 'three';
import { DAZU, DURCH, stoff } from './stoff';
import { rng } from './rauschen';

/* Kante des Kastens, in dem Pollen und Blätter schweben (Meter: quer, hoch, längs) */
const POLLEN = 520, BLAETTER = 84, WIND = 70, KASTEN = 'vec3(46.,15.,46.)';
const klemme = (x: number) => Math.min(1, Math.max(0, x));
/* Ab 27 km/h spürt man den Wind, ab 54 ist er voll da */
export const windstaerke = (v: number) => klemme((v - 7.5) / 7.5);

/* Gemeinsam: Zufall je Teilchen, Uhr, Mitte des Kastens (ein Stück vor der Kamera) */
const KOPF = `attribute vec4 wuerfel; uniform float uLuft,uKraft; uniform vec3 uVor,uSonneDir;
  vec3 imKasten(vec3 p){ vec3 k=${KASTEN},m=cameraPosition+uVor; return mod(p-m+k*.5,k)-k*.5+m; }
  float amRand(vec3 p){ vec3 q=abs(p-cameraPosition-uVor)/(${KASTEN}*.5); return 1.-smoothstep(.72,1.,max(q.x,max(q.y,q.z))); }\n`;

function pollen() {
  return stoff(KOPF + `varying vec2 vU; varying float vA;
    void main(){
      float a=wuerfel.w*6.283,t=uLuft; vec3 p=imKasten(wuerfel.xyz*${KASTEN}+t*vec3(.55,.10,.35)+vec3(sin(t*.7+a),sin(t*.9+a*3.)*.6,cos(t*.6+a*2.))*.55);
      vec4 m=viewMatrix*vec4(p,1.); float d=-m.z; vec3 r=normalize(p-cameraPosition),s=normalize(vec3(uSonneDir.x,.20,uSonneDir.z)); float g=max(dot(r,s),0.);
      vA=uKraft*amRand(p)*smoothstep(1.2,4.,d)*(.10+.90*g*g*g)*(.6+.4*sin(t*(1.+wuerfel.w)+a*5.)); float gr=.012+.050*wuerfel.w*wuerfel.w*wuerfel.w; gr=max(gr,d*.0021);
      vU=position.xy; m.xy+=position.xy*gr; gl_Position=projectionMatrix*m; }`, `
    varying vec2 vU; varying float vA;
    void main(){ float r=length(vU),a=(1.-smoothstep(.0,1.,r))*vA; if(a<.004) discard; gl_FragColor=vec4(ton(vec3(1.7,1.12,.42)*(.4+.6*uSonne)),a*.85); }`,
    { ...DURCH, blendSrcAlpha: THREE.OneFactor, depthWrite: false }, { uKraft: { value: 0 }, uVor: { value: new THREE.Vector3() }, uLuft: { value: 0 } });
}
function blaetter() {
  return stoff(KOPF + `varying vec2 vU; varying vec3 vP,vN,vF;
    void main(){
      float a=wuerfel.w*6.283,t=uLuft,boe=.6+.4*sin(t*.21); vec3 p;
      if(wuerfel.w<.45){   /* Wirbel: ein Dutzend Blätter dreht sich um eine Achse und steigt */
        float w=floor(wuerfel.w*6.67),h=fract(wuerfel.y+t*.10),b=t*(2.3+wuerfel.x)+wuerfel.z*6.283; vec3 o=imKasten(vec3(w*17.+t*1.3,0.,w*29.+t*.9)); o.y=cameraPosition.y-2.6;
        p=o+vec3(cos(b)*(.5+h*1.5),h*4.6,sin(b)*(.5+h*1.5)); }
      else p=imKasten(wuerfel.xyz*${KASTEN}+t*vec3(2.1,-.42,1.4)+vec3(sin(t*1.1+a)*1.3,sin(t*1.9+a*2.)*.45,cos(t*.9+a*3.)*1.3)*boe);
      float x=t*(1.6+wuerfel.x*2.4)+a,y=t*(1.1+wuerfel.z*1.8)+a*2.; mat3 A=mat3(cos(x),sin(x),0.,-sin(x),cos(x),0.,0.,0.,1.),B=mat3(1.,0.,0.,0.,cos(y),sin(y),0.,-sin(y),cos(y));
      float gr=(.055+.05*wuerfel.x)*uKraft*smoothstep(0.,.25,amRand(p))*smoothstep(1.5,3.,distance(p,cameraPosition)); vec3 q=vec3(position.x,position.y*.58,.30*position.x*position.x);
      vU=position.xy; vP=p+A*B*q*gr; vN=normalize(A*B*vec3(-.6*position.x,0.,1.)); vF=wuerfel.z<.34?vec3(.88,.34,.12):wuerfel.z<.67?vec3(.93,.58,.13):vec3(.62,.60,.16); gl_Position=projectionMatrix*viewMatrix*vec4(vP,1.); }`, `
    varying vec2 vU; varying vec3 vP,vN,vF;
    void main(){ float b=abs(vU.y)+vU.x*vU.x*.95; if(b>.95) discard; vec3 v=normalize(cameraPosition-vP),n=normalize(vN); if(dot(n,v)<0.) n=-n; vec3 c=vF*licht(n,v,uZeit.z)*(1.-.18*smoothstep(.10,.0,abs(vU.y))); gl_FragColor=vec4(fertig(c,vP),0.); }`,
    { side: THREE.DoubleSide }, { uKraft: { value: 0 }, uVor: { value: new THREE.Vector3() }, uLuft: { value: 0 } });
}
/* Fahrtwind: weiche Striche im Blickfeld, die vorbeiziehen; die Mitte bleibt frei, dort fährt der Fuchs */
function fahrtwind() {
  return stoff(KOPF + `uniform float uWeg,uLang; varying vec2 vU; varying float vA;
    void main(){ float z=-64.+mod(wuerfel.z*64.+uWeg*(1.+.5*wuerfel.w),66.),a=wuerfel.x*6.283,r=4.2+wuerfel.y*10.; vec3 p=vec3(cos(a)*r*1.35,sin(a)*r*.8+1.2,z-position.x*uLang*(.6+wuerfel.w));
      vU=position.xy; vA=uKraft*(.35+.65*wuerfel.w)*smoothstep(-64.,-38.,z)*(1.-smoothstep(-7.,-2.,z)); vec2 q=normalize(vec2(-p.y,p.x)); p.xy+=q*position.y*(.07+.12*wuerfel.y); gl_Position=projectionMatrix*vec4(p,1.); }`, `
    varying vec2 vU; varying float vA; void main(){ float q=1.-abs(vU.y),a=(1.-vU.x*vU.x)*q*q*vA; if(a<.004) discard; gl_FragColor=vec4(ton(uSonne*.6+uOben*.9),a*.34); }`,
    { ...DAZU, depthWrite: false, side: THREE.DoubleSide }, { uKraft: { value: 0 }, uVor: { value: new THREE.Vector3() }, uLuft: { value: 0 }, uWeg: { value: 0 }, uLang: { value: 1 } });
}

export interface Luftlage { v: number; faehrt: boolean; pause: boolean; nacht: number; dunkel: number; hoch: number }
export class Luft {
  readonly group = new THREE.Group(); private p = pollen(); private b = blaetter(); private w = fahrtwind(); private netze: THREE.Mesh[] = []; private vor = new THREE.Vector3();
  constructor() {
    const r = rng(11), quad = new THREE.PlaneGeometry(2, 2);
    [[this.p, POLLEN], [this.b, BLAETTER], [this.w, WIND]].forEach(([m, n], i) => {
      const g = new THREE.InstancedBufferGeometry(), z = new Float32Array(n as number * 4); g.setAttribute('position', quad.attributes.position); g.setIndex(quad.index); for (let j = 0; j < z.length; j++) z[j] = r();
      g.setAttribute('wuerfel', new THREE.InstancedBufferAttribute(z, 4)); g.instanceCount = n as number; const e = new THREE.Mesh(g, m as THREE.ShaderMaterial); e.frustumCulled = false; e.matrixAutoUpdate = false; e.renderOrder = [7, 0, 6][i]; this.netze.push(e); this.group.add(e);
    });
  }
  /* hoch = 1 in der Fahrt, 0 in der Vorschau (von oben sähe man nur Krümel) */
  update(dt: number, cam: THREE.Camera, l: Luftlage) {
    cam.getWorldDirection(this.vor); this.vor.y = 0; this.vor.normalize().multiplyScalar(19).setY(2.2); const weich = 1 - Math.exp(-dt * 2.5), frei = 1 - l.dunkel, wind = l.faehrt ? windstaerke(l.v) : 0;
    const ziel = [l.hoch * frei * (1 - l.nacht * .85), l.hoch * frei * (1 - l.nacht), wind * frei * (1 - l.nacht * .55) * .8];
    [this.p, this.b, this.w].forEach((m, i) => { const u = m.uniforms; u.uKraft.value += (ziel[i] - u.uKraft.value) * weich; u.uLuft.value += dt * (l.pause ? .25 : 1); (u.uVor.value as THREE.Vector3).copy(this.vor); this.netze[i].visible = u.uKraft.value > .01; });
    this.w.uniforms.uWeg.value += (l.faehrt ? l.v : 0) * dt * 1.7; this.w.uniforms.uLang.value = 1.2 + l.v * .22;
  }
  /* Zahlen für Tests */
  get kraft() { return [this.p, this.b, this.w].map(m => m.uniforms.uKraft.value as number); }
}
