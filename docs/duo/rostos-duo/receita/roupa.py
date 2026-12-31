"""O corpo com roupa e objeto: consertos de cada bicho e as cores dos originais."""
from comum import *
LADO=84
yy,xx=np.mgrid[0:LADO,0:LADO]
def lup(h,w): return np.mgrid[0:h,0:w]
def cabeca_da_hidra(q):
    """As duas cabeças de lado viram a do meio, um pouco menor, de frente."""
    a=np.array(q); y,x=lup(*a.shape[:2]); meio=a.copy(); fora=~((y<84)|(np.hypot((x-160)/47,(y-76)/42.5)<=1))|(x<107)|(x>214)|(y>119); meio[fora]=0; c=Image.fromarray(meio[0:120,107:215])
    a[((x<118)&(y>50)&(y<136)&(x<117))|((x<79)&(y<176))|((x>214)&(y>50)&(y<136))|((x>263)&(y<176))]=0
    e=c.resize((int(108*.87),int(120*.87)),Image.LANCZOS); o=Image.fromarray(a); esq=o.copy()
    for cx in(74,247): t=Image.new('RGBA',o.size); t.paste(e,(cx-e.width//2,54)); esq=Image.alpha_composite(esq,t)
    b=np.array(esq); b[...,3]=np.where(b[...,3]>128,255,0); return Image.fromarray(b)
def cabeca_do_grifo(q,k5):
    """A cabeça vem do grifo sentado, que olha de frente; a gola de penas cai por cima da capa."""
    a=np.array(q); y,x=lup(*a.shape[:2]); L=lab(a[...,:3].astype(float)); velha=(L[...,0]>52)&(L[...,1]>-6)&(x>84)&(x<250)&(y<212); capa=np.median(a[(L[...,1]<-9)&(y>170)&(y<215)&(a[...,3]>0)],0); a[velha&(y>=172)]=capa; a[(y<112)|(velha&(y<172))|((x>100)&(x<236)&(y<160))]=0
    h=np.array(k5); y,x=lup(*h.shape[:2]); L=lab(h[...,:3].astype(float)); creme=(L[...,0]>70)&(np.hypot(L[...,1],L[...,2])<33); cab=(h[...,3]>0)&((y<119)|((y<152)&(x>92)&(x<236))|((y<=219)&(x>92)&(x<236)&creme)); h[~cab]=0
    e=Image.fromarray(h).crop((70,0,250,222)); k=.95; e=e.resize((int(180*k),int(222*k)),Image.LANCZOS); t=Image.new('RGBA',q.size); t.paste(e,(177-int((164-70)*k),4)); b=np.array(Image.alpha_composite(Image.fromarray(a),t)); b[...,3]=np.where(b[...,3]>128,255,0); return Image.fromarray(b)

# altura até onde o bicho é só cabeça, para achar a cor dele sem confundir com a roupa
CARA={'dragao':.45,'hidra':.4,'unicornio':.45,'kitsune':.42,'grifo':.4,'kraken':.5,'fenix':.45,'pegaso':.4}
def cores(L,m,n):
    o=np.array(Image.open(R+n+'.png').convert('RGBA')).astype(float); mo=o[...,3]>200; Lo=lab(o[...,:3]); topo=m&(yy<LADO*CARA[n]); h=principal(L,topo); w=peso(L,h)*m; wo=peso(Lo,principal(Lo,mo))*mo
    alvo=np.average(L[topo],axis=0,weights=w[topo]+1e-6); w=w*np.clip((L[...,0]-(alvo[0]-26))/10,0,1); b=(Lo*wo[...,None]).sum((0,1))/wo.sum(); return L+(b-alvo)*.62*w[...,None]

# x dos dois olhos, y comum, largura
OLHO={'dragao':[(35.4,50.2,28.9,3)],'hidra':[(35.6,47.8,19.5,3),(14.5,24.9,30.4,3),(58.4,68.7,30.4,3)],'unicornio':[(36.7,50.5,32.7,3)],'kitsune':[(32.8,49,29.7,3)],'grifo':[(34.7,50.7,24.5,3)],'kraken':[(32.6,49.4,24.8,3)],'fenix':[(34.4,48.9,33,3)],'pegaso':[(32.5,48.4,27.6,3)]}
F3=['sXs','XXX','XXX','XXX','sXs']
PRETO=cor('#101114')
def borda(L,m,queda):
    # o corte reto de baixo continua para fora do quadro: ali não há contorno
    b=np.nonzero(m.any(1))[0].max(); e=m.copy(); e[b+1:]=m[b]; d=viz(viz(e))&m; s=np.zeros_like(L); k=np.zeros(m.shape)
    for dy in range(-3,4):
        for dx in range(-3,4): s+=np.roll(np.roll(L*d[...,None],dy,0),dx,1); k+=np.roll(np.roll(d,dy,0),dx,1)
    alvo=s/np.maximum(k,1)[...,None]*np.array([1,1.05,1.05])-np.array([queda,0,0]); v=viz(e); v[-1]=True; q=m&~v&(k>0); alvo[...,0]=np.maximum(alvo[...,0],13); L=L.copy(); L[q]=alvo[q]; return L
def olhos(L,n):
    for xa,xb,y,w in OLHO[n]:
        for x in(xa,xb):
            r=np.hypot(xx-x,yy-y); md=np.median(L[(r<=4.6)&(r>2.6)][:,0]); velho=(r<=3.1)&(L[...,0]<md-4); L[velho]=np.median(L[(r<=4.4)&(r>2.4)&(L[...,0]>=md-4)],0)
        f=F3 if n!='hidra' else ['sXs','XXX','XXX','sXs']; meio,d=(xa+xb)/2,(xb-xa)/2; y0=int(round(y-(len(f)-1)/2))
        for q in(int(round(meio-d-1)),int(round(meio+d-1))):
            for a,l in enumerate(f):
                for b,c in enumerate(l):
                    L[y0+a,q+b]=PRETO if c=='X' else (PRETO*.45+L[y0+a,q+b]*.55)
    return L
def solta(m):  # tira farelo: pedaço separado e miúdo
    lb,ps=pedacos(m); g=max(len(p) for _,p in ps)
    for n,p in ps:
        if len(p)<g*.02: m=m&(lb!=n)
    return m
def pronto(g,n):
    c,m=grade(g[n],LADO); m=solta(m); L=lab(c); u=np.nonzero(m.any(1))[0].max(); m[u]=m[u-1]; L[u]=L[u-1]
    if n!='grifo': L=cores(L,m,n)
    roupa=(L[...,0]<34)&m; L[roupa]+=np.array([3,0,0]); L=borda(L,m,15); L=paleta(L,m,52); return imagem(olhos(L,n),m)
def todos():
    g=recorte(FOLHAS/'roupa.png',ORD); h=recorte(FOLHAS/'sentados.png',FOLHA); g['hidra']=cabeca_da_hidra(g['hidra']); g['grifo']=cabeca_do_grifo(g['grifo'],h['grifo']); return {n:pronto(g,n) for n in ORD}
