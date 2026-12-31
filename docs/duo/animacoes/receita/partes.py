"""Desmonta cada rosto: o corpo sem o que ele segura, e o objeto com a mão."""
from collections import deque; from rostos import *
# cápsulas (x0,y0,x1,y1,raio) que cobrem o objeto e a mão, na grade de 92
SEGURA={
'dragao':[(50,76,67,57,2.6),(35,91,46,83,8)],
'hidra':[(48,79,54,66,7.4),(30,94,45,84,9.6)],
'unicornio':[(53,79,66,62,4.6),(39,92,50,83,7)],
'kitsune':[(54,77,54,85,10),(55,65,61,65,8),(62,64,67,78,7.6),(67,78,66,93,7.6)],
'grifo':[(47,79,62,66,5.4),(31,92,45,81,8),(48,84,49,92,4)],
'kraken':[(68,69,68,69,10.4),(64,56,76,56,8),(78,60,79,73,8.4),(76,76,70,85,8.8)],
'fenix':[(57,71,57,78,7),(54,84,61,92,7.4)],
'pegaso':[(39,80,44,80,9.4),(22,94,38,85,8.6),(30,88,34,86,8)],
'cerbero':[(47,79,47,79,13),(25,94,36,74,9.6),(37,71,42,70,8.4)],
'minotauro':[(56,74,56,74,9.4),(57,83,72,92,8.6)],
'coruja-lunar':[(45,79,60,79,10.6),(46,84,60,84,8),(54,89,54,92,7.6)],
'esfinge':[(53,74,48,84,8),(54,80,59,84,7),(56,89,72,92,7)],
'yeti':[(49,74,49,82,9.4),(50,60,49,66,7),(34,79,35,80,10.4),(28,90,34,85,9)],
'gargula':[(46,76,46,86,8.8),(23,94,36,76,9),(38,73,42,71,7.4)],
'cocatriz':[(53,71,53,71,11.6),(52,82,52,94,9.8)],
'jackalope':[(51,71,57,71,6.4),(50,80,58,80,7.4),(53,87,58,90,8)],
}
EIXO={}
CHEIO={'esfinge':[(50,71,56,78)],'yeti':[(42,69,55,87),(48,60,53,68)],'coruja-lunar':[(39,72,65,86)],'minotauro':[(52,78,74,92)]}
FORA={'pegaso':[(20,60,60,73),(49,60,70,92),(33,87,60,92)],'kraken':[(50,50,66,62),(70,84,82,92)],'grifo':[(47,84,52,92)],'yeti':[(20,60,41,70)],'cocatriz':[(58,78,70,92),(40,58,47,68)]}
JANELA={'yeti':1,'minotauro':1}
LIMIAR={'cerbero':20}
PEDACO={'yeti':6}
yy,xx=np.mgrid[0:92,0:92]
def dentro(n):
    m=np.zeros((92,92),bool)
    for ax,ay,bx,by,r in SEGURA[n]:
        dx,dy=bx-ax,by-ay; L=dx*dx+dy*dy; t=np.clip(((xx-ax)*dx+(yy-ay)*dy)/L,0,1) if L else np.zeros((92,92)); m|=(xx-ax-dx*t)**2+(yy-ay-dy*t)**2<=r*r
    return m
