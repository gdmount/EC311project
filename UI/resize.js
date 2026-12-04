function lanczos(x){x=Math.abs(x);if(x>=3)return 0;if(x===0)return 1;const a=Math.PI*x,b=a/3;return Math.sin(a)/a*(Math.sin(b)/b)}
function coeffs(inSize,outSize){
  const scale=inSize/outSize,fs=Math.max(scale,1),support=3*fs,ss=1/fs,P=22,list=[];
  for(let xx=0;xx<outSize;xx++){
    const center=(xx+0.5)*scale;let xmin=Math.trunc(center-support+0.5);if(xmin<0)xmin=0;
    let xmax=Math.trunc(center+support+0.5);if(xmax>inSize)xmax=inSize;xmax-=xmin;
    const k=[];let ww=0;for(let x=0;x<xmax;x++){const w=lanczos((x+xmin-center+0.5)*ss);k.push(w);ww+=w}
    const ki=k.map(w=>{const v=ww!==0?w/ww:w;return v<0?Math.trunc(-0.5+v*(1<<P)):Math.trunc(0.5+v*(1<<P))});
    list.push({xmin,k:ki})}
  return list}
// src: Uint8Array RGB, w x h. returns RGB Uint8Array outW x outH (Pillow Lanczos, 8-bit fixed point)
function pilResize(src,w,h,outW,outH){
  const clip=v=>{v=Math.floor(v/4194304);return v<0?0:v>255?255:v};
  let cur=src,cw=w;
  if(outW!==w){const cs=coeffs(w,outW),t=new Uint8Array(outW*h*3);
    for(let y=0;y<h;y++)for(let xx=0;xx<outW;xx++){const {xmin,k}=cs[xx];
      for(let c=0;c<3;c++){let s=2097152;for(let i=0;i<k.length;i++)s+=src[(y*w+xmin+i)*3+c]*k[i];t[(y*outW+xx)*3+c]=clip(s)}}
    cur=t;cw=outW}
  if(outH!==h){const cs=coeffs(h,outH),t=new Uint8Array(cw*outH*3);
    for(let yy=0;yy<outH;yy++){const {xmin,k}=cs[yy];for(let x=0;x<cw;x++)for(let c=0;c<3;c++){
      let s=2097152;for(let i=0;i<k.length;i++)s+=cur[((xmin+i)*cw+x)*3+c]*k[i];t[(yy*cw+x)*3+c]=clip(s)}}
    cur=t}
  return cur}
if(typeof module!=='undefined')module.exports={pilResize};
