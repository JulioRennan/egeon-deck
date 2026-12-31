"""Peças da receita: cor, recorte da folha, grade, contorno e olhos."""
import sys
from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image
FOLHAS=Path(sys.argv[1])
R=str(Path(__file__).resolve().parents[2]/"rostos")+"/"
FOLHA=['dragao','fenix','unicornio','grifo','kraken','kitsune','pegaso','hidra']
ORD=['dragao','hidra','unicornio','kitsune','grifo','kraken','fenix','pegaso']
def lab(rgb):
    c=rgb/255.; c=np.where(c>.04045,((c+.055)/1.055)**2.4,c/12.92); m=np.array([[.4124,.3576,.1805],[.2126,.7152,.0722],[.0193,.1192,.9505]]); x=c@m.T/np.array([.95047,1,1.08883])
    f=np.where(x>.008856,np.cbrt(x),7.787*x+16/116); return np.stack([116*f[...,1]-16,500*(f[...,0]-f[...,1]),200*(f[...,1]-f[...,2])],-1)
def rgb(L):
    fy=(L[...,0]+16)/116; fx=fy+L[...,1]/500; fz=fy-L[...,2]/200; f=np.stack([fx,fy,fz],-1); x=np.where(f**3>.008856,f**3,(f-16/116)/7.787)*np.array([.95047,1,1.08883])
    c=x@np.array([[3.2406,-1.5372,-.4986],[-.9689,1.8758,.0415],[.0557,-.2040,1.0570]]).T; c=np.where(c>.0031308,1.055*np.clip(c,0,None)**(1/2.4)-.055,12.92*c); return np.clip(c,0,1)*255
def paleta(L,m,n,it=14,seed=3):
    X=L[m]; r=np.random.default_rng(seed); C=X[r.choice(len(X),n,replace=False)]
    for _ in range(it):
        d=((X[:,None]-C[None])**2).sum(-1); k=d.argmin(1); C=np.array([X[k==i].mean(0) if (k==i).any() else X[r.integers(len(X))] for i in range(n)])
    d=((X[:,None]-C[None])**2).sum(-1); o=L.copy(); o[m]=C[d.argmin(1)]; return o
def principal(L,m):
    X=L[m]; c=np.hypot(X[:,1],X[:,2]); h=np.degrees(np.arctan2(X[:,2],X[:,1]))%360; s=c>np.percentile(c,45); H,_=np.histogram(h[s],72,(0,360),weights=c[s]); H=H+np.roll(H,1)+np.roll(H,-1); return H.argmax()*5+2.5
def peso(L,h0,ab=26):
    h=np.degrees(np.arctan2(L[...,2],L[...,1])); d=np.abs((h-h0+180)%360-180); c=np.hypot(L[...,1],L[...,2]); return np.clip((ab*1.7-d)/(ab*.7),0,1)*np.clip((c-7)/9,0,1)
def pedacos(m):
    h,w=m.shape; lab=np.zeros((h,w),int); n=0; out=[]
    for y in range(h):
        for x in np.nonzero(m[y]&(lab[y]==0))[0]:
            if lab[y,x]: continue
            n+=1; q=deque([(y,x)]); lab[y,x]=n; pts=[]
            while q:
                a,b=q.popleft(); pts.append((a,b))
                for c,d in((a+1,b),(a-1,b),(a,b+1),(a,b-1),(a+1,b+1),(a-1,b-1),(a+1,b-1),(a-1,b+1)):
                    if 0<=c<h and 0<=d<w and m[c,d] and not lab[c,d]: lab[c,d]=n; q.append((c,d))
            out.append((n,np.array(pts)))
    return lab,out