def parte(n):
    a=rosto(n)
    if n not in SEGURA: return a,np.zeros_like(a)
    # o corpo é quase simétrico: o que o objeto tapava vem do outro lado; o que sobra se espalha das bordas
    cap=dentro(n); sil=(a[...,3]>0); melhor=None
    for c2 in range(82,102):
        xs=np.arange(92); e=c2-xs; ok=(e>=0)&(e<92); r=slice(62,92); esp=np.zeros((92,92),bool); capm=np.ones((92,92),bool); cor=np.zeros((92,92,3)); 
        esp[:,ok]=sil[:,e[ok]]; capm[:,ok]=cap[:,e[ok]]; cor[:,ok]=a[:,e[ok],:3]; v=~cap&~capm; v[:62]=False
        nota=((esp!=sil)&v).sum()*120+(np.abs(cor-a[...,:3]).sum(-1)*(v&esp&sil)).sum()
        nota/=max(v.sum(),1)
        if melhor is None or nota<melhor[0]: melhor=(nota,c2,esp.copy(),capm.copy(),cor.copy())
    _,c2,esp,capm,cor=melhor
    if n in EIXO: 
        c2=EIXO[n]; xs=np.arange(92); e=c2-xs; ok=(e>=0)&(e<92); esp[:]=False; capm[:]=True; cor[:]=0; esp[:,ok]=sil[:,e[ok]]; capm[:,ok]=cap[:,e[ok]]; cor[:,ok]=a[:,e[ok],:3]
    corpo=a.copy().astype(float); espelho=cap&~capm; corpo[espelho,:3]=cor[espelho]; corpo[espelho,3]=esp[espelho]*255
    resto=cap&capm
    viz=np.full((92,92,2),-1); q=deque()
    for y,x in zip(*np.nonzero(~resto)): viz[y,x]=(y,x); q.append((y,x))
    while q:
        y,x=q.popleft()
        for c,d in((y,x-1),(y,x+1),(y-1,x),(y+1,x)):
            if 0<=c<92 and 0<=d<92 and viz[c,d,0]<0: viz[c,d]=viz[y,x]; q.append((c,d))
    corpo[resto]=corpo[viz[...,0],viz[...,1]][resto]; op=resto&(corpo[...,3]>0); val=corpo[...,3]>0
    for _ in range(400):
        t=np.zeros((92,92,3)); k=np.zeros((92,92))
        for dy,dx in((0,1),(0,-1),(1,0),(-1,0)):
            v=np.roll(val,(dy,dx),(0,1)).copy()
            if dy==1: v[0]=False
            if dy==-1: v[-1]=False
            if dx==1: v[:,0]=False
            if dx==-1: v[:,-1]=False
            t+=np.roll(corpo[...,:3],(dy,dx),(0,1))*v[...,None]; k+=v
        corpo[op,:3]=(t/np.maximum(k,1)[...,None])[op]
    pal=np.unique(a[(~cap)&sil][:,:3],axis=0).astype(float); X=corpo[op,:3]
    if len(X): corpo[op,:3]=pal[((X[:,None]-pal[None])**2).sum(-1).argmin(1)]
    corpo=corpo.round().astype('uint8'); corpo[corpo[...,3]==0]=0; m=cap&sil
    # é objeto o que não se parece com nenhuma roupa ali por perto
    A=a[...,:3].astype(float); B=corpo[...,:3].astype(float); vb=corpo[...,3]>0; perto=np.full((92,92),1e9); R0=JANELA.get(n,2)
    for dy in range(-R0,R0+1):
        for dx in range(-R0,R0+1):
            q=np.sqrt(((A-np.roll(B,(dy,dx),(0,1)))**2).sum(-1)); q[~np.roll(vb,(dy,dx),(0,1))]=1e9; perto=np.minimum(perto,q)
    o=m&(perto>LIMIAR.get(n,24))
    for x0,y0,x1,y1 in CHEIO.get(n,[]): o|=m&(xx>=x0)&(xx<=x1)&(yy>=y0)&(yy<=y1)
    for x0,y0,x1,y1 in FORA.get(n,[]): o&=~((xx>=x0)&(xx<=x1)&(yy>=y0)&(yy<=y1))
    viz4=lambda q:sum(np.roll(q,s,(0,1)).astype(int) for s in((0,1),(0,-1),(1,0),(-1,0)))
    for _ in range(4): o|=m&(viz4(o)>=3)
    for _ in range(2): o&=viz4(o)>=2
    # só os pedaços grandes
    vis=np.zeros((92,92),bool); ped=[]
    for y,x in zip(*np.nonzero(o)):
        if vis[y,x]: continue
        q=deque([(y,x)]); vis[y,x]=True; pts=[]
        while q:
            u,v=q.popleft(); pts.append((u,v))
            for c,d in((u,v-1),(u,v+1),(u-1,v),(u+1,v),(u-1,v-1),(u+1,v+1),(u-1,v+1),(u+1,v-1)):
                if 0<=c<92 and 0<=d<92 and o[c,d] and not vis[c,d]: vis[c,d]=True; q.append((c,d))
        ped.append(pts)
    for p in ped:
        if len(p)<PEDACO.get(n,14):
            for u,v in p: o[u,v]=False
    obj=np.zeros_like(a); obj[o]=a[o]; return corpo,obj
