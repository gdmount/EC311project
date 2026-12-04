function b64(s,T){const bin=atob(s),u=new Uint8Array(bin.length);for(let i=0;i<bin.length;i++)u[i]=bin.charCodeAt(i);return new T(u.buffer)}
function loadModel(d){const m={shifts:d.shifts,ch:d.chans,w:[],b:[]};for(let i=0;i<4;i++){m.w.push(b64(d['w'+i],Int8Array));m.b.push(b64(d['b'+i],Int32Array))}m.wf=b64(d.wf,Int8Array);m.bf=b64(d.bf,Int32Array);return m}
// integer twin: same math as code/character_model.py layers()
function twinInput(px){const S=56,x=new Int32Array(3*S*S);
  for(let i=0;i<S*S;i++){const p=px[i],r=p>>11,g=(p>>5)&63,b=p&31;x[i]=(r<<2)|(r>>3);x[S*S+i]=(g<<1)|(g>>5);x[2*S*S+i]=(b<<2)|(b>>3)}return x}
function twinLayer(x,S,C,L,m){
  const O=m.ch[L+1],w=m.w[L],bs=m.b[L],sh=m.shifts[L],N=S-2,y=new Int32Array(O*N*N);
  for(let o=0;o<O;o++)for(let r=0;r<N;r++)for(let c=0;c<N;c++){
    let s=0;for(let k=0;k<C;k++){const xb=k*S*S,wb=(o*C+k)*9;
      for(let i=0;i<3;i++){const row=xb+(r+i)*S+c,wi=wb+i*3;s+=x[row]*w[wi]+x[row+1]*w[wi+1]+x[row+2]*w[wi+2]}}
    const v=(s+bs[o])>>sh;y[(o*N+r)*N+c]=v<0?0:v>127?127:v}
  if(L===3)return [y,N,O];
  const H=N>>1,p=new Int32Array(O*H*H);
  for(let k=0;k<O;k++)for(let r=0;r<H;r++)for(let c=0;c<H;c++){const a=k*N*N+2*r*N+2*c;p[(k*H+r)*H+c]=Math.max(y[a],y[a+1],y[a+N],y[a+N+1])}
  return [p,H,O]}
function twinFC(x,m){const F=x.length,K=m.bf.length,out=new Array(K);
  for(let k=0;k<K;k++){let s=m.bf[k];for(let n=0;n<F;n++)s+=m.wf[k*F+n]*x[n];out[k]=s}return out}
function twinScores(px,m){let x=twinInput(px),S=56,C=3;for(let L=0;L<4;L++)[x,S,C]=twinLayer(x,S,C,L,m);return twinFC(x,m)}
if(typeof module!=='undefined')module.exports={loadModel,twinScores};