def cor(h): return lab(np.array([[int(h[i:i+2],16) for i in(1,3,5)]],float))[0]
def recorte(folha,nomes,folga=1.05,cols=4,rows=2,junta=80):
    A=np.array(Image.open(folha).convert('RGBA')); H,W=A.shape[:2]; lb,ps=pedacos(A[...,3]>150); cel={}
    for n,p in ps:
        if len(p)>=junta:
            cy,cx=p.mean(0); cel.setdefault(int(cy*rows//H)*cols+int(cx*cols//W),[]).append(n)
    out={}
    for i,nome in enumerate(nomes):
        m=np.isin(lb,cel[i]); ys,xs=np.nonzero(m); B=A.copy(); B[...,3]=np.where(m,255,0); B[~m]=0
        c=B[ys.min():ys.max()+1,xs.min():xs.max()+1]; s=int(max(c.shape[:2])*folga); q=np.zeros((s,s,4),'uint8'); y,x=(s-c.shape[0])//2,(s-c.shape[1])//2; q[y:y+c.shape[0],x:x+c.shape[1]]=c; out[nome]=Image.fromarray(q,'RGBA')
    return out
def grade(q,lado,corte=.46):
    """Cada pixel desenhado vira um pixel de verdade: a média da área dele, pesada pela transparência."""
    a=np.array(q).astype('float32'); k=a[...,3]/255; f=lambda c: np.array(Image.fromarray(c,'F').resize((lado,lado),Image.BOX)); t=f(k); return np.clip(np.stack([f(a[...,i]*k) for i in range(3)],-1)/np.maximum(t,1e-3)[...,None],0,255).astype(float),t>corte
def viz(m):
    p=np.pad(m,1); return p[:-2,1:-1]&p[2:,1:-1]&p[1:-1,:-2]&p[1:-1,2:]
def contorno(L,m,queda=21,croma=1.08):
    d=viz(m); s=np.zeros_like(L); k=np.zeros(m.shape)
    for dy in range(-2,3):
        for dx in range(-2,3): s+=np.roll(np.roll(L*d[...,None],dy,0),dx,1); k+=np.roll(np.roll(d,dy,0),dx,1)
    alvo=s/np.maximum(k,1)[...,None]*np.array([1,croma,croma])-np.array([queda,0,0]); b=m&~d&(k>0); novo=np.where((L[...,0]>alvo[...,0])[...,None],alvo,L); L=L.copy(); L[b]=novo[b]; return L
def do_original(L,m,n,forca=.9):
    o=np.array(Image.open(R+n+'.png').convert('RGBA')).astype(float); mo=o[...,3]>200; Lo=lab(o[...,:3]); w=peso(L,principal(L,m)); wo=peso(Lo,principal(Lo,mo))*mo
    a=(L*(w*m)[...,None]).sum((0,1))/(w*m).sum(); b=(Lo*wo[...,None]).sum((0,1))/wo.sum(); return L+(b-a)*forca*w[...,None]
def imagem(L,m):
    o=np.zeros(m.shape+(4,),'uint8'); o[...,:3]=rgb(L).round(); o[...,3]=m*255; o[~m]=0; return Image.fromarray(o,'RGBA')
FORMA={4:['.XX.','XXoX','XXXX','XXXX','.XX.'],3:['.X.','XXo','XXX','XXX','.X.'],2:['XX','XX','XX']}
PRETO,BRILHO=cor('#15161c'),cor('#aeb6c0')
def olho(L,x,y,w,raio=3.9,forma=None):
    yy,xx=np.mgrid[0:L.shape[0],0:L.shape[1]]; r=np.hypot(xx-x,yy-y); md=np.median(L[r<=raio+.4][:,0]); p=np.clip(md-L[...,0]-9,0,None)*(r<=raio-.5); cx,cy=(p*xx).sum()/p.sum(),(p*yy).sum()/p.sum()
    r=np.hypot(xx-cx,yy-cy); velho=(r<=raio)&(L[...,0]<md-5); L[velho]=np.median(L[(r<=raio+1.3)&(r>raio-1.3)&(L[...,0]>=md-5)],0); f=forma or FORMA[w]; x0,y0=int(round(cx-(len(f[0])-1)/2)),int(round(cy-(len(f)-1)/2))
    for a,l in enumerate(f):
        for b,c in enumerate(l):
            if c!='.': L[y0+a,x0+b]=PRETO if c=='X' else BRILHO
    return cx,cy
