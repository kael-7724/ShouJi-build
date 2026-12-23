// 画图引擎：把一小段文字（或 SVG、流程图）变成一组线条和标注。只做计算，不碰页面，网页和 App 共用
// 输出坐标：1 = 一个字宽，y 向下。线条 {p:[[x,y]…], c:'l' 直线|'c' 曲线|'o' 闭合圆, w 粗细, col}；文字 {t, x, y, h 左右对齐 0…1, v 有几成在锚点下方 0…1, z 大小, col}
(function(G){
'use strict';
const PI=Math.PI,D=PI/180,fin=Number.isFinite,hyp=Math.hypot;
class Oops extends Error{}
const bad=m=>{throw new Oops(m)};
// ---------- 算式 ----------
const FN={sin:Math.sin,cos:Math.cos,tan:Math.tan,cot:x=>1/Math.tan(x),sec:x=>1/Math.cos(x),csc:x=>1/Math.sin(x),asin:Math.asin,acos:Math.acos,atan:Math.atan,arcsin:Math.asin,arccos:Math.acos,arctan:Math.atan,atan2:Math.atan2,sinh:Math.sinh,cosh:Math.cosh,tanh:Math.tanh,exp:Math.exp,ln:Math.log,log:Math.log10,lg:Math.log10,log2:Math.log2,sqrt:Math.sqrt,cbrt:Math.cbrt,abs:Math.abs,sign:Math.sign,floor:Math.floor,ceil:Math.ceil,round:Math.round,min:Math.min,max:Math.max,mod:(a,b)=>((a%b)+b)%b,
 u:x=>x>=0?1:0,step:x=>x>=0?1:0,rect:x=>Math.abs(x)<=.5?1:0,tri:x=>Math.max(0,1-Math.abs(x)),sinc:x=>x?Math.sin(x)/x:1,gauss:x=>Math.exp(-x*x/2)/Math.sqrt(2*PI),square:x=>Math.sin(x)>=0?1:-1,saw:x=>2*(x/2/PI-Math.floor(x/2/PI+.5)),rad:x=>x*D,deg:x=>x/D,
 gamma(x){if(x<.5)return PI/(Math.sin(PI*x)*FN.gamma(1-x));x--;const g=[676.5203681218851,-1259.1392167224028,771.3234287776531,-176.6150291621406,12.507343278686905,-.13857109526572012,9.984369578019572e-6,1.5056327351493116e-7];let a=.9999999999998099;g.forEach((v,i)=>a+=v/(x+i+1));const t=x+7.5;return Math.sqrt(2*PI)*t**(x+.5)*Math.exp(-t)*a},
 fact:x=>FN.gamma(x+1),erf(x){const t=1/(1+.3275911*Math.abs(x)),y=1-(((((1.061405429*t-1.453152027)*t)+1.421413741)*t-.284496736)*t+.254829592)*t*Math.exp(-x*x);return x<0?-y:y},
 bessel(n,x){let s=0;const m=200;for(let i=0;i<m;i++){const t=PI*(i+.5)/m;s+=Math.cos(n*t-x*Math.sin(t))}return s/m},
 iff:(c,a,b)=>c?a:b,
 polar:(r,a)=>[r*Math.cos(a*D),r*Math.sin(a*D)],mid:(a,b)=>lerp(a,b,.5),lerp:(a,b,t)=>lerp(a,b,t),dist:(a,b)=>hyp(...a.map((v,i)=>v-b[i])),rot:(p,a,c=[0,0])=>{const x=p[0]-c[0],y=p[1]-c[1],k=Math.cos(a*D),s=Math.sin(a*D);return[c[0]+x*k-y*s,c[1]+x*s+y*k]},
 cross:(a,b,c,d)=>{const r=[b[0]-a[0],b[1]-a[1]],s=[d[0]-c[0],d[1]-c[1]],q=r[0]*s[1]-r[1]*s[0];if(!q)bad('两条线平行，没有交点');const t=((c[0]-a[0])*s[1]-(c[1]-a[1])*s[0])/q;return[a[0]+r[0]*t,a[1]+r[1]*t]}};
const CONST={pi:PI,'π':PI,e:Math.E,tau:2*PI,inf:Infinity,true:1,false:0};
const lerp=(a,b,t)=>Array.isArray(a)?a.map((v,i)=>v+(b[i]-v)*t):a+(b-a)*t;
const NORM=s=>s.replace(/[“”]/g,'"').split('"').map((q,i)=>i%2?q:NORM1(q)).join('"');
const NORM1=s=>s.replace(/[（）]/g,c=>c=='（'?'(':')').replace(/，/g,',').replace(/[−–]/g,'-').replace(/[×·]/g,'*').replace(/÷/g,'/').replace(/²/g,'^2').replace(/³/g,'^3').replace(/：/g,':').replace(/＝/g,'=').replace(/→/g,'->').replace(/√/g,'sqrt').replace(/\\(sin|cos|tan|ln|log|exp|sqrt|pi|omega|theta)\b/g,'$1');
const lex=s=>{const o=[],re=/\s*(?:(\d+\.?\d*(?:e[+-]?\d+)?|\.\d+)|([A-Za-z_\u0370-\u03ff\u4e00-\u9fff][\w\u0370-\u03ff\u4e00-\u9fff]*'*)|("[^"]*")|(<=|>=|==|!=|&&|\|\||[-+*\/^(),<>.?:!%\[\]]))/y;let m;while(re.lastIndex<s.length){const at=re.lastIndex;m=re.exec(s);if(!m){if(!s.slice(at).trim())break;bad('看不懂 “'+s.slice(at).trim().slice(0,12)+'”')}o.push(m[1]!=null?{n:+m[1]}:m[2]?{i:m[2]}:m[3]?{s:m[3].slice(1,-1)}:{o:m[4]})}return o};
const num2=(a,b,f)=>{if(Array.isArray(a)||Array.isArray(b)){if(a?.c&&!Array.isArray(a))a=a.c;if(b?.c&&!Array.isArray(b))b=b.c;const A=Array.isArray(a),B=Array.isArray(b);return(A?a:b).map((_,i)=>f(A?a[i]:a,B?b[i]:b))}if(a&&a.c)return num2(a.c,b,f);if(b&&b.c)return num2(a,b.c,f);return f(a,b)};
const memo=new Map();
// 返回 env=>值
function expr(src){let f=memo.get(src);if(f)return f;const t=lex(NORM(src));let i=0;const is=o=>t[i]?.o==o,eat=o=>is(o)?(i++,1):0,need=o=>eat(o)||bad(`“${src}” 少了 ${o}`);
 const tern=()=>{const c=or();if(eat('?')){const a=tern();need(':');const b=tern();return e=>c(e)?a(e):b(e)}return c},
 or=()=>{let a=and();while(eat('||')){const b=and(),p=a;a=e=>p(e)||b(e)}return a},and=()=>{let a=cmp();while(eat('&&')){const b=cmp(),p=a;a=e=>p(e)&&b(e)}return a},
 cmp=()=>{let a=sum();const o=t[i]?.o;if(['<','>','<=','>=','==','!='].includes(o)){i++;const b=sum();let r=e=>({'<':(x,y)=>x<y,'>':(x,y)=>x>y,'<=':(x,y)=>x<=y,'>=':(x,y)=>x>=y,'==':(x,y)=>x==y,'!=':(x,y)=>x!=y}[o](a(e),b(e))?1:0);const q=t[i]?.o;if(q=='<'||q=='<='||q=='>'||q=='>='){i++;const c=sum();return e=>{const y=b(e),z=c(e);return r(e)&&(q[0]=='<'?(q[1]?y<=z:y<z):(q[1]?y>=z:y>z))?1:0}}return r}return a},
 sum=()=>{let a=mul();for(;;){if(eat('+')){const b=mul(),p=a;a=e=>num2(p(e),b(e),(x,y)=>x+y)}else if(eat('-')){const b=mul(),p=a;a=e=>num2(p(e),b(e),(x,y)=>x-y)}else return a}},
 mul=()=>{let a=una();for(;;){if(eat('*')){const b=una(),p=a;a=e=>num2(p(e),b(e),(x,y)=>x*y)}else if(eat('/')){const b=una(),p=a;a=e=>num2(p(e),b(e),(x,y)=>x/y)}else if(eat('%')){const b=una(),p=a;a=e=>FN.mod(p(e),b(e))}else if(t[i]&&(t[i].n!=null||t[i].i||is('('))){const b=pow(),p=a;a=e=>num2(p(e),b(e),(x,y)=>x*y)}else return a}},
 una=()=>{if(eat('-')){const a=una();return e=>num2(a(e),-1,(x,y)=>x*y)}if(eat('+'))return una();if(eat('!')){const a=una();return e=>a(e)?0:1}return pow()},
 pow=()=>{const a=post();if(eat('^')){const b=una();return e=>{const x=a(e),y=b(e);if(x<0&&y%1){const q=1/y;if(Math.abs(q-Math.round(q))<1e-9&&Math.round(q)%2)return-Math.pow(-x,y)}return Math.pow(x,y)}}return a},
 post=()=>{let a=atom();while(is('.')&&t[i+1]?.i){const k=t[i+1].i;i+=2;const p=a;a=e=>{const v=p(e);if(Array.isArray(v)){const j={x:0,y:1,z:2}[k];return j==null?bad(`点没有 .${k}`):v[j]}if(!v||!v.at)bad(`“.${k}” 前面不是图形`);const q=v.at[k];if(q==null)bad(`这个图形没有接点 “${k}”，有：${Object.keys(v.at).join(' ')}`);return q}}return a},
 atom=()=>{const k=t[i++];if(!k)bad(`“${src}” 没写完`);if(k.n!=null)return()=>k.n;if(k.s!=null)return()=>k.s;
  if(k.o=='('){const L=[tern()];while(eat(','))L.push(tern());need(')');return L.length<2?L[0]:e=>L.map(f=>f(e))}
  if(k.o=='['){const L=[];if(!is(']')){L.push(tern());while(eat(','))L.push(tern())}need(']');return e=>L.map(f=>f(e))}
  if(k.i){const n=k.i;if(is('(')&&(n in FN||true)){const j=i;return call(n,j)}return e=>n in e?e[n]:n in CONST?CONST[n]:bad(`没见过 “${n}”`)}bad(`“${src}” 里的 ${k.o} 放错了地方`)},
 call=(n,j)=>{i=j+1;const L=[];if(!is(')')){L.push(tern());while(eat(','))L.push(tern())}need(')');return e=>{const f=typeof e[n]=='function'?e[n]:n in e?null:FN[n];if(f)return f(...L.map(g=>g(e)));if(n in e||n in CONST){const v=n in e?e[n]:CONST[n];return num2(v,L.length>1?L.map(g=>g(e)):L[0](e),(x,y)=>x*y)}bad(`没见过函数 “${n}”`)}};
 f=tern();if(i<t.length)bad(`“${src}” 后面多了东西`);if(memo.size>4000)memo.clear();memo.set(src,f);return f}
// 复数，给传递函数用
const C={add:(a,b)=>[a[0]+b[0],a[1]+b[1]],mul:(a,b)=>[a[0]*b[0]-a[1]*b[1],a[0]*b[1]+a[1]*b[0]],div:(a,b)=>{const d=b[0]*b[0]+b[1]*b[1];return[(a[0]*b[0]+a[1]*b[1])/d,(a[1]*b[0]-a[0]*b[1])/d]}};
function tfun(src,env){const t=lex(NORM(src));let i=0;const is=o=>t[i]?.o==o,eat=o=>is(o)?(i++,1):0;
 const sum=()=>{let a=eat('-')?(m=>s=>C.mul([-1,0],m(s)))(mul()):mul();for(;;){if(eat('+')){const b=mul(),p=a;a=s=>C.add(p(s),b(s))}else if(eat('-')){const b=mul(),p=a;a=s=>C.add(p(s),C.mul([-1,0],b(s)))}else return a}},
 mul=()=>{let a=pow();for(;;){if(eat('*')){const b=pow(),p=a;a=s=>C.mul(p(s),b(s))}else if(eat('/')){const b=pow(),p=a;a=s=>C.div(p(s),b(s))}else if(t[i]&&(t[i].n!=null||t[i].i||is('('))){const b=pow(),p=a;a=s=>C.mul(p(s),b(s))}else return a}},
 pow=()=>{const a=atom();if(eat('^')){let g=1;if(eat('-'))g=-1;const n=t[i++]?.n;if(n==null||n%1)bad('s 的指数要是整数');return s=>{let r=[1,0];const v=a(s);for(let k=0;k<n;k++)r=C.mul(r,v);return g<0?C.div([1,0],r):r}}return a},
 atom=()=>{const k=t[i++];if(!k)bad('传递函数没写完');if(k.n!=null)return()=>[k.n,0];if(k.o=='('){const a=sum();eat(')')||bad('传递函数少了 )');return a}if(k.o=='-'){const a=atom();return s=>C.mul([-1,0],a(s))}if(k.i=='s')return s=>s;if(k.i=='exp'&&eat('(')){const a=sum();eat(')');return s=>{const v=a(s),m=Math.exp(v[0]);return[m*Math.cos(v[1]),m*Math.sin(v[1])]}}if(k.i){const v=k.i in env?env[k.i]:CONST[k.i];if(typeof v=='number')return()=>[v,0];bad(`传递函数里没见过 “${k.i}”`)}bad('传递函数看不懂')};
 const f=sum();if(i<t.length)bad('传递函数后面多了东西');return f}
// ---------- 几何 ----------
const add=(a,b)=>[a[0]+b[0],a[1]+b[1]],sub=(a,b)=>[a[0]-b[0],a[1]-b[1]],mulp=(a,k)=>[a[0]*k,a[1]*k],unit=v=>{const l=hyp(v[0],v[1])||1;return[v[0]/l,v[1]/l]},perp=v=>[-v[1],v[0]];
const arcPts=(c,rx,a0,a1,ry=rx,rot=0)=>{const n=Math.max(6,Math.min(90,Math.ceil(Math.abs(a1-a0)/(360/(14+10*Math.sqrt(Math.max(rx,ry)))))))*1,o=[],k=Math.cos(rot*D),s=Math.sin(rot*D);for(let i=0;i<=n;i++){const a=(a0+(a1-a0)*i/n)*D,x=rx*Math.cos(a),y=ry*Math.sin(a);o.push([c[0]+x*k-y*s,c[1]+x*s+y*k])}return o};
const plen=p=>{let l=0;for(let i=1;i<p.length;i++)l+=hyp(p[i][0]-p[i-1][0],p[i][1]-p[i-1][1]);return l};
function rdp(p,e){const n=p.length;if(n<3)return p;const K=new Uint8Array(n),st=[[0,n-1]];K[0]=K[n-1]=1;while(st.length){const[i,j]=st.pop(),[x,y]=p[i],X=p[j][0]-x,Y=p[j][1]-y,l=X*X+Y*Y;let m=e,at=0;for(let k=i+1;k<j;k++){const u=l?Math.max(0,Math.min(1,((p[k][0]-x)*X+(p[k][1]-y)*Y)/l)):0,d=hyp(p[k][0]-x-X*u,p[k][1]-y-Y*u);if(d>m){m=d;at=k}}if(at){K[at]=1;st.push([i,at],[at,j])}}return p.filter((_,i)=>K[i])}
// 过点的光滑曲线
function smooth(p,closed){const n=p.length;if(n<3&&!closed)return p;const o=[],g=i=>closed?p[(i+n)%n]:p[Math.max(0,Math.min(n-1,i))],m=closed?n:n-1;for(let i=0;i<m;i++){const a=g(i-1),b=g(i),c=g(i+1),d=g(i+2);for(let k=0;k<12;k++){const t=k/12,t2=t*t,t3=t2*t;o.push([0,1].map(j=>.5*(2*b[j]+(c[j]-a[j])*t+(2*a[j]-5*b[j]+4*c[j]-d[j])*t2+(3*b[j]-a[j]-3*c[j]+d[j])*t3)))}}o.push(closed?o[0].slice():p[n-1]);return o}
// 只留框里的部分，切开成几段
function clip(p,b){const[x0,y0,x1,y1]=b,o=[];let c=null;for(let i=1;i<p.length;i++){const A=p[i-1],B=p[i];let t0=0,t1=1;const dx=B[0]-A[0],dy=B[1]-A[1];let ok=1;for(const[q,r]of[[-dx,A[0]-x0],[dx,x1-A[0]],[-dy,A[1]-y0],[dy,y1-A[1]]]){if(!q){if(r<0)ok=0}else{const t=r/q;if(q<0)t0=Math.max(t0,t);else t1=Math.min(t1,t)}}if(!ok||t0>t1){c=null;continue}const P=t=>[A[0]+dx*t,A[1]+dy*t];if(!c||t0>0){c=[P(t0)];o.push(c)}c.push(P(t1));if(t1<1)c=null}return o.filter(q=>plen(q)>.02)}
const DASH={dash:[.26,.16],dot:[.03,.15],dashdot:[.42,.13,.03,.13]};
function dashes(p,pat){const o=[];let i=0,left=pat[0],on=1,c=[p[0]],at=p[0],k=1;while(k<p.length){const b=p[k],l=hyp(b[0]-at[0],b[1]-at[1]);if(l<=left){left-=l;at=b;if(on)c.push(b);k++}else{at=[at[0]+(b[0]-at[0])*left/l,at[1]+(b[1]-at[1])*left/l];if(on){c.push(at);o.push(c)}i=(i+1)%pat.length;on=i%2==0;left=pat[i];c=[at]}}if(on&&c.length>1)o.push(c);return o}
// 斜线填充
function hatch(P,ang,gap){const k=Math.cos(-ang*D),s=Math.sin(-ang*D),Q=P.map(R=>R.map(([x,y])=>[x*k-y*s,x*s+y*k])),ys=Q.flat().map(q=>q[1]),a=Math.min(...ys),b=Math.max(...ys),o=[];let f=0;for(let y=a+gap*.6;y<b&&o.length<900;y+=gap){const X=[];for(const R of Q)for(let i=0;i<R.length;i++){const p=R[i],q=R[(i+1)%R.length];if(p[1]<=y!=q[1]<=y)X.push(p[0]+(q[0]-p[0])*(y-p[1])/(q[1]-p[1]))}X.sort((m,n)=>m-n);for(let i=0;i+1<X.length;i+=2){if(X[i+1]-X[i]<.04)continue;const L=[[X[i],y],[X[i+1],y]].map(([x,z])=>[x*k+z*s,-x*s+z*k]);o.push(f?L.reverse():L)}f=!f}return o}
const area=p=>Math.abs(p.reduce((t,u,j)=>{const w=p[(j+1)%p.length];return t+u[0]*w[1]-w[0]*u[1]},0))/2,box4=p=>[Math.min(...p.map(q=>q[0])),Math.min(...p.map(q=>q[1])),Math.max(...p.map(q=>q[0])),Math.max(...p.map(q=>q[1]))];
const within=([x,y],P)=>{let c=0;for(const R of P)for(let i=0,j=R.length-1;i<R.length;j=i++){const p=R[i],q=R[j];if(p[1]>y!=q[1]>y&&x<(q[0]-p[0])*(y-p[1])/(q[1]-p[1])+p[0])c^=1}return c};
// 线段 a→b 穿过闭合折线的位置，0…1
const hits=(a,b,R)=>{const d=sub(b,a),o=[];for(let i=1;i<=R.length;i++){const p=R[i-1],q=R[i%R.length],e=sub(q,p),k=d[0]*e[1]-d[1]*e[0];if(Math.abs(k)<1e-12)continue;const f=sub(p,a),t=(f[0]*e[1]-f[1]*e[0])/k,u=(f[0]*d[1]-f[1]*d[0])/k;if(u>=0&&u<1&&t>0&&t<1)o.push(t)}return o.sort((m,n)=>m-n)};
const hull=p=>{const q=p.slice().sort((a,b)=>a[0]-b[0]||a[1]-b[1]),h=L=>{const o=[];for(const c of L){while(o.length>1&&(o.at(-1)[0]-o.at(-2)[0])*(c[1]-o.at(-2)[1])-(o.at(-1)[1]-o.at(-2)[1])*(c[0]-o.at(-2)[0])<=0)o.pop();o.push(c)}o.pop();return o};return[...h(q),...h(q.reverse())]};
// 一条直线的方向（0…180 度）和离原点多远
const slope=q=>{const[a,b]=q.p,d=sub(b,a),l=hyp(...d);if(l<.08)return null;let t=(Math.atan2(d[1],d[0])/D+360)%180;return[t,(a[0]*Math.sin(t*D)-a[1]*Math.cos(t*D))]};
const nice=(span,n)=>{const r=span/n,m=10**Math.floor(Math.log10(r)),q=r/m;return(q<1.5?1:q<3.5?2:q<7.5?5:10)*m};
const fmt=v=>Math.abs(v)<1e-9?'0':String(+v.toPrecision(6)).replace(/e\+?(-?\d+)$/,'\\times 10^{$1}');
const mathy=s=>/\$/.test(s)||!/[_^\\]/.test(s)?s:'$'+s+'$';
const est=s=>{let w=0;const t=s.replace(/\\(?:frac|sqrt|vec|hat|bar|dot|mathrm|text)/g,'').replace(/\\[a-zA-Z]+/g,'x').replace(/[${}_^\\]/g,'');for(const c of t)w+=/[\u4e00-\u9fff]/.test(c)?.78:/[ilI.,;:'|!]/.test(c)?.22:/[mwMW]/.test(c)?.62:.46;return w};
// ---------- 画板 ----------
const COL={red:'#c8322b','红':'#c8322b',blue:'#2456c4','蓝':'#2456c4',green:'#1f8a4c','绿':'#1f8a4c',orange:'#d9731a','橙':'#d9731a',purple:'#7a3fb5','紫':'#7a3fb5',gray:'#85858b',grey:'#85858b','灰':'#85858b',black:'','黑':''};
class Board{
 constructor(m){this.o=[];this.st={};this.env=Object.create(null);this.measure=m||est;this.map=null;this.box=null;this.err=[];this.steps=0;this.shut=[];this.regs=[];this.parts=[];this.defs={};this.proj=this.oblique();this.scale=1;this.tz=1}
 // 立体：默认课本里的斜二测，view 换成正投影
 oblique(){const k=.36;return{f:([x,y,z])=>[y-x*k,z-x*k],d:[1,k,k]}}
 ortho(az,el){const a=az*D,e=el*D,sa=Math.sin(a),ca=Math.cos(a),se=Math.sin(e),ce=Math.cos(e);return{f:([x,y,z])=>[-sa*x+ca*y,-ca*se*x-sa*se*y+ce*z],d:[ca*ce,sa*ce,se]}}
 // 数据坐标 → 图上坐标
 P(v){if(v&&!Array.isArray(v)&&v.c)return v.c;if(typeof v=='number'||!Array.isArray(v)||v.length<2||!v.every(fin))bad('这里要一个点，比如 (1,2)');if(v.length>2)v=this.proj.f(v.map(q=>q*(this.k3||1)));else if(this.map)v=this.map(v);return[v[0],v[1]]}
 line(p,s={}){s={...this.st,...s};if(p.length<2)return;if(!p.every(q=>fin(q[0])&&fin(q[1])))bad('算出来的坐标不是数');if(!s.hatch&&!s.see&&(s.c=='o'||p.length>3&&hyp(p[0][0]-p.at(-1)[0],p[0][1]-p.at(-1)[1])<1e-6))this.shut.push([p,this.o.length]);const c=s.c||(p.length>2?'c':'l'),w=s.thick?1.7:s.thin?.6:s.lw||1,col=s.col||'';const L=s.dash?dashes(p,DASH[s.dash]).map(q=>[q,q.length>2?'c':'l']):[[p,c]];for(const[q,k]of L)this.o.push({p:q,c:k,w,col,...(s.hatch?{f:1,r:s.r}:{})});
  if(s.arrow){const a=s.arrow,z=s.head||.3;if(a!='<-')this.head(p.at(-1),this.back(p,z),z,s);if(a!='->')this.head(p[0],this.back(p.slice().reverse(),z),z,s)}}
 back(p,z){const e=p.at(-1);for(let i=p.length-2;i>=0;i--)if(hyp(p[i][0]-e[0],p[i][1]-e[1])>z*.8||!i)return unit(sub(e,p[i]))}
 head(e,d,z,s){const n=perp(d),b=sub(e,mulp(d,z)),k=z*.36;this.o.push({p:[add(b,mulp(n,k)),e,add(b,mulp(n,-k))],c:'l',w:s.thick?1.5:1,col:s.col||''})}
 text(q,t,h=.5,v=.5,s={}){s={...this.st,...s};t=mathy(String(t));if(t)this.o.push({t,x:q[0],y:q[1],h,v,z:(s.z||.8)*this.tz,col:s.col||'',...(s.alts?{alts:s.alts}:{})})}
 w(t,z=.8){return this.measure(mathy(String(t)))*z*this.tz}
 dot(q,r=.07,s={}){s={...this.st,...s};this.o.push({p:arcPts(q,r*.55,0,400),c:'o',w:1.9,col:s.col||''})}
 ring(q,r=.09,s={}){this.line(arcPts(q,r,100,470),{...s,c:'o',dash:0})}
 circle(q,r,s={}){this.line(arcPts(q,r,110,-262),{...s,c:'o'})}
 poly(p,s={}){const c=s.c;const q=[...p,p[0]];if(c!='c'&&!s.see)this.shut.push([q,this.o.length]);if(c=='c')this.line(q,s);else for(let i=1;i<q.length;i++)this.line([q[i-1],q[i]],{...s,arrow:0,c:'l'});if(s.fill)this.fill([p],s.fill,s)}
 fill(P,k,s={}){const g={cross:.3,gray:.16,'灰':.16,solid:.055,'黑':.055,dots:.3}[k]||s.gap||.3,q={...s,hatch:1,r:this.regs.push(P)-1,thin:k!='solid',thick:0,dash:k=='dots'?'dot':0,arrow:0,fill:0};for(const L of hatch(P,s.ang??45,g))this.line(L,q);if(k=='cross')for(const L of hatch(P,-45,g))this.line(L,q)}
 // 沿 a→b 的局部坐标：x 向前，y 向左
 local(a,b,flip){const u=unit(sub(b,a)),n=mulp(perp(u),flip?-1:1),o=lerp(a,b,.5);return(x,y)=>[o[0]+u[0]*x+n[0]*y,o[1]+u[1]*x+n[1]*y]}
 side(a,b,t,off,s={}){if(!t)return;const u=unit(sub(b,a));let n=perp(u);if(n[1]<-1e-6||Math.abs(n[1])<1e-6&&n[0]<0)n=mulp(n,-1);if(s.below)n=mulp(n,-1);const at=(p,k)=>{const m=lerp(a,b,p),u=mulp(n,k);return[...add(m,mulp(u,off)),.5-u[0]*.5,.5-u[1]*.5]},p0=s.pos??.5,A=[at(p0,1),at(p0,-1)];if(s.pos==null&&!s.part)for(const p of[.35,.65,.22,.78])A.push(at(p,1),at(p,-1));this.text(A[0],t,A[0][2],A[0][3],{...s,alts:A})}
 // 斜线区域里还有别的东西（一个框、一个圆、一个元件），斜线到它跟前就停
 veil(){const o=this.o;for(let i=0;i<o.length;){let j=i;const q=o[i],a=!q.f&&q.p?.length==2&&slope(q);if(a&&a[0]%90>12&&a[0]%90<78){while(j<o.length&&!o[j].f&&o[j].p?.length==2&&o[j].col==q.col&&o[j].w==q.w){const b=slope(o[j]);if(!b||Math.abs(b[0]-a[0])>1.5)break;j++}const L=o.slice(i,j),d=L.map(q=>slope(q)[1]).sort((m,n)=>m-n).filter((v,k,A)=>!k||v-A[k-1]>.02);if(d.length>4&&L.reduce((m,q)=>m+hyp(...sub(q.p[1],q.p[0])),0)>L.length*.5&&j-i<=d.length*2.5&&(d.at(-1)-d[0])/(d.length-1)<.9){const r=this.regs.push([hull(L.flatMap(q=>q.p))])-1;for(const q of L){q.f=1;q.r=r}}}i=Math.max(j,i+1)}
  if(!this.regs.length)return;const S=this.shut.map(([p,i])=>({p,n:o[i]?.n,A:area(p)})).filter(s=>s.A>.02),cut=this.regs.map(P=>{const A=P.reduce((m,p)=>m+area(p),0),B=box4(P.flat());return S.filter(s=>{if(s.A>A*.85)return 0;const b=box4(s.p);if(b[0]<B[0]-.05||b[1]<B[1]-.05||b[2]>B[2]+.05||b[3]>B[3]+.05)return 0;const m=s.p.length,c=mulp(s.p.reduce(add),1/m);let k=0;for(const q of s.p)if(within(lerp(q,c,.02),P))k++;return k>=m*.95})});
  this.o=o.flatMap(q=>{if(!q.f||q.r==null)return[q];const C=cut[q.r].filter(s=>s.n==null||s.n!==q.n);if(!C.length)return[q];const a=q.p[0],b=q.p.at(-1);if(q.p.length>2)return C.some(s=>within(lerp(a,b,.5),[s.p]))?[]:[q];const L=hyp(b[0]-a[0],b[1]-a[1]),g=.07/L;let K=[[0,1]];for(const s of C){const X=[0,...hits(a,b,s.p).filter(v=>v>0&&v<1).sort((m,n)=>m-n),1];for(let i=0;i+1<X.length;i++){if(X[i+1]-X[i]<1e-6||!within(lerp(a,b,(X[i]+X[i+1])/2),[s.p]))continue;const t0=X[i]-g,t1=X[i+1]+g;K=K.flatMap(([m,n])=>[[m,Math.min(n,t0)],[Math.max(m,t1),n]].filter(([x,y])=>(y-x)*L>.05))}}return K.length==1&&K[0][0]==0&&K[0][1]==1?[q]:K.map(([m,n])=>({...q,p:[lerp(a,b,m),lerp(a,b,n)]}))})}
 // 全画完再挑标注的位置：少压线，不叠字
 settle(){const g=.3,H=new Map();for(const q of this.o)if(q.p)for(let i=1;i<q.p.length;i++){const a=q.p[i-1],b=q.p[i],n=Math.min(400,Math.max(1,Math.ceil(hyp(b[0]-a[0],b[1]-a[1])/.09)));for(let k=0;k<n;k++){const x=a[0]+(b[0]-a[0])*k/n,y=a[1]+(b[1]-a[1])*k/n,c=Math.floor(x/g)+','+Math.floor(y/g);(H.get(c)||H.set(c,[]).get(c)).push(x,y)}}
  const R=(q,[x,y,h,v])=>{const w=this.measure(q.t)*q.z,e=q.z*(/frac/.test(q.t)?1.7:.95);return[x-w*h,y-e*v,x+w*(1-h),y+e*(1-v)]},T=this.o.filter(q=>q.t),B=T.filter(q=>!q.alts).map(q=>R(q,[q.x,q.y,q.h,q.v]));
  for(const q of T){if(!q.alts)continue;let best=null,bc=1/0;q.alts.forEach((c,k)=>{const r=R(q,c);let s=k*.35;for(let i=Math.floor(r[0]/g);i<=r[2]/g;i++)for(let j=Math.floor(r[1]/g);j<=r[3]/g;j++){const L=H.get(i+','+j);if(L)for(let m=0;m<L.length;m+=2)if(L[m]>r[0]&&L[m]<r[2]&&L[m+1]>r[1]+.06&&L[m+1]<r[3]-.06)s++}for(const b of B){const w=Math.min(r[2],b[2])-Math.max(r[0],b[0]),h=Math.min(r[3],b[3])-Math.max(r[1],b[1]);if(w>0&&h>0)s+=3+w*h*30}if(s<bc){bc=s;best=[c,r]}});[q.x,q.y,q.h,q.v]=best[0];B.push(best[1]);delete q.alts}
  this.o0=this.o;this.veil();
  // 阴影线给文字让开
  this.o=this.o.flatMap(q=>{if(!q.f||q.p.length!=2)return[q];let S=[[0,1]];const[a,b]=q.p,dx=b[0]-a[0],dy=b[1]-a[1];for(const r of B){let t0=0,t1=1;for(const[d,e,f,g]of[[dx,a[0],r[0]-.05,r[2]+.05],[dy,a[1],r[1],r[3]]]){if(Math.abs(d)<1e-9){if(e<f||e>g)t0=2;continue}const u=(f-e)/d,v=(g-e)/d;t0=Math.max(t0,Math.min(u,v));t1=Math.min(t1,Math.max(u,v))}if(t0<t1)S=S.flatMap(([m,n])=>[[m,Math.min(n,t0)],[Math.max(m,t1),n]].filter(([x,y])=>y-x>.01))}return S.length==1&&S[0][0]==0&&S[0][1]==1?[q]:S.map(([m,n])=>({...q,p:[lerp(a,b,m),lerp(a,b,n)]}))})}
}
// 每一笔记上是哪个小件（g，一条线、一个圈、一片阴影）、属于哪个元件（n，一条命令画出来的），改版面时可以单独选中
for(const k of['line','head','text','dot','poly','fill']){const f=Board.prototype[k];Board.prototype[k]=function(...a){const i=this.o.length,r=f.apply(this,a);this.gi=(this.gi||0)+1;for(let j=i;j<this.o.length;j++)this.o[j].g=this.gi;return r}}
// ---------- 命令 ----------
const CMD=Object.create(null);const def=(names,f)=>{const h=(b,...a)=>{const i=b.o.length,r=f(b,...a);b.ni=(b.ni||0)+1;for(let j=i;j<b.o.length;j++)b.o[j].n??=b.ni;return r};h.zh=names.split(' ').find(n=>/[\u4e00-\u9fff]/.test(n));for(const n of names.split(' '))CMD[n]=h};
const pts=(b,a)=>a.filter(v=>v!=null&&typeof v=='object').flatMap(v=>Array.isArray(v)&&Array.isArray(v[0])?v:[v]).map(v=>b.P(v)),strs=a=>a.filter(v=>typeof v=='string');
def('line 线 wire 导线 arrow 箭头 edge',(b,a,o,n)=>{let p=pts(b,a);if(p.length<2)bad('至少要两个点');if(o.route){const q=[p[0]];for(let i=1;i<p.length;i++){const[x,y]=p[i-1],[X,Y]=p[i];if(Math.abs(x-X)>1e-6&&Math.abs(y-Y)>1e-6)q.push(o.route=='-|'?[X,y]:[x,Y]);q.push(p[i])}p=q}const s=/arrow|箭头/.test(n)&&!o.arrow?{...o,arrow:'->'}:o;
 for(let i=1;i<p.length;i++)b.line([p[i-1],p[i]],{...s,arrow:s.arrow&&(s.arrow!='<-'&&i==p.length-1&&(s.arrow=='<->'&&p.length==2?'<->':'->')||s.arrow!='->'&&i==1&&'<-')||0});const t=strs(a)[0];if(t){const k=Math.max(1,Math.floor(p.length/2));b.side(p[k-1],p[k],t,o.off??.16,o)}return{c:lerp(p[0],p.at(-1),.5),at:{a:p[0],b:p.at(-1),m:lerp(p[0],p.at(-1),.5)}}});
def('curve 曲线',(b,a,o)=>{const p=pts(b,a),q=smooth(p,o.closed);b.line(q,{...o,c:'c'});if(o.fill)b.fill([q],o.fill,o);const t=strs(a)[0];if(t)b.side(q[q.length>>1],q[(q.length>>1)+1]||q.at(-1),t,.2,o)});
def('polygon 多边形 triangle 三角形',(b,a,o)=>{const p=pts(b,a);if(p.length<3)bad('多边形至少三个点');b.poly(p,o);const c=mulp(p.reduce(add),1/p.length);strs(a).forEach((t,i,L)=>{if(L.length==1)return b.text(c,t);const q=p[i%p.length],d=unit(sub(q,c));b.text(add(q,mulp(d,.16)),t,.5-d[0]*.5,.5-d[1]*.5)});return{c,at:Object.fromEntries(p.map((q,i)=>['p'+(i+1),q]))}});
const boxOf=(b,a,o,w0=0,h0=0)=>{const P=a.filter(v=>Array.isArray(v)||v?.c),N=a.filter(v=>typeof v=='number'),T=strs(a);let c,w,h;if(P.length>1&&!b.node){const p=b.P(P[0]),q=b.P(P[1]);c=lerp(p,q,.5);w=Math.abs(p[0]-q[0]);h=Math.abs(p[1]-q[1])}else{c=b.P(P[0]??bad('少了位置，比如 (2,1)'));const L=(T[0]||'').split(/\\\\|\n/);w=N[0]??o.w??Math.max(w0,Math.max(...L.map(t=>b.w(t)))+.7);h=N[1]??o.h??Math.max(h0,L.length*.95+.35)}return{c,w,h,T:T[0]||''}};
const say=(b,c,t,o)=>{const L=t.split(/\\\\|\n/).filter(Boolean);L.forEach((s,i)=>b.text([c[0],c[1]+((L.length-1)/2-i)*.92],s,.5,.5,o))};
const four=(c,w,h,x={})=>({n:[c[0],c[1]+h/2],s:[c[0],c[1]-h/2],e:[c[0]+w/2,c[1]],w:[c[0]-w/2,c[1]],ne:[c[0]+w/2,c[1]+h/2],nw:[c[0]-w/2,c[1]+h/2],se:[c[0]+w/2,c[1]-h/2],sw:[c[0]-w/2,c[1]-h/2],...x});
const rectEdge=(c,w,h)=>d=>{const k=Math.min(w/2/Math.abs(d[0]||1e-9),h/2/Math.abs(d[1]||1e-9));return[c[0]+d[0]*k,c[1]+d[1]*k]};
def('rect 矩形 box 方框 block 框 mass 滑块',(b,a,o,n)=>{const{c,w,h,T}=boxOf(b,a,o,n=='mass'||n=='滑块'?1.3:1.2,1),x=w/2,y=h/2;if(o.r){const r=Math.min(o.r,x,y),q=[];for(const[sx,sy,k]of[[1,1,0],[-1,1,90],[-1,-1,180],[1,-1,270]])q.push(...arcPts([c[0]+sx*(x-r),c[1]+sy*(y-r)],r,k,k+90));b.line([...q,q[0]],{...o,arrow:0});if(o.fill)b.fill([q],o.fill,o)}else b.poly([[c[0]-x,c[1]+y],[c[0]+x,c[1]+y],[c[0]+x,c[1]-y],[c[0]-x,c[1]-y]],o);say(b,c,T,{z:o.z});return{c,at:four(c,w,h),edge:rectEdge(c,w,h)}});
def('oval 起止 terminal 圆角框',(b,a,o)=>{const{c,w,h,T}=boxOf(b,a,{...o,h:o.h||1},1.8,1),r=h/2,x=Math.max(0,w/2-r);b.line([...arcPts([c[0]+x,c[1]],r,-90,90),...arcPts([c[0]-x,c[1]],r,90,270),[c[0]+x,c[1]-r]],o);say(b,c,T,o);return{c,at:four(c,w,h),edge:rectEdge(c,w,h)}});
def('diamond 判断 菱形',(b,a,o)=>{const T=strs(a)[0]||'',L=T.split(/\\\\/),q=boxOf(b,a,{...o,w:o.w??Math.max(...L.map(t=>b.w(t)))*1.35+1.2,h:o.h??1.1+L.length*.75}),{c,w,h}=q;b.poly([[c[0],c[1]+h/2],[c[0]+w/2,c[1]],[c[0],c[1]-h/2],[c[0]-w/2,c[1]]],o);say(b,c,T,o);return{c,at:four(c,w,h),edge:d=>{const k=1/(Math.abs(d[0])/(w/2)+Math.abs(d[1])/(h/2));return[c[0]+d[0]*k,c[1]+d[1]*k]}}});
def('io 输入输出 平行四边形',(b,a,o)=>{const{c,w,h,T}=boxOf(b,a,o,1.8,1),s=.3;b.poly([[c[0]-w/2+s-.15,c[1]+h/2],[c[0]+w/2+s-.15,c[1]+h/2],[c[0]+w/2-s+.15,c[1]-h/2],[c[0]-w/2-s+.15,c[1]-h/2]],o);say(b,c,T,o);return{c,at:four(c,w,h),edge:rectEdge(c,w,h)}});
def('circle 圆 state 状态 node 结点',(b,a,o,n)=>{const c=b.P(a.find(v=>typeof v!='string')??bad('圆要有圆心')),T=strs(a)[0]||'',st=/state|状态|node|结点/.test(n);let r=a.find(v=>typeof v=='number')??o.r??(st?Math.max(.5,b.w(T)/2+.2):1),ry=r;if(b.map&&!st){const e=b.map([0,0]),f=b.map([r,r]);ry=Math.abs(f[1]-e[1]);r=Math.abs(f[0]-e[0])}b.line(arcPts(c,r,110,-262,ry),{...o,c:'o'});if(o.double)b.circle(c,r-.1,o);if(o.fill)b.fill([arcPts(c,r,0,350,ry)],o.fill,o);say(b,c,T,o);return{c,at:four(c,2*r,2*ry),edge:d=>add(c,mulp(d,r))}});
def('ellipse 椭圆',(b,a,o)=>{const c=b.P(a.find(v=>typeof v!='string')),N=a.filter(v=>typeof v=='number');let[rx=2,ry=1,rot=0]=N;if(b.map){const e=b.map([0,0]),f=b.map([rx,ry]);rx=Math.abs(f[0]-e[0]);ry=Math.abs(f[1]-e[1])}b.line(arcPts(c,rx,100,-268,ry,o.rot||rot),{...o,c:'o'});if(o.fill)b.fill([arcPts(c,rx,0,352,ry,o.rot||rot)],o.fill,o);say(b,c,strs(a)[0]||'',o);return{c,at:four(c,2*rx,2*ry)}});
def('arc 弧',(b,a,o)=>{const c=b.P(a.find(v=>Array.isArray(v)||v?.c)),N=a.filter(v=>typeof v=='number'),[r=1,p=0,q=90]=N;b.line(arcPts(c,r,p,q),{...o,c:'c'});const t=strs(a)[0],m=(p+q)/2*D,d=[Math.cos(m),Math.sin(m)];if(t)b.text(add(c,mulp(d,r+.16)),t,.5-d[0]*.5,.5-d[1]*.5);return{c,at:{a:add(c,[r*Math.cos(p*D),r*Math.sin(p*D)]),b:add(c,[r*Math.cos(q*D),r*Math.sin(q*D)]),m:add(c,mulp(d,r))}}});
def('dot 点 points 散点 hollow 空心点',(b,a,o,n)=>{const p=pts(b,a),T=strs(a);p.forEach((q,i)=>{o.hollow||/hollow|空心/.test(n)?b.ring(q,.09,o):b.dot(q,.08,o);if(T[i]){const k=DIR[o.at]||[1,1];b.text(add(q,[k[0]*.17,k[1]*.17]),T[i],.5-k[0]*.5,.5-k[1]*.5,o)}});return{c:p[0],at:{}}});
const DIR={right:[1,0],left:[-1,0],up:[0,1],down:[0,-1],above:[0,1],below:[0,-1],'右':[1,0],'左':[-1,0],'上':[0,1],'下':[0,-1],ur:[1,1],ul:[-1,1],dr:[1,-1],dl:[-1,-1]};
def('text 文字 label 标注',(b,a,o)=>{const p=b.P(a.find(v=>typeof v!='string')??bad('文字要有位置')),k=DIR[o.at]||[0,0];say(b,add(p,mulp(k,0)),'',o);const L=(strs(a)[0]||'').split(/\\\\/);L.forEach((t,i)=>b.text([p[0]+k[0]*.17,p[1]+k[1]*.17+((L.length-1)/2-i)*.92],t,.5-k[0]*.5,.5-k[1]*.5,o))});
def('dim 尺寸',(b,a,o)=>{const[p,q]=pts(b,a),n=mulp(perp(unit(sub(q,p))),o.off??.7),A=add(p,n),B=add(q,n),e=mulp(unit(n),.12),th={thin:1,col:o.col};b.line([add(p,e),add(A,e)],th);b.line([add(q,e),add(B,e)],th);const t=strs(a)[0]||'',m=lerp(A,B,.5),u=unit(sub(B,A)),g=Math.abs(u[0])*(b.w(t)/2+.12)+Math.abs(u[1])*.5,L=hyp(B[0]-A[0],B[1]-A[1]);if(L>2*g+.8){b.line([sub(m,mulp(u,g)),A],{...th,arrow:'->',head:.24});b.line([add(m,mulp(u,g)),B],{...th,arrow:'->',head:.24});b.text(m,t)}else{b.line([A,B],{...th,arrow:'<->',head:.2});b.side(A,B,t,.14,o)}});
def('angle 角',(b,a,o)=>{const[p,v,q]=pts(b,a);if(!q)bad('角要三个点：边上一点、顶点、另一边上一点');let x=Math.atan2(p[1]-v[1],p[0]-v[0])/D,y=Math.atan2(q[1]-v[1],q[0]-v[0])/D,r=o.r||.6;while(y<x)y+=360;if(y-x>180&&!o.big){[x,y]=[y,x+360]}if(Math.abs(y-x-90)<.6&&!o.arc){const d=k=>[Math.cos(k*D)*.28,Math.sin(k*D)*.28],m=add(d(x),d(y));b.line([add(v,d(x)),add(v,m)],{c:'l'});b.line([add(v,m),add(v,d(y))],{c:'l'})}else b.line(arcPts(v,r,x,y),{...o,c:'c',head:.2});const t=strs(a)[0],m=(x+y)/2*D;const R=r+.34+Math.max(0,40-(y-x))*.022;if(t)b.text(add(v,[Math.cos(m)*R,Math.sin(m)*R]),t,.5,.5)});
def('brace 大括号',(b,a,o)=>{const[p,q]=pts(b,a),L=hyp(q[0]-p[0],q[1]-p[1]),f=b.local(p,q,o.flip),h=o.h||.3,x=L/2,k=Math.min(h*.7,x*.4);b.line(smooth([f(-x,0),f(-x+k*.5,h*.45),f(-x+k*1.6,h*.5),f(-k*1.2,h*.5),f(-k*.3,h*.66),f(0,h),f(k*.3,h*.66),f(k*1.2,h*.5),f(x-k*1.6,h*.5),f(x-k*.5,h*.45),f(x,0)]),o);const t=strs(a)[0],m=f(0,h+.16),d=unit(sub(m,f(0,0)));if(t)b.text(m,t,.5-d[0]*.5,.5-d[1]*.5)});
def('path 路径 bezier',(b,a,o)=>{const s=strs(a)[0]||bad('path 要一串 SVG 路径，比如 "M0 0 C1 2 3 2 4 0"');for(const q of svgPath(s)){b.line(q.p.map(v=>b.P(v)),{...o,c:q.c});if(o.fill)b.fill([q.p.map(v=>b.P(v))],o.fill,o)}});
def('grid 网格',(b,a,o)=>{const[p,q]=pts(b,a),s=a.find(v=>typeof v=='number')||1;const x0=Math.min(p[0],q[0]),x1=Math.max(p[0],q[0]),y0=Math.min(p[1],q[1]),y1=Math.max(p[1],q[1]);for(let x=x0;x<=x1+1e-6;x+=s)b.line([[x,y0],[x,y1]],{thin:1,...o});for(let y=y0;y<=y1+1e-6;y+=s)b.line([[x0,y],[x1,y]],{thin:1,...o})});
def('hatch 阴影 fill 填充',(b,a,o)=>{const p=pts(b,a);b.fill([o.smooth?smooth(p,1):p],o.fill||strs(a)[0]||'hatch',o)});
// 图形之间连线：自动停在边上
def('connect 连接 link',(b,a,o)=>{const E=a.filter(v=>typeof v!='string');if(E.length<2)bad('连接要两个图形');for(let i=1;i<E.length;i++){const A=E[i-1],B=E[i],p=b.P(A),q=b.P(B),cut=(X,c,d)=>X?.edge?X.edge(unit(d)):c,arrow=o.arrow||'->';let L;
 if(A===B){const r=.38,c=add(p,[0,(A.at?.n?.[1]??p[1])-p[1]+r*.75]);L=arcPts(c,r,-50,230)}
 else if(o.route||o.via){const v=o.via?b.P(o.via):o.route=='-|'?[q[0],p[1]]:[p[0],q[1]],s=cut(A,p,sub(v,p)),e=cut(B,q,sub(v,q));b.line([s,v],{...o,arrow:arrow=='->'?0:'<-'});b.line([v,e],{...o,arrow:arrow=='<-'?0:'->'});b.side(s,v,strs(a)[0],.14,o);continue}
 else if(o.bend){const d=sub(q,p),m=add(lerp(p,q,.5),mulp(perp(d),o.bend/100)),s=cut(A,p,sub(m,p)),e=cut(B,q,sub(m,q));L=[];for(let k=0;k<=16;k++){const t=k/16,x=2*m[0]-.5*(s[0]+e[0]),y=2*m[1]-.5*(s[1]+e[1]);L.push([(1-t)**2*s[0]+2*t*(1-t)*x+t*t*e[0],(1-t)**2*s[1]+2*t*(1-t)*y+t*t*e[1]])}}
 else L=[cut(A,p,sub(q,p)),cut(B,q,sub(p,q))];
 b.line(L,{...o,arrow:arrow=='--'?0:arrow});const k=L.length>>1;b.side(L[k-1]||L[0],L[k+1>=L.length?L.length-1:k+1],strs(a)[0],L.length>2&&A===B?.2:.14,o)}});
def('flowline 顺序',(b,a,o)=>{const T=strs(a);let y=0,p=null;for(const t of T){const q=/[?？]$/.test(t)?CMD.diamond(b,[[0,y],t],{}):t==T[0]||t==T.at(-1)?CMD.oval(b,[[0,y],t],{}):CMD.box(b,[[0,y],t],{});if(p)CMD.connect(b,[p,q],{});p=q;y-=2.1}});
// 坐标轴和函数
def('axes 坐标轴 坐标系',(b,a,o)=>{const[x0,x1]=o.x||[-5,5],[y0,y1]=o.y||[-3,3];if(!(x1>x0&&y1>y0))bad('坐标范围要从小到大');const lx=o.xlog?Math.log10:v=>v,ly=o.ylog?Math.log10:v=>v;if(o.xlog&&x0<=0||o.ylog&&y0<=0)bad('对数坐标要从正数开始');const sx=lx(x1)-lx(x0),sy=ly(y1)-ly(y0);let[w,h]=Array.isArray(o.size)?o.size:[o.w||10,o.h||0];if(!h)h=o.equal?w*sy/sx:Math.min(w*.62,6.4);if(o.equal&&h>9){w*=9/h;h=9}const at=o.at?(Array.isArray(o.at)?o.at:[0,0]):[0,0];
 const f=([x,y])=>[at[0]+(lx(x)-lx(x0))/sx*w,at[1]+(ly(y)-ly(y0))/sy*h];b.map=f;b.rng=[x0,x1,y0,y1];b.box=[at[0],at[1],at[0]+w,at[1]+h];b.logs=[o.xlog,o.ylog];const fr=o.box,ox=fr||x0>0||x1<0||o.xlog?x0:0,oy=fr||y0>0||y1<0||o.ylog?y0:0,O=f([ox,oy]);
 const tick=(lo,hi,lg,s)=>{if(lg){const r=[];for(let k=Math.ceil(Math.log10(lo)-1e-9);k<=Math.log10(hi)+1e-9;k++)r.push(10**k);return r}const d=s||nice(hi-lo,o.n||6),r=[];for(let v=Math.ceil(lo/d-1e-9)*d;v<=hi+1e-9;v+=d)r.push(v);return r};
 const marks=(m,lo,hi,lg,s)=>typeof m=='string'?m.split(/[,;]/).map(q=>{const[l,v]=q.split('@');return[(v!=null?expr(v):expr(l.replace(/\\/g,'')))(b.env),l.trim()]}):Array.isArray(m)?m.map(v=>[v,fmt(v)]):tick(lo,hi,lg,s).map(v=>[v,lg?`10^{${Math.round(Math.log10(v))}}`:fmt(v)]);
 const tx=o.xticks??(o.ticks||fr||o.xlog),ty=o.yticks??(o.ticks||fr||o.ylog),num=typeof o.ticks=='number'?o.ticks:0,X=tx?marks(tx===true||tx===1?0:tx,x0,x1,o.xlog,num):[],Y=ty?marks(ty===true||ty===1?0:ty,y0,y1,o.ylog,num):[];
 if(o.grid){const g={thin:1,col:o.gridcol||'#b9b9bf'};for(const[v]of X.length?X:marks(0,x0,x1,o.xlog))if(v!=ox||fr){const p=f([v,y0]);if(p[0]>b.box[0]+.05&&p[0]<b.box[2]-.05)b.line([[p[0],b.box[1]],[p[0],b.box[3]]],g)}for(const[v]of Y.length?Y:marks(0,y0,y1,o.ylog))if(v!=oy||fr){const p=f([x0,v]);if(p[1]>b.box[1]+.05&&p[1]<b.box[3]-.05)b.line([[b.box[0],p[1]],[b.box[2],p[1]]],g)}
  if(o.xlog)for(const[v]of X)for(let k=2;k<10;k++)if(v*k<x1&&v*k>x0){const p=f([v*k,y0])[0];b.line([[p,b.box[1]],[p,b.box[3]]],{lw:.4,col:'#dadadf'})}}
 if(fr){b.poly([[b.box[0],b.box[3]],[b.box[2],b.box[3]],[b.box[2],b.box[1]],[b.box[0],b.box[1]]])}else{b.line([[b.box[0]-(ox==x0?0:.3),O[1]],[b.box[2]+.5,O[1]]],{arrow:'->',c:'l'});b.line([[O[0],b.box[1]-(oy==y0?0:.3)],[O[0],b.box[3]+.5]],{arrow:'->',c:'l'})}
 const cross=!fr&&ox==0&&oy==0&&x0<0&&y0<0;for(const[v,l]of X){if(v<x0-1e-9||v>x1+1e-9||cross&&!v)continue;const p=[f([v,y1])[0],fr?b.box[1]:O[1]];if(!(fr&&(v==x0||v==x1)))b.line([p,[p[0],p[1]+.14]],{c:'l'});b.text([p[0],p[1]-.14],l,.5,1,{z:.62})}
 for(const[v,l]of Y){if(v<y0-1e-9||v>y1+1e-9||cross&&!v)continue;const p=[fr?b.box[0]:O[0],f([x1,v])[1]];if(!(fr&&(v==y0||v==y1)))b.line([p,[p[0]+.14,p[1]]],{c:'l'});b.text([p[0]-.14,p[1]],l,1,.5,{z:.62})}
 const xl=o.xlabel??(fr?'':'x'),yl=o.ylabel??(fr?'':'y');if(fr){if(xl)b.text([(b.box[0]+b.box[2])/2,b.box[1]-.8],xl,.5,1);if(yl)b.text([b.box[0]-.1,b.box[3]+.2],yl,.5,0)}else{if(xl)b.text([b.box[2]+.55,O[1]-.14],xl,.3,1);if(yl)b.text([O[0]+.2,b.box[3]+.5],yl,0,.7)}
 if((o.O??cross)&&!fr)b.text([O[0]-.12,O[1]-.1],'O',1,1,{z:.7});const T=strs(a)[0];if(T)b.text([(b.box[0]+b.box[2])/2,b.box[3]+(fr?.35:.75)],T,.5,0);return{c:O,at:{o:O,...four([(b.box[0]+b.box[2])/2,(b.box[1]+b.box[3])/2],w,h)}}});
const tuple=s=>{if(!s||s[0]!='(')return 0;let d=0,n=1;for(let i=0;i<s.length;i++){const c=s[i];if('(['.includes(c))d++;else if(')]'.includes(c)){d--;if(!d&&i<s.length-1)return 0}else if(c==','&&d==1)n++}return n};
const needAxes=(b,o)=>{if(!b.map)CMD.axes(b,[],o.x?{x:o.x}:{})};
// 把取样点连成曲线：断开、跳跃、出框的地方切开
function trace(b,Q,o){const bx=b.box||[-60,-60,60,60],H=bx[3]-bx[1],W=bx[2]-bx[0],pad=[bx[0]-.01,bx[1]-.35,bx[2]+.01,bx[3]+.35],S=[];let c=[];for(const q of Q){if(!q||!fin(q[0])||!fin(q[1])){if(c.length>1)S.push(c);c=[];continue}const l=c.at(-1);if(l&&(Math.abs(q[1]-l[1])>H*.9&&(q[1]-bx[1]-H/2)*(l[1]-bx[1]-H/2)<0)&&!o.joined){if(c.length>1)S.push(c);c=[]}q[1]=Math.max(bx[1]-9*H,Math.min(bx[3]+9*H,q[1]));c.push(q)}if(c.length>1)S.push(c);const out=S.flatMap(s=>clip(s,pad)).map(s=>rdp(s,.003));out.forEach((s,i)=>b.line(s,{...o,c:s.length>2?'c':'l',arrow:i==out.length-1?o.arrow:0}));return out}
const tagCurve=(b,L,t,o)=>{if(!t||!L.length)return;const s=L.reduce((m,q)=>plen(q)>plen(m)?q:m),W=plen(s),A=[],pt=f=>{let l=W*f;for(let i=1;i<s.length;i++){const e=hyp(s[i][0]-s[i-1][0],s[i][1]-s[i-1][1]);if(l<=e||i==s.length-1)return[lerp(s[i-1],s[i],e?Math.min(1,l/e):0),unit(sub(s[i],s[i-1]))];l-=e}},up=o.below?-1:1;for(const f of o.pos!=null?[o.pos]:[.97,.85,.72,.6,.45,.3,.15,.04])for(const g of[up,-up]){const[p,d]=pt(f),k=mulp(perp(d),g);A.push([...add(p,mulp(k,.2)),.5-k[0]*.5,.5-k[1]*.5])}b.text(A[0],t,A[0][2],A[0][3],{...o,alts:A})};
const fnOf=(b,src,v)=>{const f=expr(src),e=Object.create(b.env);return x=>{e[v]=x;const y=f(e);return typeof y=='number'?y:Array.isArray(y)?y:y?1:0}};
def('plot 函数 画函数 graph',(b,a,o,n,r)=>{let src=r.filter(w=>!/^["“]/.test(w))[0],t=strs(a)[0];if(tuple(src)!=3)needAxes(b,o);const R=b.rng||[0,1,0,1],N=o.n||(b.rng?480:160);const eq=/^\s*([xyr])\s*=(?!=)\s*([\s\S]+)$/.exec(src||'');let L;
 if(!src&&!o.X)bad('plot 后面写函数，比如 plot sin(x)');const tv=o.t||o.theta;
 if(eq&&eq[1]=='r'||o.polar){const f=fnOf(b,eq?eq[2]:src,/θ/.test(src)?'θ':/theta/.test(src)?'theta':'t'),[p,q]=tv||[0,2*PI];L=Array.from({length:N+1},(_,i)=>{const k=p+(q-p)*i/N,s=f(k);return b.map([s*Math.cos(k),s*Math.sin(k)])})}
 else if(tv||/^\(.*\bt\b.*,.*\)$|^\(.*,.*\bt\b.*\)$/.test(src)){const f=fnOf(b,src,'t'),[p,q]=tv||[0,2*PI];L=Array.from({length:N+1},(_,i)=>{const v=f(p+(q-p)*i/N);return v.length>2?b.P(v):b.map(v)})}
 else if(eq&&eq[1]=='x'){const f=fnOf(b,eq[2],'y');L=Array.from({length:N+1},(_,i)=>{const y=R[2]+(R[3]-R[2])*i/N;return b.map([f(y),y])})}
 else{const s=eq?eq[2]:src,f=fnOf(b,s,'x'),g=/\bt\b/.test(s)&&!('t'in b.env)?fnOf(b,s,'t'):f,[p,q]=o.x||[R[0],R[1]],lg=b.logs?.[0];L=Array.from({length:N+1},(_,i)=>{const x=lg?p*(q/p)**(i/N):p+(q-p)*i/N;return b.map([x,g(x)])})}
 const out=trace(b,L,{...o,x:0});tagCurve(b,out,t,o);return{c:out[0]?.[0]||[0,0],at:{}}});
def('area 面积 曲边',(b,a,o,n,r)=>{needAxes(b,o);const E=r.filter(w=>!/^["“]/.test(w)),f=fnOf(b,E[0]||bad('area 要写函数'),'x'),g=E[1]?fnOf(b,E[1],'x'):()=>Math.max(0,b.rng[2]),[p,q]=o.x||b.rng,K=80,U=[],V=[],cl=y=>Math.max(b.rng[2],Math.min(b.rng[3],y));for(let i=0;i<=K;i++){const x=p+(q-p)*i/K;U.push(b.map([x,cl(f(x))]));V.push(b.map([x,cl(g(x))]))}const P=[...U,...V.reverse()];b.fill([P.filter(v=>v.every(fin))],o.fill&&o.fill!==1?o.fill:'hatch',o);if(!o.open){b.line([U[0],V.at(-1)],{c:'l',col:o.col});b.line([U.at(-1),V[0]],{c:'l',col:o.col})}const t=strs(a)[0];if(t){const W=V.slice().reverse();let i=K>>1;const g=j=>Math.abs(U[j][1]-W[j][1]);for(let j=8;j<=K-8;j++)if(g(j)*(1-.5*Math.abs(j/K-.5))>g(i)*(1-.5*Math.abs(i/K-.5))+.02)i=j;b.text(lerp(U[i],W[i],.5),t)}});
// 等高线
function march(F,[x0,x1,y0,y1],nx,ny,lv){const V=[];for(let j=0;j<=ny;j++){V.push([]);for(let i=0;i<=nx;i++)V[j].push(F(x0+(x1-x0)*i/nx,y0+(y1-y0)*j/ny)-lv)}const seg=[],pt=(i,j,I,J)=>{const a=V[j][i],c=V[J][I],t=a/(a-c);return[x0+(x1-x0)*(i+(I-i)*t)/nx,y0+(y1-y0)*(j+(J-j)*t)/ny]},E={};
 for(let j=0;j<ny;j++)for(let i=0;i<nx;i++){const k=[[i,j],[i+1,j],[i+1,j+1],[i,j+1]],v=k.map(([p,q])=>V[q][p]);if(!v.every(fin))continue;const X=[];for(let e=0;e<4;e++){const f=(e+1)%4;if(v[e]>0!=v[f]>0){const[p,q]=[k[e],k[f]].sort((m,n)=>m[1]-n[1]||m[0]-n[0]);X.push([p+'|'+q,pt(...p,...q)])}}if(Math.max(...v.map(Math.abs))>1e6)continue;for(let e=0;e+1<X.length;e+=2)seg.push([X[e],X[e+1]])}
 seg.forEach((s,i)=>s.forEach(([k])=>(E[k]??=[]).push(i)));const used=new Set(),out=[];for(let i=0;i<seg.length;i++){if(used.has(i))continue;used.add(i);let ch=[seg[i][0],seg[i][1]];for(const end of[1,0]){for(;;){const k=(end?ch.at(-1):ch[0])[0],n=E[k].find(m=>!used.has(m));if(n==null)break;used.add(n);const nx1=seg[n][0][0]==k?seg[n][1]:seg[n][0];end?ch.push(nx1):ch.unshift(nx1)}}out.push(ch.map(c=>c[1]))}return out}
def('implicit 隐函数 方程',(b,a,o,n,r)=>{needAxes(b,o);const s=r.filter(w=>!/^["“]/.test(w))[0]||bad('写一个方程，比如 x^2+y^2=4'),[l,m='0']=(q=>q?[q[1],q[2]]:[s])(/^([\s\S]*?[^<>=!])=(?!=)([\s\S]*)$/.exec(s)),f=expr(`(${l})-(${m})`),e=Object.create(b.env),F=(x,y)=>{e.x=x;e.y=y;return f(e)},L=march(F,b.rng,110,80,1e-9).map(p=>rdp(p.map(b.map),.004));L.filter(p=>plen(p)>.1).forEach(p=>b.line(p,{...o,c:'c'}));tagCurve(b,L,strs(a)[0],{pos:.3,...o})});
def('contour 等高线 等势线',(b,a,o,n,r)=>{needAxes(b,o);const s=r.filter(w=>!/^["“]/.test(w))[0],f=expr(s),e=Object.create(b.env),F=(x,y)=>{e.x=x;e.y=y;return f(e)};let V=o.levels;if(!Array.isArray(V)){const z=[],[x0,x1,y0,y1]=b.rng;for(let i=0;i<30;i++)for(let j=0;j<30;j++){const v=F(x0+(x1-x0)*(i+.5)/30,y0+(y1-y0)*(j+.5)/30);if(fin(v))z.push(v)}z.sort((p,q)=>p-q);const k=V||7;V=Array.from({length:k},(_,i)=>z[Math.floor(z.length*(i+.7)/(k+.4))])}for(const v of V)for(const p of march(F,b.rng,90,66,v)){const q=rdp(p.map(b.map),.005);if(plen(q)>.3)b.line(q,{...o,c:'c'})}});
def('field 场 向量场',(b,a,o,n,r)=>{needAxes(b,o);const s=r.filter(w=>!/^["“]/.test(w))[0],f=expr(s),e=Object.create(b.env),[x0,x1,y0,y1]=b.rng,nx=o.n||11,ny=Math.max(3,Math.round(nx*(b.box[3]-b.box[1])/(b.box[2]-b.box[0]))),sx=(b.box[2]-b.box[0])/(x1-x0),sy=(b.box[3]-b.box[1])/(y1-y0),st=(b.box[2]-b.box[0])/nx,Q=[];for(let i=0;i<nx;i++)for(let j=0;j<ny;j++){const x=x0+(x1-x0)*(i+.5)/nx,y=y0+(y1-y0)*(j+.5)/ny;e.x=x;e.y=y;const v=f(e),d=Array.isArray(v)?[v[0]*sx,v[1]*sy]:[sx,v*sy],l=hyp(...d);if(fin(l)&&l>1e-9)Q.push([b.map([x,y]),d,l])}const mx=Math.max(...Q.map(q=>q[2]));for(const[p,d,l]of Q){const k=st*(o.same||!Array.isArray(0)&&o.slope?.7:.3+.55*Math.sqrt(l/mx))/l/2;b.line([sub(p,mulp(d,k)),add(p,mulp(d,k))],{...o,c:'l',arrow:o.slope?0:'->',head:.17})}});
def('asymptote 渐近线 vline 竖线 hline 横线',(b,a,o,n)=>{needAxes(b,o);const v=a.find(q=>typeof q=='number'),X=o.x??(/vline|竖/.test(n)?v:null),Y=o.y??(/hline|横/.test(n)?v:null),s={dash:'dash',...o,c:'l'};if(X!=null){const p=b.map([X,b.rng[2]]),q=b.map([X,b.rng[3]]);b.line([p,q],s);if(strs(a)[0])b.text([p[0],p[1]-.14],strs(a)[0],.5,1,{alts:[[p[0],p[1]-.14,.5,1],[q[0],q[1]+.14,.5,0],[p[0]+.14,p[1]+.3,0,.5]]})}else if(Y!=null){const p=b.map([b.rng[0],Y]),q=b.map([b.rng[1],Y]);b.line([p,q],s);if(strs(a)[0])b.text([q[0]+.14,q[1]],strs(a)[0],0,.5)}else bad('写 x=1 或 y=1')});
def('drop 投影线',(b,a,o)=>{const T=strs(a);for(const v of a.filter(q=>Array.isArray(q))){const p=b.map(v),x=b.map([v[0],Math.max(b.rng[2],Math.min(b.rng[3],0))]),y=b.map([Math.max(b.rng[0],Math.min(b.rng[1],0)),v[1]]);b.line([p,x],{dash:'dash',thin:1});b.line([p,y],{dash:'dash',thin:1});if(T[0])b.text([x[0],x[1]-.14*(Math.sign(v[1])||1)],T[0],.5,v[1]<0?0:1);if(T[1])b.text([y[0]-.14*(Math.sign(v[0])||1),y[1]],T[1],v[0]<0?0:1,.5)}});
def('data 折线 数据',(b,a,o)=>{needAxes(b,o);const p=pts(b,a);if(o.smooth)b.line(smooth(p),{...o,c:'c'});else for(let i=1;i<p.length;i++)b.line([p[i-1],p[i]],{...o,c:'l'});if(!o.plain)p.forEach(q=>o.hollow?b.ring(q,.08,o):b.dot(q,.07,o));tagCurve(b,[p],strs(a)[0],o)});
def('stem 离散 脉冲',(b,a,o,n,r)=>{needAxes(b,o);const y0=Math.max(b.rng[2],0);let Q=a.filter(q=>Array.isArray(q));const s=r.filter(w=>!/^["“]/.test(w))[0];if(s&&!Q.length){const f=fnOf(b,s,/\bn\b/.test(s)?'n':/\bk\b/.test(s)?'k':'x');for(let i=Math.ceil((o.x||b.rng)[0]);i<=(o.x||b.rng)[1];i++)Q.push([i,f(i)])}for(const q of Q){const p=b.map(q),z=b.map([q[0],y0]);if(Math.abs(p[1]-z[1])>.05)b.line([z,p],{...o,c:'l',arrow:/脉冲/.test(n)||o.arrow?'->':0});if(!/脉冲/.test(n)&&!o.arrow)b.dot(p,.08,o)}});
def('bars 柱状图 hist 直方图',(b,a,o,n)=>{const V=a.filter(q=>typeof q=='number').concat(a.filter(Array.isArray).flat()),T=strs(a),L=(T[0]||'').split(/[,，]/),mx=o.max||Math.max(...V,0)*1.12;if(!b.map){CMD.axes(b,[],{x:[0,V.length+.4],y:[0,mx],w:o.w||Math.max(6,V.length*1.4),h:o.h||5,xlabel:'',ylabel:T[1]||''})}const gap=/hist|直方/.test(n)?1:.62;V.forEach((v,i)=>{const p=b.map([i+.7-gap/2,0]),q=b.map([i+.7+gap/2,v]);b.poly([p,[p[0],q[1]],q,[q[0],p[1]]],{fill:o.fill||(/hist|直方/.test(n)?0:'hatch'),...o,h:0,w:0});if(L[i])b.text([(p[0]+q[0])/2,p[1]-.16],L[i],.5,1,{z:.66});if(o.values)b.text([(p[0]+q[0])/2,q[1]+.1],fmt(v),.5,0,{z:.62})})});
def('pie 饼图',(b,a,o)=>{const V=a.filter(q=>typeof q=='number'),L=(strs(a)[0]||'').split(/[,，]/),c=o.at&&Array.isArray(o.at)?o.at:[0,0],r=o.r||2.4,S=V.reduce((p,q)=>p+q,0);let t=90;b.circle(c,r);V.forEach((v,i)=>{const d=v/S*360,e=t-d,m=(t+e)/2*D;b.line([c,add(c,[r*Math.cos(t*D),r*Math.sin(t*D)])],{c:'l'});if(i%2)b.fill([[c,...arcPts(c,r*.98,t,e)]],'hatch',{ang:45+i*35,gap:.28});const u=[Math.cos(m),Math.sin(m)];b.text(add(c,mulp(u,r+.2)),(L[i]||'')+(o.percent?` ${Math.round(v/S*100)}%`:''),.5-u[0]*.5,.5-u[1]*.5);t=e})});
def('polar 极坐标',(b,a,o)=>{const r=o.r||3,R=o.max||1;for(let i=1;i<=(o.n||3);i++)b.circle([0,0],r*i/(o.n||3),{thin:1,col:i<(o.n||3)?'#a5a5ab':''});for(let k=0;k<360;k+=o.step||30){const d=[Math.cos(k*D),Math.sin(k*D)];b.line([[0,0],mulp(d,r)],{thin:1,c:'l',col:k%90?'#b9b9bf':''});b.text(mulp(d,r+.2),k+'°',.5-d[0]*.5,.5-d[1]*.5,{z:.58})}b.map=([x,y])=>[x/R*r,y/R*r];b.rng=[-R,R,-R,R];b.box=[-r,-r,r,r]});
// 控制
const tag=o=>o.w?.map?o.w:o.x;
def('bode 伯德图 波特图',(b,a,o,n,r)=>{const H=tfun(r.filter(w=>!/^["“]/.test(w)).join(''),b.env),[w0,w1]=tag(o)||[.01,1000],K=360,M=[],P=[];let l=null;for(let i=0;i<=K;i++){const w=w0*(w1/w0)**(i/K),v=H([0,w]),m=20*Math.log10(hyp(...v));let p=Math.atan2(v[1],v[0])/D;if(l==null){if(p>90.5)p-=360}else{while(p-l>180)p-=360;while(p-l<-180)p+=360}l=p;M.push([w,m]);P.push([w,p])}
 const rg=(Q,s)=>{const y=Q.map(q=>q[1]).filter(fin);let lo=Math.floor(Math.min(...y)/s)*s,hi=Math.ceil(Math.max(...y)/s)*s;if(hi-lo<s*2){lo-=s;hi+=s}return[lo,hi]},m=rg(M,20),p=rg(P,45),W=o.size?.[0]||11,st=(g,s)=>{let k=s;while((g[1]-g[0])/k>6)k*=2;return k};
 CMD.axes(b,[],{x:[w0,w1],y:m,xlog:1,box:1,grid:1,size:[W,3.6],at:[0,5.3],ticks:st(m,20),ylabel:'$L(\\omega)$/dB'});trace(b,M.map(b.map),{thick:1,col:o.col});CMD.axes(b,[],{x:[w0,w1],y:p,xlog:1,box:1,grid:1,size:[W,3.2],at:[0,0],ticks:st(p,45),ylabel:'$\\varphi(\\omega)$/°',xlabel:'$\\omega$ / (rad/s)'});trace(b,P.map(b.map),{thick:1,col:o.col})});
def('nyquist 奈氏图 奈奎斯特图',(b,a,o,n,r)=>{const H=tfun(r.filter(w=>!/^["“]/.test(w)).join(''),b.env),[w0,w1]=tag(o)||[.01,1000],Q=[];for(let i=0;i<=700;i++)Q.push(H([0,w0*(w1/w0)**(i/700)]));const lim=o.max||Math.max(1.6,Math.min(8,Math.max(...Q.map(q=>hyp(...q)).filter(fin)))),I=Q.filter(q=>hyp(...q)<=lim*1.01),xs=I.map(q=>q[0]).concat(-1.3,.5),ys=I.map(q=>Math.abs(q[1])).concat(.6),x=[Math.min(...xs)*1.15,Math.max(...xs)*1.2],y=Math.max(...ys)*1.15;CMD.axes(b,[],{x,y:[-y,y],equal:1,w:8,xlabel:'Re',ylabel:'Im'});b.dot(b.map([-1,0]));b.text(add(b.map([-1,0]),[0,-.16]),'$-1$',.5,1,{z:.65});const J=I.map(b.map),m=J.length>>1;trace(b,J.slice(0,m+1),{arrow:'->',joined:1});trace(b,J.slice(m),{joined:1});trace(b,I.map(([p,q])=>b.map([p,-q])),{dash:'dash',joined:1})});
def('response 阶跃响应 时域响应',(b,a,o,n,r)=>{const H=tfun(r.filter(w=>!/^["“]/.test(w)).join(''),b.env),T=(o.t||[0,10])[1],K=220,Q=[[0,0]];
 // Talbot 反变换
 const inv=t=>{const N=28;let s=0;for(let k=0;k<N;k++){const th=-PI+(k+.5)*2*PI/N,c=Math.cos(.6407*th)/Math.sin(.6407*th),z=[N/t*(.5017*th*c-.6122),N/t*.2645*th],dz=[N/t*(.5017*c-.5017*.6407*th/Math.sin(.6407*th)**2),N/t*.2645],e=Math.exp(z[0]*t),E=[e*Math.cos(z[1]*t),e*Math.sin(z[1]*t)],v=C.mul(C.mul(E,o.impulse?H(z):C.div(H(z),z)),dz);s+=v[1]}return s/N};for(let i=1;i<=K;i++){const t=T*i/K;Q.push([t,inv(t)])}if(o.impulse)Q.shift();const y=Q.map(q=>q[1]).filter(fin),hi=Math.max(...y,0),lo=Math.min(...y,0);CMD.axes(b,[],{x:[0,T],y:[lo<-1e-3?lo*1.2:0,hi*1.2||1],xlabel:'$t$',ylabel:o.impulse?'$h(t)$':'$c(t)$',ticks:o.ticks});const f=H([1e-7,0])[0];if(!o.impulse&&fin(f)&&f<hi*1.2&&f>0){const p=b.map([0,f]),q=b.map([T,f]);b.line([p,q],{dash:'dash',thin:1,c:'l'});b.text([p[0]-.14,p[1]],`$${fmt(+f.toFixed(3))}$`,1,.5,{z:.7})}trace(b,Q.map(b.map),o)});
def('pz 零极点',(b,a,o)=>{const R=o.max||3;if(!b.map)CMD.axes(b,[],{x:[-R,R],y:[-R,R],equal:1,w:o.size||6,xlabel:'$\\sigma$',ylabel:'$j\\omega$'});if(o.unit)b.circle(b.map([0,0]),b.map([1,0])[0]-b.map([0,0])[0],{dash:'dash'});const L=v=>Array.isArray(v)?Array.isArray(v[0])?v:v.length==2&&v.every(q=>typeof q=='number')?[v]:v:v==null?[]:[[v,0]];for(const v of L(o.poles)){const q=b.map(v),k=.13;b.line([add(q,[-k,k]),add(q,[k,-k])],{c:'l'});b.line([add(q,[k,k]),add(q,[-k,-k])],{c:'l'})}for(const v of L(o.zeros))b.ring(b.map(v),.14)});
def('smith 史密斯圆图',(b,a,o)=>{const r=o.r||4;b.circle([0,0],r);b.line([[-r,0],[r,0]],{c:'l'});const g={thin:1,col:'#8f8f96'};for(const k of[.2,.5,1,2,5]){b.circle([r*k/(1+k),0],r/(1+k),g);b.text([r*(k-1)/(k+1)+.05,.08],String(k),0,0,{z:.5})}for(const x of[.2,.5,1,2,5])for(const s of[1,-1]){const c=[r,s*r/x],R=r/x,q=arcPts(c,R,0,360).filter(p=>hyp(...p)<=r*1.002);const d=Math.atan2(-c[1],0)/D,h=2*Math.atan(1/(1/x))/D,e=[];for(let i=0;i<=40;i++){const z=C.div([ -1,x*s],[1,x*s]),t=i/40,rr=Math.tan(t*PI/2*.999),w=C.div([rr-1,x*s],[rr+1,x*s]);e.push(mulp(w,r))}b.line(rdp(e,.01),{...g,c:'c'});const z=mulp(C.div([-1,x*s],[1,x*s]),r+.2);b.text(z,(s<0?'-':'')+x,.5,.5,{z:.5})}for(const v of a.filter(Array.isArray)){const w=mulp(C.div([v[0]-1,v[1]],[v[0]+1,v[1]]),r);b.dot(w,.1);if(strs(a)[0])b.text(add(w,[.16,.16]),strs(a)[0],0,0)}b.map=v=>mulp(C.div([v[0]-1,v[1]],[v[0]+1,v[1]]),r);b.box=[-r,-r,r,r];b.rng=[0,10,-10,10]});
// ---------- 电路 ----------
const sym=(names,f)=>{def(names,f);for(const n of names.split(' '))CMD[n].sym=1};
// 两端元件：引线 + 中间的本体。body 在局部坐标里画，half 是本体半长
const two=(names,half,body,lab=.36)=>sym(names,(b,a,o,n)=>{const[p,q]=pts(b,a);if(!q)bad(`${n} 要两个端点`);const L=hyp(q[0]-p[0],q[1]-p[1]),k=Math.min(1,L/2/half*.96)||1,h=half*k,f0=b.local(p,q,o.flip),f=(x,y)=>f0(x*k,y*k);if(L/2>h+.02){b.line([p,f0(-h,0)],{c:'l',col:o.col});b.line([f0(h,0),q],{c:'l',col:o.col})}const s={col:o.col};body({b,f,l:(...c)=>b.line(c.map(v=>f(...v)),{...s,c:'l'}),s:(c,x={})=>b.line(c.map(v=>f(...v)),{...s,...x}),o,k,r:(x,y,w,h)=>b.poly([f(x-w/2,y+h/2),f(x+w/2,y+h/2),f(x+w/2,y-h/2),f(x-w/2,y-h/2)],s),c:(x,y,r)=>b.circle(f(x,y),r*k,s),t:(x,y,t,z=.66)=>b.text(f(x,y),t,.5,.5,{...s,z})});const T=strs(a);b.side(p,q,T[0],lab*k+.14,{...o,part:1});
 const i=o.i;if(i){const m=f0(-L/2+(L/2-h)*.5,0),u=unit(sub(q,p));b.head(add(m,mulp(u,.12)),u,.24,s);b.side(p,q,i,.16,{...o,pos:(L/2-h)*.5/L})}if(o.u||o.v){const g=o.below?1:-1,v=f0(0,0);b.side(p,q,o.u||o.v,lab*k+.2,{...o,below:!o.below});const N=[-Math.max(h,.3)-.14,Math.max(h,.3)+.14].map((x,j)=>f0(x,0));let nn=perp(unit(sub(q,p)));if(nn[1]<-1e-6||Math.abs(nn[1])<1e-6&&nn[0]<0)nn=mulp(nn,-1);nn=mulp(nn,g*.32);b.text(add(N[0],nn),'+',.5,.5,{z:.6});b.text(add(N[1],nn),'$-$',.5,.5,{z:.6})}
 return{c:f0(0,0),at:{a:p,b:q,m:f0(0,0),top:f0(0,lab*k)}}});
two('R 电阻 resistor',.62,({r,s,o})=>{if(o.zig){const p=[[-.62,0]];for(let i=0;i<6;i++)p.push([-.62+.103*(i*2+1),i%2?-.2:.2]);p.push([.62,0]);s(p,{c:'l'})}else r(0,0,1.24,.4)});
two('Z 阻抗 impedance',.62,({r})=>r(0,0,1.24,.46));
two('RP 电位器 可变电阻 滑动变阻器',.62,({r,b,f})=>{r(0,0,1.24,.4);b.line([f(-.5,-.5),f(.5,.5)],{arrow:'->',head:.22,c:'l'})},.5);
two('L 电感 inductor',.72,({s})=>{const p=[];for(let i=0;i<4;i++)p.push(...arcPts([-.54+i*.36,0],.18,180,0,.24).slice(i?1:0));s(p)});
two('C 电容 capacitor',.11,({l,o,t})=>{l([-.11,.42],[-.11,-.42]);if(o.polar){l([.11,.42],[.11,-.42]);t(-.36,.3,'+')}else l([.11,.42],[.11,-.42])},.46);
two('V 电压源 vsource',.44,({c,l,t,o})=>{c(0,0,.44);if(o.ac)return;l([-.44,0],[.44,0]);t(-.68,.3,'+');t(.68,.3,'$-$')},.5);
two('AC 交流源',.44,({c,s})=>{c(0,0,.44);s(Array.from({length:17},(_,i)=>[-.26+i*.0325,.14*Math.sin(i/16*2*PI)]))},.5);
two('I 电流源 isource',.44,({c,l,b,f})=>{c(0,0,.44);l([0,.44],[0,-.44]);b.line([f(-.25,.64),f(.35,.64)],{arrow:'->',head:.2,c:'l'})},.72);
two('VC 受控电压源',.5,({b,f,l,t})=>{b.poly([f(-.5,0),f(0,.42),f(.5,0),f(0,-.42)]);l([-.5,0],[.5,0]);t(-.7,.28,'+');t(.7,.28,'$-$')},.5);
two('IC 受控电流源',.5,({b,f,l})=>{b.poly([f(-.5,0),f(0,.42),f(.5,0),f(0,-.42)]);l([0,.42],[0,-.42]);b.line([f(-.25,.6),f(.35,.6)],{arrow:'->',head:.2,c:'l'})},.7);
two('battery 电池 E',.1,({l,o,t})=>{const n=o.n||1;for(let i=0;i<n;i++){const x=(i-(n-1)/2)*.4;l([x-.09,.42],[x-.09,-.42]);l([x+.09,.2],[x+.09,-.2])}},.46);
two('D 二极管 diode',.26,({b,f,l})=>{b.poly([f(-.26,.3),f(.24,0),f(-.26,-.3)]);l([.25,.32],[.25,-.32])});
two('DZ 稳压管 zener',.26,({b,f,s})=>{b.poly([f(-.26,.3),f(.24,0),f(-.26,-.3)]);s([[.1,.34],[.25,.32],[.25,-.32],[.4,-.34]],{c:'l'})});
two('LED 发光二极管',.26,({b,f,l})=>{b.poly([f(-.26,.3),f(.24,0),f(-.26,-.3)]);l([.25,.32],[.25,-.32]);for(const x of[0,.22])b.line([f(x,.36),f(x+.28,.7)],{arrow:'->',head:.16,c:'l'})},.74);
two('PD 光电二极管',.26,({b,f,l})=>{b.poly([f(-.26,.3),f(.24,0),f(-.26,-.3)]);l([.25,.32],[.25,-.32]);for(const x of[0,.22])b.line([f(x+.28,.7),f(x,.36)],{arrow:'->',head:.16,c:'l'})},.74);
two('SW 开关 switch',.42,({b,f,l,o})=>{b.ring(f(-.36,0),.07);b.ring(f(.36,0),.07);o.closed?l([-.3,.04],[.3,.04]):l([-.3,.04],[.32,.36])});
two('fuse 熔断器 保险丝',.5,({r,l})=>{r(0,0,1,.34);l([-.5,0],[.5,0])});
two('lamp 灯 灯泡',.4,({c,l})=>{c(0,0,.4);l([-.28,.28],[.28,-.28]);l([-.28,-.28],[.28,.28])},.48);
two('ammeter 电流表',.44,({c,t})=>{c(0,0,.44);t(0,0,'A',.8)},.5);two('voltmeter 电压表',.44,({c,t})=>{c(0,0,.44);t(0,0,'V',.8)},.5);two('motor 电动机',.44,({c,t})=>{c(0,0,.44);t(0,0,'M',.8)},.5);two('ohmmeter 欧姆表',.44,({c,t})=>{c(0,0,.44);t(0,0,'$\\Omega$',.8)},.5);
two('crystal 晶振',.24,({r,l})=>{r(0,0,.24,.66);l([-.24,.28],[-.24,-.28]);l([.24,.28],[.24,-.28])},.44);
two('memristor 忆阻器',.62,({r,s})=>{r(0,0,1.24,.44);s([[-.62,0],[-.4,0],[-.4,.12],[-.14,.12],[-.14,-.12],[.14,-.12],[.14,.12],[.4,.12],[.4,0],[.62,0]],{c:'l'})});
def('open 端口 电压',(b,a,o)=>{const[p,q]=pts(b,a),u=unit(sub(q,p));if(!o.plain){b.ring(p,.08);b.ring(q,.08)}b.text(add(p,mulp(u,.34)),'+',.5,.5,{z:.66});b.text(sub(q,mulp(u,.34)),'$-$',.5,.5,{z:.66});b.text(lerp(p,q,.5),strs(a)[0]||'',.5,.5)});
def('gnd 地 接地 ground',(b,a,o)=>{const p=pts(b,a)[0];b.line([p,add(p,[0,-.3])],{c:'l'});[.34,.2,.07].forEach((w,i)=>b.line([add(p,[-w,-.3-i*.13]),add(p,[w,-.3-i*.13])],{c:'l'}));return{c:p,at:{}}});
def('vcc 电源',(b,a,o)=>{const p=pts(b,a)[0];b.line([p,add(p,[0,.34])],{c:'l'});b.line([add(p,[-.28,.34]),add(p,[.28,.34])],{c:'l'});b.text(add(p,[0,.48]),strs(a)[0]||'$V_{CC}$',.5,0);return{c:p,at:{}}});
def('term 接线端 端子',(b,a,o)=>{const p=pts(b,a),T=strs(a);p.forEach((q,i)=>{b.ring(q,.08);const k=DIR[o.at]||[-1,0];if(T[i])b.text(add(q,mulp(k,.2)),T[i],.5-k[0]*.5,.5-k[1]*.5)});return{c:p[0],at:{}}});
// 多端元件：中心 + 旋转 rot + 左右翻 flip
const part=(names,F)=>sym(names,(b,a,o,n)=>{const c=b.P(a.find(v=>typeof v!='string')??bad(`${n} 要有位置`)),k=o.size&&!Array.isArray(o.size)?o.size:1,r=(o.rot||0)*D,cs=Math.cos(r),sn=Math.sin(r),f=(x,y)=>{if(o.flip)x=-x;if(o.flipy)y=-y;x*=k;y*=k;return[c[0]+x*cs-y*sn,c[1]+x*sn+y*cs]},s={col:o.col},at={};F({b,o,f,n,T:strs(a),at:(q,x,y)=>at[q]=f(x,y),l:(...p)=>{for(let i=1;i<p.length;i++)b.line([f(...p[i-1]),f(...p[i])],{...s,c:'l'})},s:(p,x={})=>b.line(p.map(v=>f(...v)),{...s,...x}),p:q=>b.poly(q.map(v=>f(...v)),s),c:(x,y,R,z)=>b.circle(f(x,y),R*k,{...s,...z}),a:(x,y,X,Y,h=.2)=>b.line([f(x,y),f(X,Y)],{...s,c:'l',arrow:'->',head:h}),t:(x,y,t,h=.5,v=.5,z=.7)=>b.text(f(x,y),t,o.flip?1-h:h,v,{...s,z})});return{c,at,edge:d=>add(c,mulp(d,.6*k))}});
part('opamp 运放',({l,p,t,at,T})=>{p([[-.8,.9],[.85,0],[-.8,-.9]]);t(-.55,.45,'$-$');t(-.55,-.45,'+');l([-1.2,.45],[-.8,.45]);l([-1.2,-.45],[-.8,-.45]);l([.85,0],[1.2,0]);at('minus',-1.2,.45);at('plus',-1.2,-.45);at('out',1.2,0);at('up',0,.46);at('down',0,-.46);if(T[0])t(-.1,0,T[0])});
part('npn pnp 三极管',({l,a,c,t,at,T,n,o})=>{const P=n=='pnp';l([-.8,0],[-.2,0]);l([-.2,.42],[-.2,-.42]);l([-.2,.16],[.3,.5],[.3,.9]);l([.3,-.5],[.3,-.9]);P?a(.3,-.5,-.17,-.18):a(-.2,-.16,.3,-.5);if(!o.plain)c(.02,0,.66);at('b',-.8,0);at(P?'e':'c',.3,P?-.9:.9);at(P?'c':'e',.3,P?.9:-.9);if(P){at('e',.3,-.9);at('c',.3,.9)}if(T[0])t(.8,0,T[0],0)});
part('nmos pmos mos MOS管',({l,a,b,f,t,at,T,n,o})=>{const P=n=='pmos';if(o.simple){l([-.8,0],[P?-.46:-.32,0]);if(P)b.ring(f(-.39,0),.07);l([-.32,.36],[-.32,-.36]);l([-.16,.42],[-.16,-.42]);l([-.16,.34],[.3,.34],[.3,.9]);l([-.16,-.34],[.3,-.34],[.3,-.9])}else{l([-.8,-.3],[-.34,-.3],[-.34,.36]);l([-.18,.5],[-.18,.22]);l([-.18,.14],[-.18,-.14]);l([-.18,-.22],[-.18,-.5]);l([-.18,.36],[.3,.36],[.3,.9]);l([-.18,-.36],[.3,-.36],[.3,-.9]);P?a(-.18,0,.2,0):a(.3,0,-.16,0);if(P)l([.2,0],[.3,0]);l([.3,0],[.3,-.36])}at('g',-.8,o.simple?0:-.3);at('d',.3,.9);at('s',.3,-.9);if(T[0])t(.5,0,T[0],0)});
const GATE={and:'&',nand:'&',or:'\\ge 1',nor:'\\ge 1',xor:'=1',xnor:'=1',not:'1',buf:'1'},CG={'与门':'and','或门':'or','非门':'not','与非门':'nand','或非门':'nor','异或门':'xor','同或门':'xnor','缓冲器':'buf'};
part('and or not nand nor xor xnor buf 与门 或门 非门 与非门 或非门 异或门 同或门 缓冲器',({l,s,p,b,f,t,at,T,n,o})=>{const g=CG[n]||n,inv=/^n(and|or|ot)$|xnor/.test(g),one=g=='not'||g=='buf',m=one?1:o.n||2;let e=.62;const ys=Array.from({length:m},(_,i)=>m<2?0:.36-.72*i/(m-1));let xi=-.6;
 if(o.cn){p([[-.5,.66],[.5,.66],[.5,-.66],[-.5,-.66]]);t(0,.3,'$'+GATE[g]+'$');e=.5;xi=-.5}
 else if(one){p([[-.5,.46],[.42,0],[-.5,-.46]]);e=.42;xi=-.5}
 else if(/and/.test(g)){s([[0,.58],[-.6,.58],[-.6,-.58],[0,-.58]],{c:'l'});s([[0,-.58],...arcPts([.02,0],.58,-88,88),[0,.58]]);e=.6}
 else{const q=x=>arcPts([x-.95,0],.95,-37.5,37.5,.95);s(q(-.42));if(/x/.test(g))s(q(-.6));const u=k=>[[-.62,.58*k],[-.2,.57*k],[.2,.42*k],[.46,.2*k],[.64,0]];s(smooth(u(1)));s(smooth(u(-1)));e=.64;xi=-.47}
 if(inv){b.ring(f(e+.09,0),.085);e+=.18}l([e,0],[1.1,0]);at('out',1.1,0);ys.forEach((y,i)=>{l([-1.1,y],[xi,y]);at('abcdefgh'[i],-1.1,y)});if(one)at('in',-1.1,0);if(T[0])t(0,.8,T[0],.5,0)});
part('ic 芯片 chip 模块',({b,p,l,t,at,T,o})=>{const L=q=>q==null||q===''?[]:String(q).split(/[,，]/),A=L(o.left),B=L(o.right),U=L(o.top),N=L(o.bottom),h=o.h||Math.max(2,Math.max(A.length,B.length)*.95+.5),w=o.w||Math.max(2.6,Math.max(U.length,N.length)*1.1+.6,Math.max(0,...A.map(q=>b.w(q,.62)))+Math.max(0,...B.map(q=>b.w(q,.62)))+(T[0]?b.w(T[0])+.5:.6)),x=w/2,y=h/2;p([[-x,y],[x,y],[x,-y],[-x,-y]]);const E=(Q,k,g)=>Q.forEach((q,i)=>g(q.trim(),(i+.5)/Q.length,k+(i+1)));E(A,'l',(q,u,k)=>{const Y=y-u*h;l([-x-.5,Y],[-x,Y]);t(-x+.12,Y,q,0,.5,.62);at(k,-x-.5,Y);at(q.replace(/\W/g,''),-x-.5,Y)});E(B,'r',(q,u,k)=>{const Y=y-u*h;l([x,Y],[x+.5,Y]);t(x-.12,Y,q,1,.5,.62);at(k,x+.5,Y);at(q.replace(/\W/g,''),x+.5,Y)});E(U,'t',(q,u,k)=>{const X=-x+u*w;l([X,y],[X,y+.5]);t(X,y-.1,q,.5,1,.62);at(k,X,y+.5);at(q.replace(/\W/g,''),X,y+.5)});E(N,'b',(q,u,k)=>{const X=-x+u*w;l([X,-y],[X,-y-.5]);t(X,-y+.1,q,.5,0,.62);at(k,X,-y-.5);at(q.replace(/\W/g,''),X,-y-.5)});if(T[0])t(0,0,T[0],.5,.5,.8)});
part('dff 触发器 D触发器 jk',({p,l,t,at,n,s,T})=>{p([[-.8,1.1],[.8,1.1],[.8,-1.1],[-.8,-1.1]]);const I=n=='jk'?['J','CLK','K']:['D','CLK'],Y=n=='jk'?[.7,0,-.7]:[.6,-.6];I.forEach((q,i)=>{l([-1.3,Y[i]],[-.8,Y[i]]);at(q.toLowerCase(),-1.3,Y[i]);if(q=='CLK')s([[-.8,Y[i]+.18],[-.55,Y[i]],[-.8,Y[i]-.18]],{c:'l'});else t(-.66,Y[i],q,0)});l([.8,.6],[1.3,.6]);l([.8,-.6],[1.3,-.6]);t(.66,.6,'Q',1);t(.66,-.6,'$\\bar{Q}$',1);at('q',1.3,.6);at('nq',1.3,-.6)});
part('transformer 变压器',({s,l,at,T,t,o})=>{for(const k of[-1,1]){const x=k*.34,p=[];for(let i=0;i<4;i++)p.push(...arcPts([x,.6-i*.4],.2,90,k<0?-90:270,.2).slice(i?1:0));s(p.map(([X,Y])=>[x+(X-x)*1.1,Y]));l([x,.8],[x,1],[k*.9,1]);l([x,-.8],[x,-1],[k*.9,-1]);at(k<0?'a':'c',k*.9,1);at(k<0?'b':'d',k*.9,-1)}l([-.05,.8],[-.05,-.8]);l([.05,.8],[.05,-.8]);if(T[0])t(0,1.1,T[0],.5,0)});
part('antenna 天线',({l,at})=>{l([0,0],[0,.9]);l([-.4,.9],[0,.4],[.4,.9],[-.4,.9]);at('a',0,0)});
part('speaker 扬声器',({p,l,at})=>{p([[-.3,.25],[0,.25],[0,-.25],[-.3,-.25]]);l([0,.25],[.35,.6],[.35,-.6],[0,-.25]);at('a',-.3,.15);at('b',-.3,-.15)});
// 数字波形
def('wave 波形 时序',(b,a,o)=>{const T=strs(a),name=T[0]||'',seq=T[1]||bad('wave 要名字和波形，比如 wave "CLK" "01010101"'),D0=(T[2]||'').split(/[,，]/),y=-(b.wy??0)*1.35,u=o.u||.8,h=.75;b.wy=(b.wy??0)+1;b.text([-.3,y+h/2],name,1,.5);let x=0,pv=null,di=0;const L=[];let cur=[];const go=p=>cur.push(p),brk=()=>{if(cur.length>1)L.push(cur);cur=[]};const q=[...seq.replace(/\s/g,'')];
 for(let i=0;i<q.length;i++){let c=q[i];if(c=='.')c=pv;let n=1;if('=x'.includes(c))while(q[i+1]=='.'){n++;i++}const X=x+u*n,s=.1;if(c=='0'||c=='1'){const Y=c=='1'?y+h:y;if(cur.length&&Math.abs(cur.at(-1)[1]-Y)>.01)go([x+s*.6,Y]);else if(!cur.length)go([x,Y]);go([X,Y])}else if(c=='p'||c=='n'){const A=c=='p'?y+h:y,B=c=='p'?y:y+h;if(cur.length&&cur.at(-1)[1]!=A)go([x+.04,A]);else if(!cur.length){go([x,B]);go([x+.04,A])}go([x+u/2,A]);go([x+u/2+.04,B]);go([X,B])}else if(c=='z'){brk();b.line([[x,y+h/2],[X,y+h/2]],{c:'l',dash:'dash'})}else if(c=='='||c=='x'){brk();b.line([[x,y+h/2],[x+s,y+h],[X-s,y+h],[X,y+h/2]],{c:'l'});b.line([[x,y+h/2],[x+s,y],[X-s,y],[X,y+h/2]],{c:'l'});if(c=='x')b.fill([[[x+s,y+h],[X-s,y+h],[X-s,y],[x+s,y]]],'hatch',{gap:.2});else if(D0[di])b.text([(x+X)/2,y+h/2],D0[di++],.5,.5,{z:.6})}pv=c;x=X}brk();for(const l of L)for(const s of[l])b.line(s,{...o,c:'l'})});
// ---------- 力学 ----------
const ground=(b,p,q,o={})=>{const L=hyp(q[0]-p[0],q[1]-p[1]),f=b.local(p,q);b.line([p,q],{c:'l'});for(let x=-L/2+.16;x<=L/2;x+=.26)b.line([f(x,0),f(x-.2,-.24)],{c:'l',thin:1})};
def('wall 固定端 地面 墙 fixed',(b,a,o)=>{const[p,q]=pts(b,a);if(!q){const r=DIR[o.at]||[-1,0],n=perp(r),k=o.h?o.h/2:.7;ground(b,add(p,mulp(n,k)),add(p,mulp(n,-k)));return{c:p,at:{}}}o.flip?ground(b,q,p):ground(b,p,q);return{c:lerp(p,q,.5),at:{a:p,b:q}}});
def('pin 固定铰支座 铰支座',(b,a,o)=>{const p=pts(b,a)[0];b.ring(p,.08);b.poly([add(p,[0,-.07]),add(p,[.36,-.6]),add(p,[-.36,-.6])]);ground(b,add(p,[-.6,-.6]),add(p,[.6,-.6]));if(strs(a)[0])b.text(add(p,[-.2,.12]),strs(a)[0],1,0);return{c:p,at:{}}});
def('roller 滚动支座 活动铰支座',(b,a,o)=>{const p=pts(b,a)[0];b.ring(p,.08);b.poly([add(p,[0,-.07]),add(p,[.34,-.52]),add(p,[-.34,-.52])]);for(const x of[-.2,.2])b.circle(add(p,[x,-.64]),.1);ground(b,add(p,[-.6,-.76]),add(p,[.6,-.76]));if(strs(a)[0])b.text(add(p,[-.2,.12]),strs(a)[0],1,0);return{c:p,at:{}}});
def('hinge 铰 铰链',(b,a)=>{const p=pts(b,a);p.forEach((q,i)=>{b.ring(q,.1);if(strs(a)[i])b.text(add(q,[.16,.16]),strs(a)[i],0,0)});return{c:p[0],at:{}}});
def('beam 梁 杆',(b,a,o)=>{const[p,q]=pts(b,a),h=(o.h||.22)/2,L=hyp(q[0]-p[0],q[1]-p[1])/2,f=b.local(p,q);b.poly([f(-L,h),f(L,h),f(L,-h),f(-L,-h)],o);b.side(p,q,strs(a)[0],.3,o);return{c:lerp(p,q,.5),at:{a:p,b:q,m:lerp(p,q,.5)}}});
two('spring 弹簧',1.1,({s,o})=>{const n=o.n||6,p=[[-1.1,0],[-.95,0]];for(let i=0;i<n*2;i++)p.push([-.95+1.9*(i+.5)/(n*2),i%2?-.26:.26]);p.push([.95,0],[1.1,0]);s(p,{c:'l'})},.36);
two('damper 阻尼器 dashpot',.5,({l})=>{l([-.5,0],[-.1,0]);l([-.1,.2],[-.1,-.2]);l([-.35,.3],[.3,.3],[.3,-.3],[-.35,-.3]);l([.3,0],[.5,0])},.4);
def('force 力 vector 向量 速度',(b,a,o)=>{const p=b.P(a.find(v=>typeof v!='string')),V=a.filter(v=>Array.isArray(v));let d=V[a.find(v=>typeof v!='string')===V[0]?1:0]??bad('力要写方向，比如 force A (0,-1.5) "F"');if(b.map){const e=b.map([0,0]);d=sub(b.map(d),e)}const s=o.to?sub(p,d):p,e=o.to?p:add(p,d),u=unit(d),n=o.to?-1:1;b.line([s,e],{thick:o.thin?0:1,...o,c:'l',arrow:'->',head:.34});const k=mulp(u,n);b.text(add(o.to?s:e,mulp(k,.16)),strs(a)[0]||'',.5-k[0]*.5,.5-k[1]*.5,o);return{c:e,at:{a:s,b:e}}});
def('moment 力偶 力矩 转向',(b,a,o)=>{const p=b.P(a.find(v=>typeof v!='string')),r=a.find(v=>typeof v=='number')||o.r||.6,c=o.cw?[150,-30]:[30,210];b.line(arcPts(p,r,c[0],c[1]),{c:'c',arrow:'->',head:.26,...o});b.text(add(p,[0,r+.14]),strs(a)[0]||'',.5,0)});
def('load 均布载荷 分布载荷',(b,a,o)=>{const[p,q]=pts(b,a),N=a.filter(v=>typeof v=='number'),h0=N[0]??.9,h1=N[1]??h0,L=hyp(q[0]-p[0],q[1]-p[1]),f=b.local(p,q,o.flip),g=.12,n=Math.max(2,Math.round(L/.55));const H=t=>h0+(h1-h0)*t;b.line([f(-L/2,g+h0),f(L/2,g+h1)],{c:'l'});for(let i=0;i<=n;i++){const t=i/n,x=-L/2+L*t;if(H(t)>.16)b.line([f(x,g+H(t)),f(x,g)],{c:'l',thin:1,arrow:'->',head:Math.min(.2,H(t)*.5)})}b.side(f(-L/2,g+h0),f(L/2,g+h1),strs(a)[0],.14,o)});
def('pulley 滑轮 wheel 轮',(b,a,o)=>{const p=b.P(a.find(v=>typeof v!='string')),r=a.find(v=>typeof v=='number')||.6;b.circle(p,r);b.ring(p,.08);if(strs(a)[0])b.text(add(p,[r+.14,0]),strs(a)[0],0,.5);return{c:p,at:four(p,2*r,2*r),edge:d=>add(p,mulp(d,r))}});
def('gear 齿轮',(b,a,o)=>{const p=b.P(a.find(v=>typeof v!='string')),r=a.find(v=>typeof v=='number')||1.2,n=o.n||Math.max(10,Math.round(r*12)),q=[];for(let i=0;i<n;i++)for(const[u,k]of[[0,.9],[.22,.9],[.34,1.08],[.64,1.08],[.78,.9]]){const t=(i+u)/n*2*PI;q.push([p[0]+Math.cos(t)*r*k,p[1]+Math.sin(t)*r*k])}b.line([...q,q[0]],{c:'l'});b.circle(p,r,{dash:'dashdot',thin:1});b.ring(p,.14);if(strs(a)[0])b.text(add(p,[0,-r-.3]),strs(a)[0],.5,1);return{c:p,at:four(p,2*r,2*r)}});
def('incline 斜面',(b,a,o)=>{const p=b.P(a.find(v=>typeof v!='string')),N=a.filter(v=>typeof v=='number'),L=N[0]||5,g=N[1]||30,q=add(p,[L,0]),t=add(p,[L,L*Math.tan(g*D)]);b.poly([p,q,t]);b.line(arcPts(p,.9,0,g),{c:'c'});b.text(add(p,[1.2*Math.cos(g*D/2),1.2*Math.sin(g*D/2)]),strs(a)[0]||'$\\theta$',.2,.5);return{c:lerp(p,t,.5),at:{a:p,b:q,top:t,m:lerp(p,t,.5)}}});
// 光学
def('lens 凸透镜 concave 凹透镜',(b,a,o,n)=>{const p=b.P(a.find(v=>typeof v!='string')),h=a.find(v=>typeof v=='number')||1.6,cc=/concave|凹/.test(n),w=.28;for(const k of[-1,1]){const q=[];for(let i=0;i<=14;i++){const t=i/7-1;q.push([p[0]+k*(cc?.1+w*t*t:w*(1-t*t)),p[1]+t*h])}b.line(q,{c:'c'})}if(cc)for(const k of[-1,1])b.line([add(p,[-.38,k*h]),add(p,[.38,k*h])],{c:'l'});if(strs(a)[0])b.text(add(p,[0,h+.16]),strs(a)[0],.5,0);return{c:p,at:{}}});
def('mirror 平面镜',(b,a,o)=>{const[p,q]=pts(b,a);ground(b,p,q)});
def('ray 光线',(b,a,o)=>{const p=pts(b,a);for(let i=1;i<p.length;i++){b.line([p[i-1],p[i]],{...o,arrow:0,c:'l'});if(!o.dash){const u=unit(sub(p[i],p[i-1])),m=lerp(p[i-1],p[i],.55);b.head(m,u,.22,o)}}});
// 化学
def('ring 环 benzene 苯环',(b,a,o,n)=>{const p=b.P(a.find(v=>typeof v!='string')),r=o.r||1,N=o.n||6,bz=/benzene|苯/.test(n),q=Array.from({length:N},(_,i)=>add(p,[r*Math.cos((90+i*360/N)*D),r*Math.sin((90+i*360/N)*D)]));b.poly(q);if(bz||o.double)for(let i=0;i<N;i+=2){const u=q[i],v=q[(i+1)%N];b.line([lerp(lerp(u,p,.18),lerp(v,p,.18),.1),lerp(lerp(u,p,.18),lerp(v,p,.18),.9)],{c:'l'})}return{c:p,at:Object.fromEntries(q.map((v,i)=>['p'+(i+1),v]))}});
def('bond 键',(b,a,o)=>{const[p,q]=pts(b,a),n=o.n||a.find(v=>typeof v=='number')||1,L=hyp(q[0]-p[0],q[1]-p[1])/2,f=b.local(p,q);for(let i=0;i<n;i++){const y=(i-(n-1)/2)*.15;b.line([f(-L,y),f(L,y)],{c:'l',...o})}});
// ---------- 立体 ----------
def('view 视角',(b,a)=>{b.proj=a.length<2?b.oblique():b.ortho(a[0],a[1])});
const P3=(b,x,y,z)=>b.P([x,y,z]);
def('axes3 空间坐标系 三维坐标轴',(b,a,o)=>{const[X,Y=X,Z=X]=a.filter(v=>typeof v=='number').concat(a.some(v=>typeof v=='number')?[]:[3]),L=o.labels?o.labels.split(','):['x','y','z'],O=P3(b,0,0,0);[[X,0,0],[0,Y,0],[0,0,Z]].forEach((v,i)=>{const e=P3(b,...v),d=unit(sub(e,O));b.line([O,e],{c:'l',arrow:'->'});b.text(add(e,mulp(d,.18)),L[i],.5-d[0]*.5,.5-d[1]*.5)});b.text(add(O,[-.1,-.08]),'O',1,1,{z:.7});b.map=null});
def('cuboid 长方体 cube 正方体',(b,a,o,n)=>{const c=a.find(v=>Array.isArray(v))||[0,0,0],N=a.filter(v=>typeof v=='number'),[x=2,y=x,z=x]=N,V=[];for(const i of[0,1])for(const j of[0,1])for(const k of[0,1])V.push([c[0]+i*x,c[1]+j*y,(c[2]||0)+k*z]);const d=b.proj.d,hid=[d[0]>0?0:1,d[1]>0?0:1,d[2]>0?0:1],id=(i,j,k)=>i*4+j*2+k;for(let p=0;p<8;p++)for(const q of[p^4,p^2,p^1])if(q>p){const h=id(...hid),s=p==h||q==h;b.line([b.P(V[p]),b.P(V[q])],{...o,c:'l',dash:s?'dash':0,thin:s})}const at={};V.forEach((v,i)=>at['p'+(i+1)]=b.P(v));return{c:b.P([c[0]+x/2,c[1]+y/2,(c[2]||0)+z/2]),at}});
const circ3=(b,c,r,u,v,n=72)=>Array.from({length:n+1},(_,i)=>{const t=i/n*2*PI;return[0,1,2].map(k=>c[k]+r*(Math.cos(t)*u[k]+Math.sin(t)*v[k]))});
// 圆圈：朝前的半圈实线，背面虚线
const loop3=(b,Q,front,o)=>{let c=[],f=null;const put=()=>{if(c.length>1)b.line(c,{...o,c:'c',dash:f?o.dash:'dash',thin:f?o.thin:1})};for(let i=0;i<Q.length;i++){const g=front(Q[i]);if(f==null)f=g;const p=b.P(Q[i]);c.push(p);if(g!=f){put();c=[p];f=g}}put()};
def('sphere 球',(b,a,o)=>{const c=a.find(v=>Array.isArray(v))||[0,0,0],C3=[c[0],c[1],c[2]||0],r=a.find(v=>typeof v=='number')||2,p=b.P(C3);b.circle(p,r*(b.k3||1),o);const d=b.proj.d;loop3(b,circ3(b,C3,r,[1,0,0],[0,1,0]),q=>(q[0]-C3[0])*d[0]+(q[1]-C3[1])*d[1]>=0,o);if(strs(a)[0])b.text(add(p,[r*.72+.1,r*.72+.1]),strs(a)[0],0,0);return{c:p,at:{}}});
def('cylinder 圆柱 cone 圆锥 frustum 圆台',(b,a,o,n)=>{const c=a.find(v=>Array.isArray(v))||[0,0,0],C0=[c[0],c[1],c[2]||0],N=a.filter(v=>typeof v=='number'),r=N[0]||1.5,h=N[1]||3,r2=/cone|圆锥/.test(n)?0:/frustum|圆台/.test(n)?N[2]||r/2:r,T=[C0[0],C0[1],C0[2]+h],A=circ3(b,C0,r,[1,0,0],[0,1,0]),B=circ3(b,T,r2||1e-4,[1,0,0],[0,1,0]),pa=A.map(q=>b.P(q)),pb=B.map(q=>b.P(q)),d=b.proj.d;if(r2)b.line(pb,{...o,c:'o'});
 // 轮廓母线：左右最外侧
 let i0=0,i1=0;pa.forEach((q,i)=>{if(q[0]<pa[i0][0])i0=i;if(q[0]>pa[i1][0])i1=i});b.line([pa[i0],pb[i0]],{...o,c:'l'});b.line([pa[i1],pb[i1]],{...o,c:'l'});const ya=pa[i0][1],yb=pa[i1][1];loop3(b,A,q=>{const p=b.P(q),t=(p[0]-pa[i0][0])/((pa[i1][0]-pa[i0][0])||1);return p[1]<=ya+(yb-ya)*t+1e-6},o);if(strs(a)[0])b.side(pa[i1],pb[i1],strs(a)[0],.2,{below:1});return{c:b.P([C0[0],C0[1],C0[2]+h/2]),at:{top:b.P(T),bottom:b.P(C0)}}});
def('surface 曲面',(b,a,o,n,r)=>{const s=(r.filter(w=>!/^["“]/.test(w))[0]||bad('曲面写成 z=x^2-y^2')).replace(/^z\s*=/,''),f=expr(s),e=Object.create(b.env),[x0,x1]=o.x||[-2,2],[y0,y1]=o.y||[-2,2],K=o.n||16,SUB=3,M=K*SUB,kx=(o.size||5)/(x1-x0),ky=(o.size||5)/(y1-y0);let V=[],lo=1/0,hi=-1/0;for(let i=0;i<=M;i++){V.push([]);for(let j=0;j<=M;j++){e.x=x0+(x1-x0)*i/M;e.y=y0+(y1-y0)*j/M;const z=f(e);V[i].push(z);if(fin(z)){lo=Math.min(lo,z);hi=Math.max(hi,z)}}}const kz=(o.h||3)/((hi-lo)||1);if(!b.viewed&&b.proj.d[0]==1)b.proj=b.ortho(35,28);
 const Q=V.map((R,i)=>R.map((z,j)=>{const p=[(i/M-.5)*(x1-x0)*kx,(j/M-.5)*(y1-y0)*ky,(z-lo)*kz];return fin(z)?[...b.proj.f(p),p[0]*b.proj.d[0]+p[1]*b.proj.d[1]+p[2]*b.proj.d[2]]:null}));
 // 被前面的面挡住的线不画
 const G=.35,H=new Map(),tri=[];for(let i=0;i<M;i++)for(let j=0;j<M;j++)for(const t of[[Q[i][j],Q[i+1][j],Q[i+1][j+1]],[Q[i][j],Q[i+1][j+1],Q[i][j+1]]]){if(t.some(q=>!q))continue;const k=tri.push(t)-1,X=t.map(q=>q[0]),Y=t.map(q=>q[1]);for(let u=Math.floor(Math.min(...X)/G);u<=Math.floor(Math.max(...X)/G);u++)for(let v=Math.floor(Math.min(...Y)/G);v<=Math.floor(Math.max(...Y)/G);v++){const q=u+','+v;(H.get(q)||H.set(q,[]).get(q)).push(k)}}
 const seen=q=>{for(const k of H.get(Math.floor(q[0]/G)+','+Math.floor(q[1]/G))||[]){const[A,B,c]=tri[k],w=(B[0]-A[0])*(c[1]-A[1])-(c[0]-A[0])*(B[1]-A[1]);if(Math.abs(w)<1e-9)continue;const s=((q[0]-A[0])*(c[1]-A[1])-(c[0]-A[0])*(q[1]-A[1]))/w,t=((B[0]-A[0])*(q[1]-A[1])-(q[0]-A[0])*(B[1]-A[1]))/w;if(s>-.001&&t>-.001&&s+t<1.001&&A[2]+(B[2]-A[2])*s+(c[2]-A[2])*t>q[2]+.09)return 0}return 1};
 const run=g=>{let c=[];const put=()=>{if(c.length>1){const l=rdp(c,.005);if(plen(l)>.06)b.line(l,{thin:1,...o,x:0,y:0,h:0,c:l.length>2?'c':'l'})}c=[]};for(let i=0;i<=M;i++){const q=g(i);if(q&&seen(q))c.push([q[0],q[1]]);else put()}put()};for(let k=0;k<=K;k++){run(i=>Q[i][k*SUB]);run(j=>Q[k*SUB][j])}if(strs(a)[0])b.text([0,Math.max(...Q.flat().filter(Boolean).map(q=>q[1]))+.3],strs(a)[0],.5,0)});
// ---------- 树、表格、流程图 ----------
def('tree 树',(b,a,o)=>{const s=strs(a)[0]||bad('树写成 "A(B(D,E),C)"');let i=0;const rd=()=>{let n='';while(i<s.length&&!'(),'.includes(s[i]))n+=s[i++];const k=[];if(s[i]=='('){i++;while(i<s.length&&s[i]!=')'){k.push(rd());if(s[i]==',')i++}i++}return{n:n.trim(),k}},T=rd();let x=0;const gap=o.gap||1.5,pl=(t,d)=>{t.r=Math.max(.42,b.w(t.n)/2+.16);if(!t.k.length){t.x=x+t.r;x+=Math.max(gap,2*t.r+.3)}else{t.k.forEach(k=>pl(k,d+1));t.x=(t.k[0].x+t.k.at(-1).x)/2}t.y=-d*1.7},dr=t=>{for(const k of t.k)if(k.n){const d=unit([k.x-t.x,k.y-t.y]);b.line([[t.x+d[0]*t.r,t.y+d[1]*t.r],[k.x-d[0]*k.r,k.y-d[1]*k.r]],{c:'l',arrow:o.arrow});dr(k)}b.circle([t.x,t.y],t.r);b.text([t.x,t.y],t.n)};pl(T,0);dr(T)});
def('table 表格',(b,a,o)=>{const R=strs(a).map(s=>s.split('|').map(q=>q.trim())),n=Math.max(...R.map(r=>r.length)),W=Array.from({length:n},(_,j)=>Math.max(1,...R.map(r=>b.w(r[j]||'')+.6))),h=1.05,X=[0];W.forEach(w=>X.push(X.at(-1)+w));const w=X.at(-1),H=R.length*h;for(let i=0;i<=R.length;i++)if(!o.three||i<2||i==R.length)b.line([[0,-i*h],[w,-i*h]],{c:'l',thick:o.three&&i!=1});if(!o.three)X.forEach(x=>b.line([[x,0],[x,-H]],{c:'l'}));R.forEach((r,i)=>r.forEach((t,j)=>b.text([(X[j]+X[j+1])/2,-(i+.5)*h],t)))});
function flow(b,src){const N=new Map(),E=[],dir=/^\s*(?:graph|flowchart)\s+(LR|RL)/.test(src)?1:0;const node=s=>{const m=/^\s*([\w\u4e00-\u9fff]+)\s*(?:(\(\[|\[\[|\(\(|\[\/|\[|\{|\()\s*"?([\s\S]*?)"?\s*(?:\]\)|\]\]|\)\)|\/\]|\]|\}|\)))?\s*$/.exec(s);if(!m)bad('流程图这里看不懂：'+s.trim().slice(0,20));let n=N.get(m[1]);if(!n)N.set(m[1],n={id:m[1],t:m[1],k:'['});if(m[3]!=null&&m[2]){n.t=m[3].replace(/<br\s*\/?>/g,'\\\\');n.k=m[2]}return n};
 for(const raw of src.split(/\n|;/).slice(0)){const l=raw.trim();if(!l||/^(graph|flowchart|style|class|classDef|subgraph|end|%%|direction)\b/.test(l)||l.startsWith('%%'))continue;const P=l.split(/\s*(--?\s*[^->|]+?\s*-->|-\.->|==>|-->|---|--)\s*(?:\|([^|]*)\|)?\s*/);let p=P[0].split('&').map(node);for(let i=1;i+2<P.length+0;i+=3){const q=P[i+2].split('&').map(node),m=/^--?\s*([^->|]+?)\s*-->$/.exec(P[i]),t=P[i+1]||(m&&m[1])||'';for(const u of p)for(const v of q)E.push({u,v,t,dash:/\./.test(P[i]),no:P[i]=='---'});p=q}}
 const L=[...N.values()];if(!L.length)bad('流程图是空的');
 // 分层：去掉回边后取最长路
 const st=new Map(),out=n=>E.filter(e=>e.u==n&&e.v!=n);const dfs=n=>{st.set(n,1);for(const e of out(n)){if(st.get(e.v)==1)e.back=1;else if(!st.has(e.v))dfs(e.v)}st.set(n,2)};L.forEach(n=>st.has(n)||dfs(n));L.forEach(n=>n.l=0);for(let z=0;z<L.length;z++)for(const e of E)if(!e.back&&e.u!=e.v)e.v.l=Math.max(e.v.l,e.u.l+1);
 const R=[];L.forEach(n=>(R[n.l]??=[]).push(n));R.forEach(r=>r.forEach((n,i)=>{const T=n.t.split('\\\\'),w=Math.max(...T.map(t=>b.w(t))),h=T.length*.95;[n.w,n.h]=n.k=='{'?[w*1.35+1.2,h+1.1]:[Math.max(1.6,w+.8),h+.35];n.o=i}));for(let z=0;z<8;z++)for(const r of z%2?R.slice().reverse():R){for(const n of r){const q=E.filter(e=>!e.back&&(z%2?e.u==n:e.v==n)).map(e=>z%2?e.v:e.u);if(q.length)n.o=q.reduce((s,m)=>s+m.o/(R[m.l].length),0)/q.length*r.length}r.sort((p,q)=>p.o-q.o).forEach((n,i)=>n.o=i+.01)}
 const S=n=>dir?n.h:n.w,gap=.9;R.forEach(r=>{let x=0;r.forEach(n=>{n.x=x+S(n)/2;x+=S(n)+gap});r.forEach(n=>n.x-=(x-gap)/2)});
 for(let z=0;z<24;z++)for(const r of z%2?R.slice().reverse():R){const want=r.map(n=>{const q=E.filter(e=>!e.back&&(e.u==n||e.v==n)).map(e=>e.u==n?e.v:e.u);return q.length?q.reduce((s,m)=>s+m.x,0)/q.length:n.x});r.forEach((n,i)=>n.x+=(want[i]-n.x)*.6);for(let k=0;k<3;k++)for(let i=1;i<r.length;i++){const d=(S(r[i-1])+S(r[i]))/2+gap-(r[i].x-r[i-1].x);if(d>0){r[i].x+=d/2;r[i-1].x-=d/2}}}
 const shoved=new Set();let y=0;R.forEach(r=>{const h=Math.max(...r.map(n=>dir?n.w:n.h));r.forEach(n=>{n.y=y+h/2});y+=h+(dir?1.6:1.15)});for(const[,id,dx,dy]of src.matchAll(/^\s*%%\s*@(\S+)\s+(-?[\d.]+)\s*,\s*(-?[\d.]+)/gm)){const n=N.get(id);if(!n)continue;shoved.add(n);if(dir){n.y+=+dx;n.x-=+dy}else{n.x+=+dx;n.y-=+dy}}const at=n=>dir?[n.y,-n.x]:[n.x,-n.y];
 for(const n of L){const i0=b.o.length;n.e=n.k=='{'?CMD.diamond(b,[at(n),n.t],{w:n.w,h:n.h}):n.k=='(['||n.k=='(('?CMD.oval(b,[at(n),n.t],{w:n.w}):n.k=='[/'?CMD.io(b,[at(n),n.t],{}):CMD.box(b,[at(n),n.t],{w:n.w,h:n.h,r:n.k=='('?.3:0});for(let j=i0;j<b.o.length;j++)b.o[j].e=b.ec|0;b.ec=(b.ec|0)+1;if(b.trace)b.parts.push({id:n.id,t:n.t,kind:'node'})}
 const xs=L.map(n=>n.x+S(n)/2),far=Math.max(...xs),near=Math.min(...L.map(n=>n.x-S(n)/2));let laneL=0,lane=0;for(const e of E){const o={dash:e.dash?'dash':0,arrow:e.no?'--':'->'},p=at(e.u),q=at(e.v);if(e.u==e.v){CMD.connect(b,[e.u.e,e.v.e,e.t],o);continue}
  if((shoved.has(e.u)||shoved.has(e.v))&&(e.back||(dir?e.v.y-e.v.w/2-e.u.y-e.u.w/2:e.v.y-e.v.h/2-e.u.y-e.u.h/2)<.45)){CMD.connect(b,[e.u.e,e.v.e,e.t],o);continue}
  if(e.back||e.v.l-e.u.l>1&&L.some(n=>n.l>e.u.l&&n.l<e.v.l&&Math.abs(n.x-(e.u.x+e.v.x)/2)<S(n)/2+.2)){const edgeR=n=>R[n.l].at(-1)==n,left=!(edgeR(e.u)&&edgeR(e.v))&&R[e.u.l][0]==e.u&&R[e.v.l][0]==e.v,sg=left?-1:1,X=left?near-.7-laneL++*.6:far+.7+lane++*.6,f=dir?v=>[v[1],-v[0]]:v=>[v[0],-v[1]],A=f([e.u.x+sg*S(e.u)/2,e.u.y]),B=f([e.v.x+sg*S(e.v)/2,e.v.y]),M=f([X,e.u.y]),K=f([X,e.v.y]);b.line([A,M],{...o,arrow:0,c:'l'});b.line([M,K],{...o,arrow:0,c:'l'});b.line([K,B],{...o,c:'l',arrow:e.no?0:'->'});if(e.t)b.text(add(A,dir?[.12,-.14]:[sg*.15,.14]),e.t,left?1:0,dir?1:0);continue}
  const n=dir?['e','w']:['s','n'];let A=e.u.e.at[n[0]],B=e.v.e.at[n[1]];const d=e.v.x-e.u.x;if(Math.abs(d)<.12){b.line([A,B],{...o,c:'l',arrow:e.no?0:'->'});if(e.t)b.text(add(lerp(A,B,.4),dir?[0,.12]:[.14,0]),e.t,dir?.5:0,dir?0:.5)}
  else if(e.u.k=='{'&&!dir){const C0=e.u.e.at[d>0?'e':'w'],M=[B[0],C0[1]];if(d>0?M[0]>C0[0]:M[0]<C0[0]){b.line([C0,M],{...o,arrow:0,c:'l'});b.line([M,B],{...o,c:'l',arrow:e.no?0:'->'});if(e.t)b.text([(C0[0]+M[0])/2,C0[1]+.12],e.t,.5,0)}else{const m=(A[1]+B[1])/2;b.line([A,[A[0],m]],{...o,arrow:0,c:'l'});b.line([[A[0],m],[B[0],m]],{...o,arrow:0,c:'l'});b.line([[B[0],m],B],{...o,c:'l',arrow:'->'});if(e.t)b.text([(A[0]+B[0])/2,m+.1],e.t,.5,0)}}
  else{const m=dir?(A[0]+B[0])/2:(A[1]+B[1])/2,U=dir?[m,A[1]]:[A[0],m],V=dir?[m,B[1]]:[B[0],m];b.line([A,U],{...o,arrow:0,c:'l'});b.line([U,V],{...o,arrow:0,c:'l'});b.line([V,B],{...o,c:'l',arrow:e.no?0:'->'});if(e.t)b.text(add(lerp(U,V,.5),[0,.1]),e.t,.5,0)}}}
// ---------- SVG ----------
function svgPath(d){const T=d.match(/[a-zA-Z]|[-+]?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/gi)||[],o=[];let i=0,x=0,y=0,sx=0,sy=0,c='',p=null,cur=0,lx=0,ly=0,pc='';const n=()=>+T[i++],flag=()=>{const s=T[i];if(/^[01]/.test(s)&&s.length>1){T[i]=s.slice(1);return+s[0]}i++;return+s},put=(X,Y)=>{p.p.push([X,Y]);x=X;y=Y},cub=(a,b,e,f,X,Y)=>{const u=x,v=y;p.c='c';for(let k=1;k<=14;k++){const t=k/14,s=1-t;p.p.push([s*s*s*u+3*s*s*t*a+3*s*t*t*e+t*t*t*X,s*s*s*v+3*s*s*t*b+3*s*t*t*f+t*t*t*Y])}x=X;y=Y;lx=e;ly=f};
 while(i<T.length){if(/[a-zA-Z]/.test(T[i][0])&&!/^[-+.\d]/.test(T[i]))c=T[i++];const r=c==c.toLowerCase(),C=c.toUpperCase(),X=()=>n()+(r?x:0),Y=()=>n()+(r?y:0);if(C=='M'){const a=X(),b=Y();p={p:[[a,b]],c:'l'};o.push(p);x=sx=a;y=sy=b;c=r?'l':'L'}else if(!p){bad('SVG 路径要从 M 开始')}else if(C=='L'){const a=X(),b=Y();put(a,b)}else if(C=='H')put(X(),y);else if(C=='V')put(x,Y());else if(C=='C'){const a=X(),b=Y(),e=X(),f=Y(),g=X(),h=Y();cub(a,b,e,f,g,h)}else if(C=='S'){const a=/[CS]/.test(pc)?2*x-lx:x,b=/[CS]/.test(pc)?2*y-ly:y,e=X(),f=Y(),g=X(),h=Y();cub(a,b,e,f,g,h)}else if(C=='Q'||C=='T'){let a,b;if(C=='Q'){a=X();b=Y()}else{a=/[QT]/.test(pc)?2*x-lx:x;b=/[QT]/.test(pc)?2*y-ly:y}const g=X(),h=Y();cub(x+(a-x)*2/3,y+(b-y)*2/3,g+(a-g)*2/3,h+(b-h)*2/3,g,h);lx=a;ly=b}
  else if(C=='A'){let rx=Math.abs(n()),ry=Math.abs(n());const ph=n()*D,la=flag(),sw=flag(),X1=X(),Y1=Y();if(!rx||!ry){put(X1,Y1)}else{const k=Math.cos(ph),s=Math.sin(ph),dx=(x-X1)/2,dy=(y-Y1)/2,a=k*dx+s*dy,b=-s*dx+k*dy;let q=a*a/rx/rx+b*b/ry/ry;if(q>1){q=Math.sqrt(q);rx*=q;ry*=q}const z=Math.max(0,(rx*rx*ry*ry-rx*rx*b*b-ry*ry*a*a)/(rx*rx*b*b+ry*ry*a*a)),m=(la==sw?-1:1)*Math.sqrt(z),u=m*rx*b/ry,v=-m*ry*a/rx,cx=k*u-s*v+(x+X1)/2,cy=s*u+k*v+(y+Y1)/2,t0=Math.atan2((b-v)/ry,(a-u)/rx);let dt=Math.atan2((-b-v)/ry,(-a-u)/rx)-t0;if(sw&&dt<0)dt+=2*PI;if(!sw&&dt>0)dt-=2*PI;const N=Math.max(4,Math.ceil(Math.abs(dt)/.22));p.c='c';for(let g=1;g<=N;g++){const t=t0+dt*g/N,e=rx*Math.cos(t),f=ry*Math.sin(t);p.p.push([k*e-s*f+cx,s*e+k*f+cy])}x=X1;y=Y1}}
  else if(C=='Z'){if(hyp(x-sx,y-sy)>1e-6)p.p.push([sx,sy]);p.z=1;x=sx;y=sy;c='L';if(i<T.length&&!/[a-zA-Z]/.test(T[i]))break}else i++;pc=C;if(i>60000)break}return o.filter(q=>q.p.length>1)}
const mm=(a,b)=>[a[0]*b[0]+a[2]*b[1],a[1]*b[0]+a[3]*b[1],a[0]*b[2]+a[2]*b[3],a[1]*b[2]+a[3]*b[3],a[0]*b[4]+a[2]*b[5]+a[4],a[1]*b[4]+a[3]*b[5]+a[5]];
const mat=s=>{let m=[1,0,0,1,0,0];for(const[,f,v]of(s||'').matchAll(/(\w+)\(([^)]*)\)/g)){const a=v.split(/[\s,]+/).filter(Boolean).map(Number),r=a[0]*D;m=mm(m,f=='translate'?[1,0,0,1,a[0],a[1]||0]:f=='scale'?[a[0],0,0,a[1]??a[0],0,0]:f=='rotate'?mm([Math.cos(r),Math.sin(r),-Math.sin(r),Math.cos(r),a[1]||0,a[2]||0],[1,0,0,1,-(a[1]||0),-(a[2]||0)]):f=='matrix'?a:f=='skewX'?[1,0,Math.tan(r),1,0,0]:f=='skewY'?[1,Math.tan(r),0,1,0,0]:[1,0,0,1,0,0])}return m};
const unesc=s=>s.replace(/<[^>]+>/g,'').replace(/&lt;/g,'<').replace(/&gt;/g,'>').replace(/&quot;/g,'"').replace(/&#(\d+);/g,(_,n)=>String.fromCodePoint(+n)).replace(/&nbsp;/g,' ').replace(/&amp;/g,'&').replace(/\s+/g,' ').trim();
function svg(b,src,W){const pat=new Set([...src.matchAll(/<pattern\b[^>]*\bid\s*=\s*["']([^"']+)/g)].map(q=>q[1])),pad=q=>q.replace(/[^\n]/g,' ');src=src.replace(/<!--[\s\S]*?-->/g,pad).replace(/<(defs|style|script|symbol|clipPath|mask|marker|pattern)\b[\s\S]*?<\/\1>/g,pad);const css={},vb=/viewBox\s*=\s*["']([^"']+)/.exec(src),wd=/<svg[^>]*\bwidth\s*=\s*["']?([\d.]+)/.exec(src),VB=vb?vb[1].split(/[\s,]+/).map(Number):[0,0,+(wd?.[1]||400),300],fs=[...src.matchAll(/font-size\s*[=:]\s*["']?([\d.]+)/g)].map(q=>+q[1]).sort((p,q)=>p-q),wd1=/<text/.test(src)?VB[2]*.78/(fs[fs.length>>1]||16):VB[2]/36,k=(W||Math.min(21,Math.max(6,wd1)))/VB[2],st=[{m:[k,0,0,-k,-VB[0]*k,VB[1]*k],s:{}}];const re=/<(\/?)([\w:]+)([^>]*?)(\/?)>/g;let m;
 const attr=s=>{const o={};for(const[,n,,v]of s.matchAll(/([\w:-]+)\s*=\s*(["'])([\s\S]*?)\2/g))o[n]=v;if(o.style)for(const q of o.style.split(';')){const[n,v]=q.split(':');if(v)o[n.trim()]=v.trim()}return o};
 let ei=0;const own=(j,a,b1,M,tag,t)=>{const n=++ei;for(;j<b.o.length;j++){b.o[j].n=n;b.o[j].e=n-1}if(b.trace)b.parts.push({kind:'svg',a,b:b1,M,tag,t})};
 while(m=re.exec(src)){const[,end,tag,as,self]=m,s0=m.index;if(tag=='svg'||tag=='g'||tag=='a'){if(end){if(st.length>1)st.pop()}else if(!self||tag=='g'){const a=attr(as),t=st.at(-1);if(!self)st.push({m:mm(t.m,mat(tag=='svg'?'':a.transform)),s:{...t.s,...Object.fromEntries(Object.entries(a).filter(([q])=>!/^(transform|id|x|y|width|height)$/.test(q)))}})}continue}if(end)continue;
  const a={...st.at(-1).s,...attr(as)},M=mm(st.at(-1).m,mat(attr(as).transform)),f=([x,y])=>[M[0]*x+M[2]*y+M[4],M[1]*x+M[3]*y+M[5]],v=n=>parseFloat(a[n])||0,z=Math.sqrt(Math.abs(M[0]*M[3]-M[1]*M[2]));if(a.display=='none'||a.visibility=='hidden'||a.opacity==='0')continue;
  const P0=st.at(-1).m,j0=b.o.length;if(tag=='text'){const e=src.indexOf('</text>',re.lastIndex),raw=src.slice(re.lastIndex,e<0?undefined:e),q=f([v('x'),v('y')]),fs=(parseFloat(a['font-size'])||16)*z,h={middle:.5,end:1}[a['text-anchor']]||0,mid=/middle|central/.test(a['dominant-baseline']||'');re.lastIndex=e<0?src.length:e+7;const sp=[...raw.matchAll(/<tspan([^>]*)>([\s\S]*?)<\/tspan>/g)];if(sp.length&&sp.some(s=>/\b(x|dy)\s*=/.test(s[1]))){let y=v('y');for(const s of sp){const t=attr(s[1]);y=t.y!=null?+t.y:y+(parseFloat(t.dy)||0)*(/em/.test(t.dy||'')?parseFloat(a['font-size'])||16:1);const g=f([t.x!=null?+t.x:v('x'),y]);b.text(g,unesc(s[2]),h,mid?.5:.22,{z:Math.max(.5,Math.min(1.6,fs*1.05))})}}else b.text([q[0],q[1]],unesc(raw),h,mid?.5:.22,{z:Math.max(.5,Math.min(1.6,fs*1.05))});own(j0,s0,re.lastIndex,P0,tag,sp.length>1?null:unesc(raw));continue}
  let L=[];if(tag=='path')L=svgPath(a.d||'');else if(tag=='line')L=[{p:[[v('x1'),v('y1')],[v('x2'),v('y2')]],c:'l'}];else if(tag=='rect'){const x=v('x'),y=v('y'),w=v('width'),h=v('height');if(!w||!h)continue;if(w>=VB[2]*.98&&h>=VB[3]*.98)continue;L=[{p:[[x,y],[x+w,y],[x+w,y+h],[x,y+h],[x,y]],c:'l',z:1}]}else if(tag=='circle'||tag=='ellipse'){const rx=v('r')||v('rx'),ry=v('r')||v('ry');L=[{p:arcPts([v('cx'),v('cy')],rx,-110,262,ry),c:'o',z:1}]}else if(tag=='polyline'||tag=='polygon'){const n=(a.points||'').match(/-?[\d.]+(?:e-?\d+)?/g)||[],p=[];for(let i=0;i+1<n.length;i+=2)p.push([+n[i],+n[i+1]]);if(tag=='polygon'&&p.length)p.push(p[0]);L=[{p,c:p.length>12?'c':'l',z:tag=='polygon'}]}else continue;
  const fl=a.fill&&a.fill!='none'&&!/^(#fff(fff)?|white|transparent)$/i.test(a.fill),none=a.stroke==null||a.stroke=='none',dark=fl&&/^(#0|#1|#2|#3|black|currentColor)/i.test(a.fill);if(none&&a.fill=='none')continue;const c=toCol(none?a.fill:a.stroke);
  const i0=b.o.length;L.forEach((q,i)=>{const p=q.p.map(f),s={c:q.c,col:c,thick:parseFloat(a['stroke-width'])>=3.5,dash:a['stroke-dasharray']&&a['stroke-dasharray']!='none'&&!q.z?'dash':a['stroke-dasharray']&&a['stroke-dasharray']!='none'?'dash':0};if(q.z&&q.c=='l'&&p.length>2)b.shut.push([p,b.o.length]);if(q.c=='l'&&p.length>2&&!s.dash)for(let j=1;j<p.length;j++)b.line([p[j-1],p[j]],{...s,c:'l'});else b.line(q.c=='c'?rdp(p,.008):p,s);if(i==L.length-1&&a['marker-end'])b.head(p.at(-1),b.back(p,.3),.28,s);if(!i&&a['marker-start'])b.head(p[0],b.back(p.slice().reverse(),.3),.28,s);if(q.z&&/^url\(/.test(a.fill||'')){if(pat.has(a.fill.replace(/^url\(\s*["']?#|["']?\s*\)$/g,'')))b.fill([p],'hatch',{col:none?'':c})}else if(q.z&&fl&&(dark||none)){const A=Math.abs(p.reduce((t,u,j)=>{const w=p[(j+1)%p.length];return t+u[0]*w[1]-w[0]*u[1]},0))/2;if(A<.5)b.fill([p],'solid',{col:c,gap:.05});else if(dark)b.fill([p],'hatch',{col:c})}});for(let j=i0+1;j<b.o.length;j++)b.o[j].g=b.o[i0].g;own(i0,s0,re.lastIndex,P0,tag)}}
// 颜色归到几支常用的笔
function toCol(s){if(!s)return'';let m=/^#([0-9a-f]{3,8})$/i.exec(s),r,g,b;if(m){let h=m[1];if(h.length<6)h=[...h].map(c=>c+c).join('');[r,g,b]=[0,2,4].map(i=>parseInt(h.slice(i,i+2),16))}else if(m=/rgba?\(([^)]+)\)/.exec(s))[r,g,b]=m[1].split(/[\s,]+/).map(Number);else return COL[s.toLowerCase()]??'';const x=Math.max(r,g,b),n=Math.min(r,g,b);if(x-n<45)return'';return r==x?(g>r*.62?COL.orange:b>r*.6?COL.purple:COL.red):g==x?COL.green:r>b*.55?COL.purple:COL.blue}
// ---------- 读命令 ----------
const FLAGS={'虚线':['dash','dash'],dashed:['dash','dash'],dash:['dash','dash'],'点线':['dash','dot'],dotted:['dash','dot'],'点划线':['dash','dashdot'],dashdot:['dash','dashdot'],'粗':['thick',1],'细':['thin',1],thick:['thick',1],thin:['thin',1],'->':['arrow','->'],'<-':['arrow','<-'],'<->':['arrow','<->'],'--':['arrow','--'],'-|':['route','-|'],'|-':['route','|-'],'填充':['fill','hatch'],fill:['fill','hatch'],'网格':['grid',1],'刻度':['ticks',1],'闭合':['closed',1],'翻转':['flip',1],'反面':['below',1],'透明':['see',1]};
for(const c in COL)FLAGS[c]=['col',COL[c]];
const KEYS=new Set('x y z t theta w h r n i u v at size pos off ang gap bend via rot fill color col levels max step h xlabel ylabel xticks yticks ticks poles zeros labels left right top bottom dash style unit O'.split(' ')),RAW=new Set('i u v at left right top bottom xlabel ylabel labels xticks yticks color col fill dash style'.split(' '));
function words(s){const o=[];let w='',d=0,q='';for(const c of s){if(q){w+=c;if(c==q)q='';continue}if(c=='"'){q=c;w+=c;continue}if('(['.includes(c))d++;if(')]'.includes(c))d--;if(/\s/.test(c)&&d<=0){if(w)o.push(w);w=''}else w+=c}if(q)bad('引号没有成对');if(d>0)bad('括号没有成对');if(w)o.push(w);
 const r=[];for(let i=0;i<o.length;i++){const t=o[i],p=r.at(-1);if(p&&!/^"/.test(p)&&!(p in FLAGS)&&(/^[-+*\/^]$/.test(t)||/[-+*\/^]$/.test(p)&&!/^["<]|->$|--$/.test(p)||(t=='='||/[^<>=!]=$/.test(p))&&!/^"/.test(p)))r[r.length-1]+=t;else r.push(t)}return r}
function args(b,W,cmd){const o={},a=[],raw=[],val=[];for(const[k0,w]of W.entries()){if(w in FLAGS&&!(w in b.env)){const[k,v]=FLAGS[w];o[k]=v;continue}
  const m=/^([A-Za-z]\w*)=(?!=)([\s\S]+)$/.exec(w);if(m&&!(/^(plot|函数|画函数|graph|implicit|隐函数|方程|surface|曲面)$/.test(cmd)&&/^[xyzr]$/.test(m[1])&&!/^[^"]*:/.test(m[2])&&!/^\[/.test(m[2]))&&(KEYS.has(m[1])||!/[xyz]/.test(m[1])||cmd)){let[,k,v]=m;if(k=='color'||k=='style'&&v in COL)k='col';if(k=='style')k='dash';
   if(/^".*"$/.test(v))v=v.slice(1,-1);else if(RAW.has(k)&&!/^[([]/.test(v)&&!(k=='at'&&v in b.env)){if(/^-?[\d.]+$/.test(v))v=+v}else if(/^[^"(]*:/.test(v)||/^.+:.+$/.test(v)&&!/\?/.test(v))v=v.split(':').map(q=>expr(q)(b.env));else v=expr(v)(b.env);if(k=='col')v=COL[v]??(/^#[0-9a-f]{3,6}$/i.test(v)?v:'');if(k=='dash'&&!DASH[v])v=v=='solid'?0:'dash';o[k]=v;continue}
  if(/^".*"$/.test(w)){a.push(w.slice(1,-1));raw.push(w);continue}raw.push(w);
  if(/^(plot|函数|画函数|graph|implicit|隐函数|方程|contour|等高线|等势线|field|场|向量场|area|面积|曲边|surface|曲面|bode|伯德图|波特图|nyquist|奈氏图|奈奎斯特图|response|阶跃响应|时域响应)$/.test(cmd))continue;
  if(/^(stem|离散|脉冲)$/.test(cmd)&&/\b[nkx]\b/.test(w)&&!/^\(/.test(w))continue;
  if(/^[A-Za-z]\w*$/.test(w)&&!(w in b.env)&&!(w in CONST)&&/^(npn|simple|zig|cn|ac|polar|equal|box|xlog|ylog|smooth|hollow|double|percent|values|slope|same|open|closed|joined|plain|impulse|three|big|arc|cw|to|flip|flipy|below|unit|grid|ticks)$/.test(w)){o[w]=1;raw.pop();continue}
  const v=expr(w)(b.env);a.push(v);val.push([k0+1,w,v])}return[a,o,raw,val]}
// 把带 { } 的多行整理成树
function blocks(src){const L=[];src.split('\n').forEach((l,i)=>{let s='',q=0,c0=0;for(let k=0;k<l.length;k++){const c=l[k];if(c=='"'||c=='“'||c=='”')q=!q;if(!q&&(c=='#'&&!/[0-9a-f]{3}/i.test(l.slice(k+1,k+4))||c=='/'&&l[k+1]=='/'))break;if(!q&&(c=='{'||c=='}')){if(s.trim())L.push([s.trim(),i,c0+s.search(/\S/)]);L.push([c,i,k]);s=''}else if(!q&&(c==';'||c=='；')){if(s.trim())L.push([s.trim(),i,c0+s.search(/\S/)]);s=''}else{if(!s)c0=k;s+=c}}if(s.trim())L.push([s.trim(),i,c0+s.search(/\S/)])});let k=0;const rd=()=>{const o=[];while(k<L.length){const[s,i,c]=L[k++];if(s=='}'){o.end=[i,c];return o}if(s=='{'){const p=o.at(-1);const c=rd();if(p)p.body=c;else o.push(...c)}else o.push({s,i,c})}return o};return rd()}
function run(b,list){for(const q of list){if(++b.steps>20000)bad('画的东西太多了');b.cur=q;try{one(b,q)}catch(e){if(!(e instanceof Oops)&&!(e instanceof RangeError))b.err.push({line:q.i,msg:'这一行没能画出来：'+(e.message||e)});else b.err.push({line:q.i,msg:e instanceof RangeError?'这个函数绕回自己了，算不完':e.message})}}}
function one(b,q){const s=NORM(q.s);let m;
 if(m=/^(?:for|重复)\s+([A-Za-z_]\w*)\s*(?:=|in)\s*([\s\S]+)$/.exec(s)){const p=m[2].split(/:|\.\./).map(v=>expr(v)(b.env)),[x,y,z]=p.length>2?[p[0],p[2],p[1]]:[p[0],p[1],1];if(!z||(y-x)/z>5000)bad('循环次数太多');const old=b.env,lp=b.loop;b.loop=q;for(let v=x;z>0?v<=y+1e-9:v>=y-1e-9;v+=z){b.env=Object.create(old);b.env[m[1]]=v;run(b,q.body||[]);}b.env=old;b.loop=lp;return}
 if(m=/^(?:if|如果)\s+([\s\S]+)$/.exec(s)){if(expr(m[1])(b.env))run(b,q.body||[]);return}
 if(m=/^([A-Za-z_\u0370-\u03ff][\w]*)\(([\w\s,\u0370-\u03ff]+)\)\s*=(?!=)\s*([\s\S]+)$/.exec(s)){const v=m[2].split(',').map(x=>x.trim()),f=expr(m[3]),E=b.env;b.env[m[1]]=(...a)=>{const e=Object.create(E);v.forEach((k,i)=>e[k]=a[i]);return f(e)};return}
 let name='';if((m=/^([A-Za-z_\u4e00-\u9fff][\w\u4e00-\u9fff']*)\s*=(?!=)\s*([\s\S]+)$/.exec(s))&&!/^(x|y)$/.test(m[1])){const W=words(m[2]);if(W[0] in CMD&&W.length>1&&!(W[0] in b.env&&/^[-+*\/]/.test(W[1]))){name=m[1];return exec(b,W,name)}const v=b.env[m[1]]=expr(m[2])(b.env);if(Array.isArray(v))b.defs[m[1]]={q,e:m[2],v,loop:b.loop};return}
 exec(b,words(s),'')}
function exec(b,W,name){const cmd=W[0];if(!(cmd in CMD)){const k=Object.keys(CMD).find(c=>c.toLowerCase()==cmd.toLowerCase()&&c.length>1);if(!k)bad(`不认识 “${cmd}”`);W=[k,...W.slice(1)]}if(/^(颜色|color)$/.test(cmd)){b.st.col=COL[W[1]]??'';return}if(cmd=='view'||cmd=='视角')b.viewed=1;const[a,o,raw,val]=args(b,W.slice(1),W[0]),i=b.o.length,sh=b.shut.length,map=b.map,proj=b.proj;let r=CMD[W[0]](b,a,o,W[0],raw);
 if(HULL.has(W[0])&&b.o.length>i)b.shut.push([hull(b.o.slice(i).flatMap(q=>q.p||[])),i]);
 // move=(dx,dy)：没有位置可写的图（树、表格、柱状图）整个挪开
 if(Array.isArray(o.move)){const d=o.move,mv=q=>add(q,d);for(let j=i;j<b.o.length;j++){const q=b.o[j];if(q.p)q.p=q.p.map(mv);else{q.x+=d[0];q.y+=d[1];if(q.alts)q.alts=q.alts.map(v=>[v[0]+d[0],v[1]+d[1],v[2],v[3]])}}for(let j=sh;j<b.shut.length;j++)b.shut[j][0]=b.shut[j][0].map(mv);if(r?.c){const e=r.edge;r={...r,c:mv(r.c),at:Object.fromEntries(Object.entries(r.at||{}).map(([k,v])=>[k,mv(v)])),...(e?{edge:x=>mv(e(x))}:{})}}}
 for(let j=i;j<b.o.length;j++)b.o[j].e=b.ec|0;b.ec=(b.ec|0)+1;if(b.trace)b.parts.push({q:b.cur,W,name,o,val,map,proj,r,loop:b.loop});if(name)b.env[name]=r&&r.c?r:bad(`“${W[0]}” 不能起名字`)}
const HULL=new Set();for(const n in CMD)if(CMD[n].sym)HULL.add(n);
def('color 颜色',(b,a,o)=>{b.st.col=o.col||''});def('off 回到平面',b=>{b.map=null;b.box=null});def('style 样式',(b,a,o)=>{Object.assign(b.st,o)});def('textsize 字号',(b,a)=>{b.tz=a[0]||1});def('unit3 立体比例',(b,a)=>{b.k3=a[0]||1});
// 早先写死的两张示意图，原文里是 @fig1、@fig2
const OLD={fig1:String.raw`line (11,-.1) (11,5.2)
text (6.4,4.8) "媒质1　$n_1$"
text (16,4.8) "媒质2　$n_2$"
text (6.6,3.5) "入射波"
arrow (2.4,2.9) (10.8,2.9)
text (6.6,1.5) "反射波"
arrow (10.8,.9) (2.4,.9)
text (15.4,3.5) "透射波"
arrow (11.2,2.9) (19.6,2.9)
text (12.6,.2) "分界面"`,fig2:String.raw`line (2,1.7) (22,1.7)
arrow (12,1.7) (12,5.6)
text (13,5.2) "$-z$"
arrow (18.6,5.4) (12.15,1.8)
arrow (11.85,1.8) (5.4,5.4)
text (17.6,3.4) "入射波"
text (5.8,3.4) "反射波"
text (20.4,2.4) "空气"
text (20,.7) "理想导体"
text (3.2,2.4) "$z=0$"
arrow (12.1,.8) (14.6,.8)
text (15.6,.8) "$+x$"`};
// 入口。opt: {measure(文字)→宽, width 最宽}
function draw(src,opt={}){const b=new Board(opt.measure);b.trace=opt.trace;src=String(src).trim();src=OLD[src]||src;try{if(/^<\?xml|^<svg|<svg[\s>]/.test(src))svg(b,src,opt.svg);else if(/^\s*(graph|flowchart)\s+(TD|TB|LR|RL|BT)/.test(src))flow(b,src);else run(b,blocks(src))}catch(e){b.err.push({line:0,msg:e instanceof Oops?e.message:'没能画出来：'+e.message})}
 b.settle();
 // 收边：算出外框，y 翻成向下，左上角归零
 let x0=1/0,x1=-1/0,y0=1/0,y1=-1/0;const see=(x,y)=>{x0=Math.min(x0,x);x1=Math.max(x1,x);y0=Math.min(y0,y);y1=Math.max(y1,y)};const o=b.o.slice(0,6000);for(const q of o){if(q.p)for(const p of q.p)see(p[0],p[1]);else{const w=b.measure(q.t)*q.z,h=q.z*1.05;see(q.x-w*q.h,q.y-h*q.v);see(q.x+w*(1-q.h),q.y+h*(1-q.v))}}
 if(!o.length)return{o:[],w:0,h:0,err:b.err.length||!src?b.err:[{line:0,msg:'没有画出东西，看看范围是不是太小，或者函数算不出数'}]};return{o:o.map(q=>q.p?{...q,p:q.p.map(([x,y])=>[x-x0,y1-y])}:{...q,x:q.x-x0,y:y1-q.y}),w:x1-x0,h:y1-y0,x0,y1,err:b.err,...(b.trace?{b}:{})}}
// ---------- 改图：选中一个部件，改的是代码，图重新生成 ----------
// 部件编号 e：第几条画出东西的命令（循环里的每一遍各算一个）。位置都用画板坐标，y 向上
const FREE=/^(text|文字|label|标注)$/,ONE=/^(force|力|vector|向量|速度)$/,EACH=/^(dot|点|points|散点|hollow|空心点|term|接线端|端子|hinge|铰|铰链)$/,LINK=/^(connect|连接|link)$/,HANG=/^(dim|尺寸|angle|角|brace|大括号|hatch|阴影|fill|填充)$/,GRAPH=/^(plot|函数|画函数|graph|implicit|隐函数|方程|area|面积|曲边|contour|等高线|等势线|field|场|向量场|asymptote|渐近线|vline|竖线|hline|横线|drop|投影线|stem|离散|脉冲|smith|史密斯圆图|surface|曲面|grid|网格)$/;
const NUMS=[[/^(rect|矩形|box|方框|block|框|mass|滑块|oval|起止|terminal|圆角框|diamond|判断|菱形|io|输入输出|平行四边形)$/,['宽','高']],[/^(circle|圆|state|状态|node|结点|pulley|滑轮|wheel|轮|gear|齿轮|sphere|球|moment|力偶|力矩|转向)$/,['半径']],[/^(ellipse|椭圆)$/,['横半径','竖半径','转角']],[/^(arc|弧)$/,['半径','起角','止角']],[/^(cylinder|圆柱|cone|圆锥|frustum|圆台)$/,['半径','高','上半径']],[/^(cuboid|长方体|cube|正方体)$/,['长','宽','高']],[/^(incline|斜面)$/,['长','角度']],[/^(lens|凸透镜|concave|凹透镜)$/,['半高']],[/^(load|均布载荷|分布载荷)$/,['起高','止高']]];
const OPTS={w:'宽',h:'高',r:'半径',rot:'转角',off:'离开',gap:'斜线间距',ang:'斜线角度',n:'个数',size:'大小',bend:'弯',head:'箭头大小'};
const r2=v=>String(+v.toFixed(2)),flat2=v=>Array.isArray(v)&&(v.length==2||v.length==3)&&v.every(fin),ptOf=v=>flat2(v)?v:v&&!Array.isArray(v)&&v.c?v:null;
// 逗号分开，不管括号里的
const split=s=>{const o=[''];let d=0,q=0;for(const c of s){if(c=='"')q=!q;if(!q&&'(['.includes(c))d++;if(!q&&')]'.includes(c))d--;if(c==','&&!d&&!q)o.push('');else o[o.length-1]+=c}return o};
const whole=s=>{if(s[0]!='('||!s.endsWith(')'))return 0;let d=0;for(let i=0;i<s.length;i++){if(s[i]=='(')d++;if(s[i]==')'&&!--d)return i==s.length-1}return 0};
const plus=(t,d)=>{t=t.trim();if(Math.abs(d)<.005)return t;if(/^-?[\d.]+$/.test(t))return r2(+t+d);const m=/^([\s\S]*[\w)\]'])([+-][\d.]+)$/.exec(t);if(m&&!/\d[eE]$/.test(m[1])&&!/[*\/^]\s*[\w.()]*$/.test('')){const v=+m[2]+d;return Math.abs(v)<.005?m[1]:m[1]+(v<0?'-':'+')+r2(Math.abs(v))}if(/[?<>=&|]/.test(t))t='('+t+')';return t+(d<0?'-':'+')+r2(Math.abs(d))};
// 一个点的写法加上位移
const shiftW=(w,d)=>{if(whole(w)){const p=split(w.slice(1,-1));if(p.length==d.length)return'('+p.map((t,i)=>plus(t,d[i])).join(',')+')'}const m=/^([\s\S]+)\+(\([^()]*\))$/.exec(w);if(m&&split(m[2].slice(1,-1)).length==d.length){const q=shiftW(m[2],d);return/^\((-?0,?)+\)$/.test(q)?m[1]:m[1]+'+'+q}return(/^[A-Za-z_\u4e00-\u9fff][\w.\u4e00-\u9fff']*$|\)$/.test(w)&&!/[?<>]/.test(w)?w:'('+w+')')+'+('+d.map(r2).join(',')+')'};
// 画板上的位移换成这个点自己坐标里的位移：坐标轴里是数据，立体里先走 y、z
function local3(p,v,d){const b={map:p.map,proj:p.proj},f=v.length>2?q=>b.proj.f(q):b.map||(q=>q);if(v.length==2&&!b.map)return d;const a=f(v),T=[a[0]+d[0],a[1]+d[1]],ax=v.length>2?(()=>{const g=i=>{const q=v.slice();q[i]+=1;const z=f(q);return[z[0]-a[0],z[1]-a[1]]},X=g(0),Y=g(1),Z=g(2),dt=(m,n)=>Math.abs(m[0]*n[1]-m[1]*n[0]);return dt(Y,Z)>=dt(X,Z)*.8?[1,2]:[0,2]})():[0,1];let q=v.slice();for(let k=0;k<12;k++){const c=f(q),e=[T[0]-c[0],T[1]-c[1]];if(hyp(...e)<1e-6)break;const J=ax.map(i=>{const h=Math.max(1e-6,Math.abs(q[i])*1e-5),z=q.slice();z[i]+=h;const g=f(z);return[(g[0]-c[0])/h,(g[1]-c[1])/h]}),D0=J[0][0]*J[1][1]-J[1][0]*J[0][1];if(!fin(D0)||Math.abs(D0)<1e-12)break;q[ax[0]]+=(e[0]*J[1][1]-J[1][0]*e[1])/D0;q[ax[1]]+=(J[0][0]*e[1]-J[0][1]*e[0])/D0}return q.map((x,i)=>x-v[i])}
const spot=(p,v)=>{if(!Array.isArray(v))return v.c;if(v.length>2)return p.proj.f(v);return p.map?p.map(v):v};
// 这条命令里哪些词是位置：k 第几个词，v 值，at 画在哪，ref 引用了谁（点的名字 / 元件的接点）
const spots=(b,p)=>{if(!p.val)return[];let L=p.val.filter(([,,v])=>ptOf(v));if(ONE.test(p.W[0]))L=L.slice(0,1);return L.map(([k,w,v])=>({k,w,v,at:spot(p,v),def:/^[A-Za-z_\u4e00-\u9fff][\w\u4e00-\u9fff']*$/.test(w)&&flat2(v)&&b.defs[w]&&!b.defs[w].loop?w:null,tied:!flat2(v)||/^[A-Za-z_\u4e00-\u9fff][\w\u4e00-\u9fff']*\.[a-zA-Z]/.test(w)&&/^[\w.\u4e00-\u9fff']+$/.test(w)}))};
const can=(b,p)=>{if(p.kind)return'';const c=p.W[0];if(LINK.test(c))return'这条线跟着两头的图形走，挪两头的图形就行';if(GRAPH.test(c)&&!(p.val||[]).some(q=>flat2(q[2])))return'它的位置由算式决定，改右边的算式';if(/^(surface|曲面)$/.test(c))return'';const L=spots(b,p);if(!L.length)return p.map&&!p.o.move&&!CMD[c]?'它的位置由算式决定，改右边的算式':'';if(L.every(q=>q.tied))return'两头都接在别的元件上，挪那个元件它会跟着走';if(HANG.test(c)&&L.every(q=>q.tied||q.def)&&!/^(dim|尺寸)$/.test(c))return'它跟着图上的点走，挪那些点就行';return''};
const run1=(src,opt)=>{src=String(src).trim();src=OLD[src]||src;const r=draw(src,{...opt,trace:1});return{src,r,b:r.b}};
const kindOf=s=>/^<\?xml|^<svg|<svg[\s>]/.test(s)?'svg':/^\s*(graph|flowchart)\s+(TD|TB|LR|RL|BT)/.test(s)?'flow':'code';
const segOf=(src,q)=>{const L=src.split('\n');let a=0;for(let i=0;i<q.i;i++)a+=L[i].length+1;return[a+q.c,a+q.c+q.s.length]};
const wordsOf=p=>{const o=[];for(const w of p.W)o.push(w);return o},text0=(p,W)=>(p.name?p.name+' = ':'')+W.join(' ');
const TAGS={rect:'矩形',circle:'圆',ellipse:'椭圆',line:'线',path:'路径',polyline:'折线',polygon:'多边形',text:'文字'};
// 给界面用：图、每个部件的名字、能改的数、能拖的点
function parts(src,opt={}){const{r,b,src:s}=run1(src,opt),kind=kindOf(s);if(!b)return{...r,parts:[]};const P=b.parts.map((p,id)=>{if(p.kind=='node')return{id,title:'框',fields:[{k:'t',t:'text',label:'文字',v:p.t.replace(/\\\\/g,' ')}],pts:[],flags:null,why:'',del:0,code:null};
  if(p.kind=='svg'){const a=s.slice(p.a,p.b),col=toCol((/\b(?:stroke|fill)\s*[=:]\s*["']?\s*(#[0-9a-f]+|[a-z]+)/i.exec(a)||[])[1]);return{id,title:TAGS[p.tag]||'形状',fields:p.t!=null?[{k:'t',t:'text',label:'文字',v:p.t}]:[],pts:[],flags:{col},why:'',del:1,code:null}}
  const c=p.W[0],F=[],L=spots(b,p),lab=(NUMS.find(q=>q[0].test(c))||[])[1]||[];let ni=0,ti=0;const nt=p.W.filter(w=>/^".*"$/.test(w)).length;p.W.forEach((w,k)=>{if(!k)return;if(/^".*"$/.test(w)){F.push({k:'w'+k,t:'text',label:nt>1?'文字 '+ ++ti:'文字',v:w.slice(1,-1)})}else if(/^-?[\d.]+$/.test(w)&&!GRAPH.test(c))F.push({k:'w'+k,t:'num',label:lab[ni++]||'数值',v:w});else{const m=/^([a-z]\w*)=(-?[\d.]+)$/i.exec(w);if(m&&OPTS[m[1]])F.push({k:'o'+k,t:'num',label:OPTS[m[1]],v:m[2]})}});
  if(!nt&&/^(rect|矩形|box|方框|circle|圆|line|线|arrow|箭头|wire|导线|R|L|C|V|I|D)$/.test(c)||!nt&&CMD[c]?.sym)F.unshift({k:'+t',t:'text',label:'文字',v:''});
  const G=GRAPH.test(c)||/^(axes|坐标轴|坐标系)$/.test(c);return{id,grp:b.parts.findIndex(z=>z.q===p.q),title:CMD[c].zh||c,name:p.name||'',line:p.q.i,loop:!!p.loop,fields:F,pts:L.filter(q=>!q.tied).map(q=>({k:q.k,x:q.at[0],y:q.at[1]})),flags:{dash:p.o.dash||0,thick:p.o.thick?1:p.o.thin?-1:0,col:p.o.col||'',fill:!!p.o.fill,...(/^(line|线|wire|导线|arrow|箭头|curve|曲线|arc|弧|connect|连接)$/.test(c)?{arrow:p.o.arrow||(/arrow|箭头/.test(c)?'->':'')}:{})},shape:/^(rect|矩形|box|方框|block|框|circle|圆|ellipse|椭圆|polygon|多边形|triangle|三角形|curve|曲线)$/.test(c),why:can(b,p),del:1,code:text0(p,p.W),math:G}});
 const{b:_,...rest}=r;P.forEach((p,i)=>p.grp??=i);return{...rest,kind,parts:P,shut:b.shut.map(([p,i])=>[b.o0?.[i]?.e??-1,p])}}
// 点着谁：离线条最近的；都不沾就看点在哪个闭合的形状里，取最小的。D 是 parts() 给的，坐标是画板的
const near2=(q,x,y)=>{let m=1e9;for(let i=1;i<q.length;i++){const[a,b]=[q[i-1],q[i]],X=b[0]-a[0],Y=b[1]-a[1],l=X*X+Y*Y,t=l?Math.max(0,Math.min(1,((x-a[0])*X+(y-a[1])*Y)/l)):0;m=Math.min(m,hyp(x-a[0]-X*t,y-a[1]-Y*t))}return m};
const wordBox=(q,ms)=>{const w=ms(q.t)*q.z,h=q.z*(/frac/.test(q.t)?1.7:.95);return[q.x-w*q.h,q.y-h*(1-q.v),q.x+w*(1-q.h),q.y+h*q.v]};
function pickAt(D,X,Y,tol=.3,ms=est){const x=X-D.x0,y=D.y1-Y;let best=-1,m=tol;for(const q of D.o){if(q.e==null||!D.parts[q.e])continue;let d;if(q.p)d=near2(q.p,x,y)+(q.f?tol*.75:0);else{const b=wordBox(q,ms);d=hyp(Math.max(0,b[0]-x,x-b[2]),Math.max(0,b[1]-y,y-b[3]))*.8}if(d<m){m=d;best=q.e}}if(best>=0)return best;let A=1/0;for(const[e,p]of D.shut)if(e>=0&&D.parts[e]&&within([X,Y],[p])){const a=area(p);if(a<A){A=a;best=e}}return best}
function pickIn(D,X0,Y0,X1,Y1,ms=est){const a=[Math.min(X0,X1)-D.x0,D.y1-Math.max(Y0,Y1),Math.max(X0,X1)-D.x0,D.y1-Math.min(Y0,Y1)],B=new Map();for(const q of D.o){if(q.e==null||!D.parts[q.e])continue;const b=q.p?box4(q.p):wordBox(q,ms),o=B.get(q.e);B.set(q.e,o?[Math.min(o[0],b[0]),Math.min(o[1],b[1]),Math.max(o[2],b[2]),Math.max(o[3],b[3])]:b)}const o=[];for(const[e,b]of B){const cx=(b[0]+b[2])/2,cy=(b[1]+b[3])/2;if(b[0]>=a[0]-.1&&b[1]>=a[1]-.1&&b[2]<=a[2]+.1&&b[3]<=a[3]+.1||cx>a[0]&&cx<a[2]&&cy>a[1]&&cy<a[3]&&(b[2]-b[0])*(b[3]-b[1])<(a[2]-a[0])*(a[3]-a[1])*1.6)o.push(e)}return o}
const ADD={box:'rect (X,Y) "" w=2 h=1.2',circle:'circle (X,Y) 0.6',line:'line (X-1,Y) (X+1,Y)',arrow:'arrow (X-1,Y) (X+1,Y)',text:'text (X,Y) "文字"'};
const fresh=(k,x,y)=>ADD[k].replace(/"" /,'').replace(/\(X([+-]\d)?,Y\)/g,(_,d)=>`(${r2(x+(+d||0))},${r2(y)})`);

// 改一处，返回新代码。op.t：move 挪 | pt 挪一个点 | set 改一项 | flag 改样式 | del | dup | line 整条重写 | open 拆开循环 | add
function edit(src,op,opt={}){const T=run1(src,opt),b=T.b;src=T.src;const kind=kindOf(src);if(op.t=='add'){if(kind!='code')return{code:src,msg:'这种图不能直接加，先在代码里写'};return{code:src.replace(/\s*$/,'')+'\n'+op.s,add:1}}
 if(!b)return{code:src};const E=(op.e||[]).filter(i=>b.parts[i]),cut=(L,f)=>{for(const[x,y,t]of L.sort((m,n)=>n[0]-m[0]))src=src.slice(0,x)+t+src.slice(y);return{code:src,...f}};if(!E.length)return{code:src};
 if(kind=='flow'){if(op.t=='move'){for(const i of E){const id=b.parts[i].id,re=new RegExp('^([ \\t]*%%\\s*@'+id+'\\s+)(-?[\\d.]+)\\s*,\\s*(-?[\\d.]+)[ \\t]*$','m'),m=re.exec(src);src=m?src.replace(re,(_,h,x,y)=>h+r2(+x+op.d[0])+','+r2(+y+op.d[1])):src.replace(/\s*$/,'')+'\n%% @'+id+' '+r2(op.d[0])+','+r2(op.d[1])}return{code:src}}
  if(op.t=='set'){const p=b.parts[E[0]],esc=p.id.replace(/[.*+?^${}()|[\]\\]/g,'\\$&'),re=new RegExp('(^|[^\\w\\u4e00-\\u9fff@])('+esc+'\\s*)(\\(\\[|\\[\\[|\\(\\(|\\[\\/|\\[|\\{|\\()([\\s\\S]*?)(\\]\\)|\\]\\]|\\)\\)|\\/\\]|\\]|\\}|\\))'),v=op.v.replace(/[\[\]{}()"|]/g,'');src=re.test(src)?src.replace(re,(_,a,i,o,t,c)=>a+i+o+v+c):src.replace(new RegExp('(^|[^\\w\\u4e00-\\u9fff@])'+esc+'(?![\\w\\u4e00-\\u9fff])'),(m)=>m+'['+v+']');return{code:src}}return{code:src,msg:'流程图里请改代码'}}
 if(kind=='svg'){const L=[];for(const i of E){const p=b.parts[i],s=src.slice(p.a,p.b);if(op.t=='del')L.push([p.a,p.b,'']);else if(op.t=='dup')L.push([p.b,p.b,svgShift(s,p.M,[.6,-.6])]);else if(op.t=='move')L.push([p.a,p.b,svgShift(s,p.M,op.d)]);else if(op.t=='set'&&p.t!=null){const v=op.v.replace(/&/g,'&amp;').replace(/</g,'&lt;');L.push([p.a,p.b,s.replace(/>([\s\S]*)<\/text>/,(_,q)=>/<tspan/.test(q)?'>'+q.replace(/(<tspan[^>]*>)[\s\S]*?(<\/tspan>)/,(_,x,y)=>x+v+y)+'</text>':'>'+v+'</text>')])}else if(op.t=='flag'&&op.k=='col'){const c=op.v||'#1c1d22',at=p.tag=='text'?'fill':'stroke',re=new RegExp('\\b'+at+'\\s*=\\s*(["\'])[^"\']*\\1');L.push([p.a,p.b,re.test(s)?s.replace(re,`${at}="${c}"`):s.replace(/^<\w+/,m=>m+` ${at}="${c}"`)])}}
  // 框里的字跟着框走
  if(op.t=='move'&&op.tie!==0){const S=E.map(i=>shutOf(b,i)).filter(Boolean);b.parts.forEach((p,i)=>{if(E.includes(i)||p.tag!='text')return;const o=b.o.find(q=>q.e==i);if(o&&S.some(R=>within(mid0(b,o),[R])))L.push([p.a,p.b,svgShift(src.slice(p.a,p.b),p.M,op.d)])})}return cut(L)}
 // 命令：一处写法只改一次（循环里、几条命令共用的点）
 const segs=new Map(),W=p=>{const k=p.q.i+':'+p.q.c;let g=segs.get(k);if(!g)segs.set(k,g={p,W:p.W.slice(),done:new Set()});return g},defs=new Map(),out=[];
 const flush=()=>{const L=[];for(const g of segs.values())if(!g.cut&&g.ch){const[x,y]=segOf(src,g.p.q);L.push([x,y,text0(g.p,g.W)])}for(const[n,t]of defs){const d=b.defs[n],[x,y]=segOf(src,d.q);L.push([x,y,n+' = '+t])}return cut([...L,...out])};
 const nudge=(p,q,d)=>{const v=local3(p,q.v,d);if(q.def&&!FREE.test(p.W[0])&&!HANG.test(p.W[0])){if(!defs.has(q.def))defs.set(q.def,shiftW(b.defs[q.def].e.trim(),v));return}const g=W(p);if(g.done.has(q.k))return;g.done.add(q.k);g.ch=1;g.W[q.k]=shiftW(g.W[q.k],v)};
 if(op.t=='move'||op.t=='pt'){const d=op.d,hot=[],same=(a,c)=>hyp(a[0]-c[0],a[1]-c[1])<.02;let any=0;for(const i of E){const p=b.parts[i],c=p.W[0],L=spots(b,p);if(op.t=='pt'){const q=L.find(q=>q.k==op.k);if(q){nudge(p,q,d);hot.push(q.at);any=1}continue}if(can(b,p))continue;any=1;
   if(/^(dim|尺寸)$/.test(c)&&L.length>1&&L.every(q=>q.tied||q.def)){const u=perp(unit(sub(L[1].at,L[0].at))),g=W(p),o=g.W.findIndex(w=>/^off=/.test(w)),v='off='+r2((p.o.off??.7)+u[0]*d[0]+u[1]*d[1]);o<0?g.W.push(v):g.W[o]=v;g.ch=1;continue}
   let M=L.filter(q=>!q.tied);if(M.length&&EACH.test(c)&&M.length>1&&op.at)M=[M.reduce((m,q)=>hyp(...sub(q.at,op.at))<hyp(...sub(m.at,op.at))?q:m)];
   if(!L.length){const g=W(p);if(g.done.has('m'))continue;g.done.add('m');g.ch=1;const ax=/^(axes|坐标轴|坐标系|pie|饼图)$/.test(c),k=ax?'at':'move',o=g.W.findIndex(w=>new RegExp('^'+k+'=').test(w)),v=o<0?'(0,0)':g.W[o].slice(k.length+1),z=k+'='+shiftW(v,d);o<0?g.W.push(z):g.W[o]=z;continue}
   for(const q of M){nudge(p,q,d);hot.push(q.at)}
   const R=shutOf(b,i);if(R&&op.tie!==0)b.parts.forEach((p,j)=>{if(E.includes(j)||!FREE.test(p.W[0]))return;const q=spots(b,p)[0];if(q&&!q.tied&&!q.def&&within(q.at,[R]))nudge(p,q,d)})}
  // 连在同一个点上的一起动
  if(op.tie!==0)b.parts.forEach((p,j)=>{if(E.includes(j)&&op.t=='move')return;for(const q of spots(b,p))if(!q.tied&&!q.def&&hot.some(h=>same(h,q.at)))nudge(p,q,d)});if(!any)return{code:src,msg:can(b,b.parts[E[0]])};return flush()}
 const p=b.parts[E[0]],g=W(p);
 if(op.t=='set'){const k=op.k,v=String(op.v);g.ch=1;if(k=='+t'){if(v)g.W.push('"'+v.replace(/"/g,'')+'"')}else{const n=+k.slice(1);if(k[0]=='o')g.W[n]=g.W[n].replace(/=.*/,'='+(+v||0));else if(/^"/.test(g.W[n])){const t=v.replace(/"/g,'');if(t||g.W.filter(w=>/^"/.test(w)).length>1)g.W[n]='"'+t+'"';else g.W.splice(n,1)}else g.W[n]=String(+v||0)}return flush()}
 if(op.t=='flag'){for(const i of E){const p=b.parts[i],g=W(p);if(g.done.has('f'))continue;g.done.add('f');g.ch=1;const K=op.k=='thick'?['thick','thin']:[op.k];g.W=g.W.filter((w,k)=>!k||!(w in FLAGS&&K.includes(FLAGS[w][0])||K.some(q=>w.startsWith(q+'='))||op.k=='col'&&/^color=/.test(w)));const v=op.v;if(op.k=='dash'&&v)g.W.push(v===1?'dash':v);if(op.k=='thick'&&v)g.W.push(v>0?'thick':'thin');if(op.k=='col'&&v)g.W.push(Object.keys(COL).find(c=>/^[a-z]/.test(c)&&COL[c]==v)||'col='+v);if(op.k=='fill'&&v)g.W.push('fill');if(op.k=='arrow'){if(/^(arrow|箭头)$/.test(g.W[0])&&v!='->')g.W[0]=v?g.W[0]:'line';if(v&&!(/^(arrow|箭头)$/.test(g.W[0])&&v=='->'))g.W.push(v);if(LINK.test(g.W[0])&&!v)g.W.push('--')}}return flush()}
 if(op.t=='line'){const[x,y]=segOf(src,p.q);return cut([[x,y,op.v.replace(/\n/g,' ').trim()||text0(p,p.W)]])}
 if(op.t=='dup'){const g2=p.W.slice(),L=spots(b,p);for(const q of L)g2[q.k]=q.tied&&!Array.isArray(q.v)?g2[q.k]:shiftW(g2[q.k],local3(p,Array.isArray(q.v)?q.v:q.v.c,[.8,-.8]));if(!L.length)g2.push('move=(0.8,-0.8)');const[,y]=segOf(src,p.q);return cut([[y,y,'\n'+g2.join(' ')]],{dup:E[0]+1})}
 if(op.t=='open'){const q=p.loop,m=/^(?:for|重复)\s+([A-Za-z_]\w*)\s*(?:=|in)\s*([\s\S]+)$/.exec(NORM(q.s));if(!m||!q.body?.end)return{code:src};let v;try{v=m[2].split(/:|\.\./).map(z=>expr(z)(b.env))}catch{return{code:src,msg:'这个循环拆不开'}}const[x,y,z]=v.length>2?[v[0],v[2],v[1]]:[v[0],v[1],1],n=Math.floor((y-x)/z+1e-9)+1;if(!(n>0&&n<=60))return{code:src,msg:'这个循环太长，拆不开'};const a=segOf(src,q)[0],e=segOf(src,{i:q.body.end[0],c:q.body.end[1],s:'}'})[1],raw=src.slice(a,e),bd=raw.slice(raw.indexOf('{')+1,raw.lastIndexOf('}')).split('\n').map(l=>l.trim()).filter(Boolean),re=new RegExp('(?<![\\w.])'+m[1]+'(?![\\w(])','g'),L=[];for(let k=0;k<n;k++){const t=r2(x+k*z);for(const l of bd)L.push(l.split('"').map((q,i)=>i%2?q:q.replace(re,(+t<0?'('+t+')':t))).join('"'))}return cut([[a,e,L.map(tidyL).join('\n')]],{opened:1})}
 if(op.t=='del'){const gone=new Set(E);for(const i of E){const p=b.parts[i];if(p.name)b.parts.forEach((q,j)=>{if(gone.has(j)||!q.val)return;for(const[k,w,v]of q.val){if(!new RegExp('(?<![\\w.])'+p.name+'(?![\\w])').test(w))continue;if(flat2(v)){const g=W(q);g.W[k]='('+v.map(r2).join(',')+')';g.ch=1}else gone.add(j)}});if(p.name)for(const n in b.defs)if(!defs.has(n)&&new RegExp('(?<![\\w.])'+p.name+'(?![\\w])').test(b.defs[n].e))defs.set(n,'('+b.defs[n].v.map(r2).join(',')+')')}const done=new Set();for(const i of gone){const p=b.parts[i],k=p.q.i+':'+p.q.c;if(segs.has(k))segs.get(k).cut=1;if(done.has(k))continue;done.add(k);let[x,y]=segOf(src,p.q);const a=src.lastIndexOf('\n',x-1)+1,z=src.indexOf('\n',y),e=z<0?src.length:z;if(!src.slice(a,x).trim()&&!src.slice(y,e).trim()){x=a;y=z<0?e:e+1}else{while(/[;；\s]/.test(src[y]||'')&&src[y]!='\n')y++}out.push([x,y,''])}return flush()}
 return{code:src}}
// 拆循环以后 0+0.5 这样的算一算
const tidyL=l=>l.split('"').map((s,i)=>i%2?s:s.replace(/\(([^()]*)\)/g,(m,q)=>{const p=split(q);if(p.length<2)return m;return'('+p.map(t=>{if(!/^[-+*\/\d.\s]+$/.test(t)||/^\s*-?[\d.]+\s*$/.test(t))return t.trim();try{return r2(expr(t)({}))}catch{return t}}).join(',')+')'})).join('"');
const shutOf=(b,e)=>{let r=null,A=0;for(const[p,i]of b.shut)if(b.o0?.[i]?.e===e){const a=area(p);if(a>A){A=a;r=p}}return r},mid0=(b,q)=>[q.x,q.y];
const svgShift=(s,M,d)=>{const k=M[0]*M[3]-M[1]*M[2]||1,x=(d[0]*M[3]-M[2]*d[1])/k,y=(M[0]*d[1]-M[1]*d[0])/k,re=/\btransform\s*=\s*(["'])([\s\S]*?)\1/;const tag=/^<[^>]*>/.exec(s)[0],m=re.exec(tag),f=(a,b)=>`translate(${r2(a)} ${r2(b)})`;if(!m)return s.replace(/^<\w+/,t=>`${t} transform="${f(x,y)}"`);const q=/^\s*translate\(\s*(-?[\d.]+)[\s,]*(-?[\d.]+)?\s*\)/.exec(m[2]);return tag.replace(re,`transform="${q?f(+q[1]+x,(+q[2]||0)+y)+m[2].slice(q[0].length):f(x,y)+' '+m[2]}"`)+s.slice(tag.length)};
const SAMPLES=[
['函数',[['正弦曲线',String.raw`axes x=-4:7.4 y=-1.6:1.6 xticks="-\pi@-pi,\pi@pi,2\pi@2*pi" yticks=[-1,1]
plot sin(x) "$y=\sin x$"
plot cos(x) dash blue "$y=\cos x$"`],
['抛物线与面积',String.raw`axes x=-1:4 y=-1:5 ticks
f(x)=x^2-2*x+1
plot f(x) "$y=x^2-2x+1$"
area f(x) x=1:3 "$S$"
drop (3,f(3)) "3" "4"`],
['分段与间断',String.raw`axes x=-3:4 y=-2:4
plot x+1 x=-3:1
plot (x-2)^2 x=1:4
hollow (1,2)
dot (1,1)
drop (1,2) "1" "2"`],
['渐近线',String.raw`axes x=-5:6 y=-5:6 equal w=7
plot (x+1)/(x-1) "$y=\frac{x+1}{x-1}$"
asymptote x=1 "$x=1$"
asymptote y=1 "$y=1$"`],
['椭圆与切线',String.raw`axes x=-4:4.4 y=-2.8:3 equal w=8
implicit x^2/9+y^2/4=1
F=(sqrt(5),0)
dot (-sqrt(5),0) F "F_1" "F_2" at=below
plot 2*sqrt(2)-2/3*x x=0.6:4.3 "$l$"
dot (3/sqrt(2),sqrt(2)) "P"`],
['极坐标',String.raw`polar max=2
plot r=1+cos(t) thick`],
['参数方程',String.raw`axes x=-1:14 y=-1:3 equal w=11 yticks=[2]
plot (t-sin(t),1-cos(t)) t=0:4*pi "摆线"`],
['对数坐标',String.raw`axes x=1:10000 y=0.01:10 xlog ylog box grid xlabel="$f$ / Hz" ylabel="$|H|$"
plot 5/sqrt(1+(x/200)^2) thick`],
['向量场',String.raw`axes x=-3:3 y=-3:3 equal w=7
field (-y,x)
plot (2*cos(t),2*sin(t)) t=0:2*pi dash`],
['等势线',String.raw`axes x=-3:3 y=-2:2 equal w=8
contour 1/sqrt((x-1)^2+y^2+0.02)-1/sqrt((x+1)^2+y^2+0.02) levels=[-2,-1,-0.5,-0.2,0.2,0.5,1,2]
dot (1,0) (-1,0) "$+q$" "$-q$"`]]],
['电路',[['RC 电路',String.raw`V (0,3) (0,0) "u_s"
SW (0,3) (2.4,3) "S"
R (2.4,3) (5,3) "R" i="i"
C (5,3) (5,0) "C" u="u_C"
wire (5,0) (0,0)`],
['共射放大',String.raw`Q = npn (4,3)
R (1,6) (1,3) "R_{B1}"
R (1,3) (1,0) "R_{B2}"
wire (1,3) Q.b
R (4.3,6) Q.c "R_C"
R Q.e (4.3,0) "R_E"
wire (1,6) (4.3,6)
wire (1,0) (4.3,0)
vcc (2.6,6)
gnd (2.6,0)
C (-1.4,3) (1,3) "C_1"
C Q.c (7,3.9) "C_2"
term (-1.4,3) "u_i"
term (7,3.9) "u_o" at=right
dot (1,3) Q.c`],
['反相放大器',String.raw`U = opamp (4,0)
R (0,0.45) U.minus "R_1"
wire (2.4,0.45) (2.4,2)
R (2.4,2) (5.6,2) "R_f"
wire (5.6,2) (5.6,0)
wire U.out (6.6,0)
wire U.plus (2.8,-1)
gnd (2.8,-1)
term (0,0.45) "u_i"
term (6.6,0) "u_o" at=right
dot (2.4,0.45) (5.6,0)`],
['MOS 反相器',String.raw`P = pmos (2,2.1) simple "M_p"
N = nmos (2,-0.1) simple "M_n"
wire P.s+(0,0) (2.3,1)
wire P.g (0.6,2.1)
wire N.g (0.6,-0.1)
wire (0.6,2.1) (0.6,-0.1)
wire (0.6,1) (-0.2,1)
wire (2.3,1) (3.6,1)
vcc P.d "V_{DD}"
gnd N.s
term (-0.2,1) "v_i"
term (3.6,1) "v_o" at=right
dot (2.3,1) (0.6,1)`],
['桥式整流',String.raw`AC (-5,-2.9) (-5,2.9) "u"
A=(0,2)
B=(2,0)
E=(0,-2)
K=(-2,0)
D K A "D_1"
D A B "D_2"
D E B "D_3" below
D K E "D_4" below
wire (-5,2.9) (0,2.9) A
wire (-5,-2.9) (0,-2.9) E
R (4.2,0) (4.2,-3.8) "R_L"
wire B (4.2,0)
wire (4.2,-3.8) (-3,-3.8) (-3,0) K
dot A B E K`],
['戴维南等效',String.raw`battery (0,0) (0,2.6) "U_{oc}"
R (0,2.6) (3,2.6) "R_{eq}"
wire (0,0) (3,0)
term (3,2.6) "a" at=right
term (3,0) "b" at=right
R (4.6,2.6) (4.6,0) "R_L"`],
['变压器',String.raw`T = transformer (0,0) "n:1"
AC (-2.6,-1) (-2.6,1) "u_1"
wire (-2.6,1) T.a
wire (-2.6,-1) T.b
D T.c (2.8,1) "D"
C (2.8,1) (2.8,-1) "C" polar
wire T.d (4.4,-1)
wire (2.8,1) (4.4,1)
R (4.4,1) (4.4,-1) "R"`],
['555 芯片',String.raw`U = ic (0,0) "555" w=4.4 h=4.6 left="TRIG,THR,DIS" right="OUT,CV" top="VCC,RST" bottom="GND"
gnd U.GND
vcc U.VCC
term U.OUT "u_o" at=right
C U.CV+(0.6,0) U.CV+(0.6,-1.4) "C"
wire U.CV U.CV+(0.6,0)
gnd U.CV+(0.6,-1.4)`]]],
['数字',[['半加器',String.raw`X = xor (4,2)
Y = and (4,0)
wire (0,2.36) X.a
wire (0,1.64) X.b
wire (1.2,2.36) (1.2,0.36)
wire (1.2,0.36) Y.a
wire (0.7,1.64) (0.7,-0.36)
wire (0.7,-0.36) Y.b
wire X.out (6,2)
wire Y.out (6,0)
dot (1.2,2.36) (0.7,1.64)
term (0,2.36) (0,1.64) "A" "B"
term (6,2) (6,0) "S" "C" at=right`],
['时序图',String.raw`wave "CLK" "pppppppp"
wave "EN" "0.1...0."
wave "DATA" "x.=.=.x." "D0,D1"
wave "Q" "0..1..0."`],
['D 触发器分频',String.raw`F = dff (3,0)
wire (0,-0.6) F.clk
wire F.q (6,0.6)
wire F.nq (4.8,-0.6)
wire (4.8,-0.6) (4.8,-1.9)
wire (4.8,-1.9) (1,-1.9)
wire (1,-1.9) (1,0.6)
wire (1,0.6) F.d
term (0,-0.6) "CP"
term (6,0.6) "Q" at=right`],
['状态机',String.raw`A = state (0,0) "$S_0$"
B = state (4,0) "$S_1$"
K = state (2,-3) "$S_2$" double
connect A B "1" bend=25
connect B A "0" bend=25
connect B K "1"
connect K A "0"
connect A A "0"`],
['卡诺图',String.raw`table "AB\\CD|00|01|11|10" "00|1|0|0|1" "01|0|1|1|0" "11|0|1|1|0" "10|1|0|0|1"`]]],
['信号',[['伯德图',String.raw`bode 100/(s*(0.1*s+1)*(0.01*s+1)) w=0.1:1000`],
['奈奎斯特图',String.raw`nyquist 4/((s+1)*(0.5*s+1)*(0.2*s+1))`],
['阶跃响应',String.raw`response 25/(s^2+3*s+25) t=0:4`],
['零极点图',String.raw`pz poles=[(0.5,0.6),(0.5,-0.6)] zeros=[(0,0),(-1,0)] unit max=1.6`],
['离散序列',String.raw`axes x=-2:9 y=-1.3:1.3 xlabel="$n$" ylabel="$x[n]$" xticks=[1,2,3,4,5,6,7,8]
stem sin(n*pi/4)`],
['冲激与频谱',String.raw`axes x=-5:5 y=0:1.3 xlabel="$\omega$" ylabel="$X(j\omega)$" xticks="-\omega_0@-3,\omega_0@3" h=3
脉冲 (-3,1) (3,1)
plot abs(sinc(x*2))*0.6 dash blue`],
['史密斯圆图',String.raw`smith (0.5,1) "$z_L$"`],
['反馈系统',String.raw`S = circle (1.8,0) 0.3
G = box (4.6,0) "$G(s)$"
H = box (4.6,-2.2) "$H(s)$"
arrow (0,0) S.w "$R(s)$"
connect S G "$E(s)$"
arrow G.e (8.4,0) "$C(s)$"
wire (7.2,0) (7.2,-2.2)
arrow (7.2,-2.2) H.e
wire H.w (1.8,-2.2)
arrow (1.8,-2.2) S.s
text (1.35,0.4) "$+$"
text (2.2,-0.6) "$-$"
dot (7.2,0)`]]],
['力学',[['简支梁',String.raw`A=(0,0)
B=(8,0)
beam A B
pin A+(0,-0.11) "A"
roller B+(0,-0.11) "B"
load (0,0) (4,0) 0.8 "q"
force (6,0.11) (0,-1.4) "F" to
dim (0,-1) (4,-1) "a" off=-0.6
dim (4,-1) (8,-1) "a" off=-0.6`],
['斜面受力',String.raw`S = incline (0,0) 6 30 "$\theta$"
P = S.m
u=(cos(pi/6),sin(pi/6))
n=(-sin(pi/6),cos(pi/6))
M=P+n*0.5
polygon P-u*0.7 P+u*0.7 P+u*0.7+n P-u*0.7+n
force M (0,-2) "$mg$"
force M n*1.9 "$N$"
force M u*1.7 "$f$"`],
['弹簧振子',String.raw`wall (0,0) at=left h=1.8
spring (0,0.35) (3.4,0.35) "k"
damper (0,-0.35) (3.4,-0.35) "c" below
m = box (4.4,0) "m" w=2 h=1.5
wall (0,-0.75) (8,-0.75) flip
force m.e (1.5,0) "$F(t)$"
arrow (4.4,1.2) (5.9,1.2) "$x$"`],
['滑轮',String.raw`wall (0,4) (3,4)
W = pulley (1.5,2.6) 0.7
wire (1.5,4) (1.5,2.6)
wire (0.8,2.6) (0.8,0.6)
wire (2.2,2.6) (2.2,-0.4)
box (0.8,0) "$m_1$" w=1.1 h=1.2
box (2.2,-1.1) "$m_2$" w=1.1 h=1.4`],
['弯矩图',String.raw`axes x=0:8 y=-5:1 xlabel="" ylabel="$M$" yticks=[-4] xticks="A@0,C@4,B@8"
plot -iff(x<4,x,8-x) "$\frac{Fl}{4}$"
area -iff(x<4,x,8-x) x=0:8 gap=0.35`],
['桁架',String.raw`A=(0,0)
B=(3,0)
E=(6,0)
K=(1.5,2.4)
G=(4.5,2.4)
line A B E G K A
line K B G
pin A "A"
roller E "B"
hinge B K G
force K (0,-1.5) "F" to`],
['齿轮传动',String.raw`gear (0,0) 1.6 "$z_1$"
gear (2.75,0) 1.1 "$z_2$"
moment (0,0) 0.6 "$\omega_1$"`],
['应力单元',String.raw`rect (0,0) 2 2
force (1,0) (1.3,0) "$\sigma_x$"
force (-1,0) (-1.3,0) "$\sigma_x$"
force (0,1) (0,1.3) "$\sigma_y$"
force (0,-1) (0,-1.3) "$\sigma_y$"
arrow (1.2,-0.8) (1.2,0.8) "$\tau$"
arrow (-1.2,0.8) (-1.2,-0.8)
arrow (-0.8,1.2) (0.8,1.2)
arrow (0.8,-1.2) (-0.8,-1.2)`]]],
['流程',[['流程图',String.raw`flowchart TD
A([开始]) --> B[/输入 n/]
B --> C{n 是偶数?}
C -->|是| D[n = n / 2]
C -->|否| E[n = 3n + 1]
D --> F{n = 1?}
E --> F
F -->|否| C
F -->|是| G([结束])`],
['系统框图',String.raw`flowchart LR
A[传感器] --> B[放大]
B --> C[滤波]
C --> D[A/D]
D --> E[单片机]`],
['二叉树',String.raw`tree "8(3(1,6(4,7)),10(,14))"`],
['图与最短路',String.raw`A = node (0,0) "A"
B = node (3,1.6) "B"
C1 = node (3,-1.6) "C"
E = node (6,0) "D"
connect A B "4" --
connect A C1 "2" --
connect B C1 "1" --
connect B E "5" --
connect C1 E "8" --`],
['网络分层',String.raw`for i=0:3 {
 rect (0,i) 4 1
}
text (0,3) "应用层"
text (0,2) "传输层"
text (0,1) "网络层"
text (0,0) "链路层"
brace (2.1,3.4) (2.1,-0.4) "TCP/IP"`]]],
['立体',[['空间曲面',String.raw`surface z=x^2-y^2 x=-2:2 y=-2:2 "$z=x^2-y^2$"`],
['波纹',String.raw`surface z=cos(3*sqrt(x^2+y^2))*exp(-0.25*(x^2+y^2)) x=-3:3 y=-3:3 n=22`],
['球坐标',String.raw`axes3 3.2 3.4 3.4
sphere (0,0,0) 2.2
P=(1.1,1.3,1.4)
arrow (0,0,0) P "$\vec{r}$"
line P (1.1,1.3,0) dash
line (0,0,0) (1.1,1.3,0) dash
dot P "P"`],
['圆柱与圆锥',String.raw`cylinder (0,0,0) 1.4 3 "h"
cone (0,5,0) 1.5 3.2`],
['长方体',String.raw`B = cuboid (0,0,0) 2.6 4 2.4
line B.p1 B.p8 dash
dim B.p5 B.p7 "a" off=-0.5`],
['平面波',String.raw`axes3 2.4 9 2.4 labels="x,z,y"
E(t)=1.6*sin(t)
plot (0,t,1.6*sin(t)) t=0:8 red
plot (1.6*sin(t),t,0) t=0:8 blue
for k=0:16 {
 line (0,k/2,0) (0,k/2,1.6*sin(k/2)) thin red
 line (0,k/2,0) (1.6*sin(k/2),k/2,0) thin blue
}
text (0,1.6,2) "$\vec{E}$" red
text (2.4,1.6,0) "$\vec{H}$" blue`]]],
['几何',[['圆周角',String.raw`O=(0,0)
A=polar(2.6,200)
B=polar(2.6,-20)
C1=polar(2.6,80)
circle O 2.6
polygon A B C1
line A O B dash
angle A C1 B "$\alpha$"
angle A O B "$2\alpha$" r=0.5
dot O A B C1 "O" "" "" ""
text A "A" at=left
text B "B" at=right
text C1 "C" at=up`],
['勾股定理',String.raw`A=(0,0)
B=(4,0)
C1=(0,3)
polygon A B C1
angle B A C1
brace B A "b"
dim A C1 "a" off=0.7
line C1 B "c"`],
['凸透镜成像',String.raw`lens (0,0) 1.9
line (-6,0) (6,0) dashdot
arrow (-4,0) (-4,1.4) thick
ray (-4,1.4) (0,1.4) (4,-1.4)
ray (-4,1.4) (4,-1.4)
arrow (4,0) (4,-1.4) thick
dot (-2,0) (2,0) "F" "F'"
text (-4,-0.1) "物" at=below
text (4,0.1) "像" at=above`],
['折射定律',String.raw`mid1=(0,0)
line (-4,0) (4,0)
line (0,2.6) (0,-2.6) dash
ray (-2.4,2.4) (0,0)
ray (0,0) (1.3,-2.5)
ray (0,0) (2.4,2.4) red
angle (0,1) (0,0) (-1,1) "$\theta_1$" r=0.9
angle (0,-1) (0,0) (1.3,-2.5) "$\theta_2$" r=1.1
text (-3.6,0.5) "$n_1$"
text (-3.6,-0.5) "$n_2$"`],
['能带图',String.raw`curve (0,3) (2.4,3) (3.6,2.2) (4.4,1.6) (7,1.6) "$E_C$"
curve (0,1.4) (2.4,1.4) (3.6,0.6) (4.4,0) (7,0) "$E_V$"
line (0,0.9) (7,0.9) dash "$E_F$" pos=0.08
brace (0.5,1.4) (0.5,3) "$E_g$" flip
text (1.2,-0.8) "P 区"
text (5.8,-0.8) "N 区"`],
['苯环与结构式',String.raw`B = benzene (0,0) 1.1
bond B.p1 B.p1+(0,0.9)
text B.p1+(0,1.2) "OH"
bond B.p5 B.p5+(0.9,-0.5)
text B.p5+(1.4,-0.6) "$CH_3$"`]]],
['统计',[['柱状图',String.raw`bars 12 19 8 15 "一,二,三,四" values`],
['直方图与正态',String.raw`axes x=-3.5:3.5 y=0:0.5 h=4.6 xlabel="$x$" ylabel="$f(x)$" xticks="-\sigma@-1,\mu@0,\sigma@1"
plot gauss(x) thick
area gauss(x) x=-1:1 "68%"`],
['散点与拟合',String.raw`axes x=0:6 y=0:8 box ticks grid xlabel="$U$ / V" ylabel="$I$ / mA"
points (1,1.5) (2,2.4) (3,4.1) (4,5) (5,6.6)
plot 1.29*x+0.05 red`],
['饼图',String.raw`pie 45 30 15 10 "硅,砷化镓,氮化镓,其他" percent`],
['三线表',String.raw`table "序号|电压/V|电流/mA" "1|1.0|2.1" "2|2.0|4.0" "3|3.0|6.2" three`]]]];
const DOC=String.raw`你来帮我写“手迹”的画图代码，它会被画成手绘风格。只输出一个代码块，格式是：
@draw 图="图 1 名字"
（每行一条命令）
@end
规则：坐标 (x,y)，y 向上，一格约等于一个汉字宽，整张图控制在宽 16、高 10 以内。标注写在英文双引号里，数学用 $…$（LaTeX）；带下标的短标注如 "R_1" 可以省略 $。算式支持 + - * / ^ sin cos exp sqrt ln abs iff(条件,a,b) 等；可以写变量 a=2、点 A=(1,2)、函数 f(x)=x^2、循环 for i=0:5 { … }。点可以加减：A+(1,0)。图形可以起名再用它的接点：U=opamp (3,0) 之后写 U.out。
样式词写在末尾：dash 虚线、dot 点线、dashdot、thick、thin、red、blue、green、-> 箭头、fill 斜线填充。
基本：line A B C；arrow A B "字"；curve A B C D；polygon A B C；rect (中心) 宽 高；circle (圆心) 半径；ellipse (圆心) a b；arc (圆心) r 起角 止角；dot A "A" at=up；text (x,y) "字"；dim A B "10"；angle A 顶点 B "$\theta$"；brace A B "字"；hatch A B C D；path "SVG 的 d"。
函数：先写 axes x=-5:5 y=-2:2（可加 ticks grid box equal xlog ylog xlabel="…" ylabel="…" xticks="\pi@pi,2\pi@2*pi"），再写 plot sin(x) "$y=\sin x$"；plot x^2 x=0:2；plot r=1+cos(t)；plot (cos(t),sin(t)) t=0:2*pi；implicit x^2+y^2=4；area f(x) g(x) x=0:1；asymptote x=1；drop (1,2) "x_0" "y_0"；points (1,2) (3,4)；data；stem；field (-y,x)；contour x^2-y^2；bars 1 2 3 "甲,乙,丙"；pie 30 70 "甲,乙" percent。
电路（两端元件都写 名字 起点 终点 "标注"，可加 i="i_1" u="u_1" below）：R L C V I AC battery D DZ LED SW fuse lamp ammeter voltmeter Z RP VC IC crystal；wire A B C；gnd A；vcc A "V_{CC}"；term A "u_i"；dot A。多端（放在一个点上，用接点连线）：opamp(plus minus out) npn pnp(b c e) nmos pmos(g d s) and or not nand nor xor(a b out) dff(d clk q nq) transformer(a b c d) ic (x,y) "555" left="A,B" right="C" top="VCC" bottom="GND"（接点是引脚名）。可加 rot=90 flip。
力学：beam A B；pin A；roller A；wall A B；spring A B "k"；damper A B；force A (方向) "F"（加 to 表示箭头落在 A）；load A B 高 "q"；moment A；incline (x,y) 长 角度；pulley；gear；hinge。光学：lens (x,y) 高；ray A B C；mirror A B。化学：benzene (x,y) 1；bond A B n=2。
信号与控制：bode 10/(s*(s+1)) w=0.1:100；nyquist …；response …  t=0:10；pz poles=[(-1,1),(-1,-1)] zeros=[(0,0)]；smith (0.5,1) "z_L"；wave "CLK" "pppp"；wave "D" "x.=.=." "D0,D1"。
框图：B=box (x,y) "字"；diamond；oval；state；connect A B "字" bend=25。也可以整段写 mermaid（flowchart TD …），会自动排版。tree "A(B,C(D,E))"；table "a|b" "1|2"。
立体：三个数的点 (x,y,z) 自动投影；axes3 3 4 3；sphere (0,0,0) 2；cylinder (0,0,0) 1 3；cone；cuboid (0,0,0) 2 3 2；surface z=x^2-y^2 x=-2:2 y=-2:2；view 35 28 换视角。
如果上面的命令画不了，就在 @draw 和 @end 之间直接放一整段 <svg viewBox=…>…</svg>，只用线条、路径和文字，不用渐变和图片。
我要画的是：`;
// 手机 App 用：进出都是文字，图留在这边
let held=null;const APP={parts(c,m){held=parts(c,{measure:m});return JSON.stringify({kind:held.kind||'code',err:held.err,parts:held.parts.map(p=>({...p,loop:!!p.loop,flags:p.flags&&{...p.flags,...(p.flags.dash!==undefined?{dash:p.flags.dash||''}:{})}}))})},pick:(x,y,t,m)=>held?.o.length?pickAt(held,x,y,t,m):-1,inside:(a,b,c,d,m)=>JSON.stringify(held?.o.length?pickIn(held,a,b,c,d,m):[]),edit(c,op,m){const r=edit(c,JSON.parse(op),{measure:m});return JSON.stringify({code:r.code,msg:r.msg||'',opened:!!r.opened})}};
G.SHOUJI_DRAW={app:APP,draw,parts,edit,pickAt,pickIn,fresh,expr,samples:SAMPLES,doc:DOC,commands:()=>Object.keys(CMD)};
})(typeof globalThis!='undefined'?globalThis:this);
