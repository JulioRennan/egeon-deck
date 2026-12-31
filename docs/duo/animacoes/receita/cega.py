"""O rosto sem olhos e sem boca: o motor desenha os dois por cima."""
from partes import *
BOLHOS={'caranguejo':[(37,55,3,6),(53,55,4,6)],'slime':[(34,54,4,7),(52,54,3,7)],'agua-viva':[(34,33,4,6),(51,33,3,6)],'nuvem-maga':[(31,54,4,6),(49,54,4,6)],'besouro':[(34,39,4,6),(51,39,4,6)],'cogumelo':[(33,50,3,4),(49,50,3,4)],'fantasminha':[(31,33,3,5),(47,33,3,5)],'dragaozinho':[(32,35,4,5),(50,35,4,5)]}
BBOCA={'caranguejo':(43,60,8,5),'slime':(40,60,9,4),'agua-viva':(40,39,8,3),'nuvem-maga':(37,60,9,4),'besouro':(40,44,7,3),'cogumelo':(39,54,6,3),'fantasminha':(38,38,6,2),'dragaozinho':(40,42,6,2)}
def ficha(n):
    """olhos (x,y,l,a), bocas (caixa) e meio de cada boca"""
    if n in BOLHOS:
        x,y,w,h=BBOCA[n]; return BOLHOS[n],[(x,y,w,h)],[(x+w//2,y+h//2)]
    o=olhos(n); r=g['ROSTOS'][n]; cx,cy,d,h=r[0]; ex=int(round(cx-d-1)); ey=int(round(cy-(h-1)/2)); cand=[(x-ex,y-ey) for x,y in o]
    des=max(set(cand),key=lambda c:sum(1 for (cx,cy,d,h) in r for l in(-1,1) if (int(round(cx+l*d-1))+c[0],int(round(cy-(h-1)/2))+c[1]) in o))
    es=[(int(round(cx+l*d-1))+int(des[0]),int(round(cy-(h-1)/2))+int(des[1]),3,h) for cx,cy,d,h in r for l in(-1,1)]
    bs=[];ms=[]
    for cx,y,f in [(b[0],b[1],b[2]) for b in g['BOCAS'][n]]:
        xs=[p[0] for p in f]; ys=[p[1] for p in f]; X,Y=cx+int(des[0]),y+int(des[1]); bs.append((X+min(xs),Y+min(ys),max(xs)-min(xs)+1,max(ys)-min(ys)+1)); ms.append((X,Y))
    return es,bs,ms
def cega(n):
    co,ob=parte(n); a=co.astype(float); es,bs,ms=ficha(n)
    pal=np.unique(co[co[...,3]>0][:,:3],axis=0).astype(float)
    for (x,y,w,h) in bs:
        cx=slice(x-1,x+w+1); cy=slice(y-1,y+h+1); b=a[cy,cx,:3].copy(); lum=b@np.array([.3,.59,.11]); viz=a[max(0,y-3):y+h+3,x-1:x+w+1,:3].reshape(-1,3); lv=viz@np.array([.3,.59,.11])
        esc=lum<np.median(lv)-7
        # cada pixel de boca pega a cor clara mais perto na coluna
        for v,u in zip(*np.nonzero(esc)):
            best=None
            for dy in range(1,7):
                for s in(-1,1):
                    Y,X=y-1+v+s*dy,x-1+u
                    if 0<=Y<92:
                        c=a[Y,X,:3]; l=c@np.array([.3,.59,.11])
                        if l>=np.median(lv)-7 and not (0<=v+s*dy<esc.shape[0] and esc[v+s*dy,u]): best=c; break
                if best is not None: break
            if best is not None: b[v,u]=best
        a[cy,cx,:3]=b
    alfa=co[...,3]>0
    def ref(v,cols):
        cs=[a[v,k,:3] for k in cols if 0<=k<92 and alfa[v,k]]; return np.mean(cs,0) if cs else None
    for x,y,w,h in es:
        for v in range(y-1,y+h+1):
            e,d=ref(v,(x-3,x-2)),ref(v,(x+w+1,x+w+2)); e=d if e is None else e; d=e if d is None else d
            if e is None: continue
            for k in range(w+2):
                if alfa[v,x-1+k]: t=(k+.5)/(w+2); a[v,x-1+k,:3]=e*(1-t)+d*t
    out=co.copy(); out[...,:3]=a[...,:3].round(); out[co[...,3]==0]=0; return out,ob
