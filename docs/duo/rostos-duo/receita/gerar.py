"""Refaz os 16 rostos do Duo a partir das folhas do Figma.

uso: python3 gerar.py <pasta das folhas> <pasta de saída>
A pasta das folhas tem sentados.png, roupa.png e roupa2.png, do Figma "Egeon — avatares pixel art"
(nós 25:3, 25:4 e 26:2). Da primeira sai só a cabeça do grifo, que na segunda olhava de lado.
"""
from comum import *
import roupa

PRIMEIRAS = roupa.ORD
OUTRAS = ['cerbero', 'minotauro', 'coruja-lunar', 'esfinge', 'yeti', 'gargula', 'cocatriz', 'jackalope']
TODOS = PRIMEIRAS + OUTRAS
VEZES = 5
LADO = 92  # a grade do desenho é 84; o resto é a folga
yy, xx = np.mgrid[0:84, 0:84]
roupa.CARA.update({'cerbero':.42,'minotauro':.5,'coruja-lunar':.5,'esfinge':.45,'yeti':.5,'gargula':.5,'cocatriz':.5,'jackalope':.55})

def folhas():
    g=recorte(FOLHAS/'roupa.png',PRIMEIRAS); h=recorte(FOLHAS/'sentados.png',FOLHA); g['hidra']=roupa.cabeca_da_hidra(g['hidra']); g['grifo']=roupa.cabeca_do_grifo(g['grifo'],h['grifo']); g.update(recorte(FOLHAS/'roupa2.png',OUTRAS)); return g
def cru(g,n,cor=True):
    c,m=grade(g[n],84); m=roupa.solta(m); L=lab(c); u=np.nonzero(m.any(1))[0].max(); m[u]=m[u-1]; L[u]=L[u-1]
    if cor and n!='grifo': L=roupa.cores(L,m,n)
    return L,m

# (x do meio, y dos olhos, distância do meio até o olho, altura do olho)
ROSTOS={'dragao':[(43,29,7.5,5)],'hidra':[(41.7,19.5,6,4),(19.7,30.5,5,4),(63.5,30.5,5,4)],'unicornio':[(43.6,33,7,5)],'kitsune':[(41,30,8,5)],'grifo':[(42.7,24,8,5)],'kraken':[(41,25,8.4,5)],'fenix':[(41.7,33,7.2,5)],'pegaso':[(40.5,28,8,5)],
 'cerbero':[(42,25,7.3,5),(18,31,6,4),(67,31,5.6,4)],'minotauro':[(42,30,8.2,5)],'coruja-lunar':[(41.3,34,8,5)],'esfinge':[(41.2,27,8.9,5)],'yeti':[(41.3,28,8.2,5)],'gargula':[(41.4,28,7.9,5)],'cocatriz':[(37,30,8.4,5)],'jackalope':[(40.8,38,7.2,5)]}
LARGO=[(-4,0),(-3,1),(-2,1),(-1,2),(0,2),(1,2),(2,1),(3,1),(4,0)]; MEDIO=[(-3,0),(-2,1),(-1,1),(0,1),(1,1),(2,1),(3,0)]; CURTO=[(-2,0),(-1,1),(0,1),(1,1),(2,0)]; GATO=[(-4,-1),(-3,0),(-2,0),(-1,0),(0,-1),(1,0),(2,0),(3,0),(4,-1)]; GATINHO=[(-3,-1),(-2,0),(-1,0),(0,-1),(1,0),(2,0),(3,-1)]
# (x do meio, y, desenho, quanto escurece)
BOCAS={'dragao':[(43,41,LARGO,26)],'hidra':[(41,28,MEDIO,28),(19,36,CURTO,28),(63,36,CURTO,28)],'unicornio':[(44,45,MEDIO,26)],'kitsune':[(41,43,GATO,46)],'grifo':[(43,30,LARGO,30)],'kraken':[(41,30,LARGO,24)],'fenix':[(41,39,MEDIO,34)],'pegaso':[(41,43,MEDIO,28)],
 'cerbero':[(42,35,GATO,46),(18,41,GATINHO,44),(67,41,GATINHO,44)],'minotauro':[(42,45,LARGO,20)],'coruja-lunar':[(41,39,MEDIO,34)],'esfinge':[(41,40,GATO,40)],'yeti':[(41,36,LARGO,30)],'gargula':[(41,37,LARGO,28)],'cocatriz':[(37,37,LARGO,32)],'jackalope':[(41,47,GATO,34)]}
def olhos(L,n,brilho=True):
    for cx,cy,d,h in ROSTOS[n]:
        for lado in(-1,1):
            x=cx+lado*d; r=np.hypot(xx-x,(yy-cy)*.86); anel=(r<=5)&(r>3.2); md=np.median(L[anel][:,0]); velho=(r<=3.5)&(L[...,0]<md-4); L[velho]=np.median(L[anel&(L[...,0]>=md-4)],0)
        f=['sXs','XXX','XXX','XXX','sXs'] if h==5 else ['sXs','XXX','XXX','sXs']; y0=cy-(h-1)/2
        for q in(int(round(cx-d-1)),int(round(cx+d-1))):
            for a,l in enumerate(f):
                for b,c in enumerate(l): p=(int(round(y0))+a,q+b); L[p]=PRETO_OLHO if c=='X' else PRETO_OLHO*.45+L[p]*.55
            if brilho: L[int(round(y0))+1,q+1]=BRILHO_OLHO
    return L
PRETO_OLHO,BRILHO_OLHO=cor('#101114'),cor('#e8ecf2')
LIMPA={'cerbero':[(36,33,49,38),(13,39,24,42),(61,39,73,42)],'esfinge':[(34,38,48,41)],'yeti':[(35,35,47,38)],'gargula':[(35,35,47,39)],'jackalope':[(35,45,47,49)]}
def boca(L,n):
    for x0,y0,x1,y1 in LIMPA.get(n,[]):
        b=L[y0:y1+1,x0:x1+1]; claro=np.percentile(b[...,0],70); v=(b[...,0]<claro-2)&(b[...,0]>claro-32); b[v]=np.median(b[b[...,0]>=claro-2],0)
    for cx,y,des,q in BOCAS[n]:
        for dx,dy in des:
            p=(y+dy,cx+dx); b=np.median(L[max(p[0]-2,0):p[0]+3,p[1]-2:p[1]+3].reshape(-1,3),0); L[p]=np.array([max(b[0]-q,12),b[1]*1.1,b[2]*1.1])
    return L
# os dois cinzas ficam mais claros e azulados, como nos originais
CINZA={'cerbero':(6,0,-3),'gargula':(6,.5,-4)}
def pronto(g,n,fala=True):
    L,m=cru(g,n,n!='cocatriz')
    if n=='cocatriz':
        h=145; o=np.array(Image.open(R+n+'.png').convert('RGBA')).astype(float); mo=o[...,3]>200; Lo=lab(o[...,:3]); w=peso(L,h)*m; wo=peso(Lo,140)*mo; L=L+((Lo*wo[...,None]).sum((0,1))/wo.sum()-(L*w[...,None]).sum((0,1))/w.sum())*.62*w[...,None]
    escuro=(L[...,0]<34)&m; L[escuro]+=np.array([3,0,0]); L=roupa.borda(L,m,15); L=paleta(L,m,52)
    if n in CINZA:
        c=np.hypot(L[...,1],L[...,2]); p=m&(c<13)&(L[...,0]>38)&(L[...,0]<72)&((L[...,2]<4)|(n=='gargula')); L[p]+=np.array(CINZA[n])
    if fala: L=boca(olhos(L,n),n)
    return imagem(L,m)

def moldura(q):
    """Encosta o bicho embaixo e deixa folga em cima: no círculo, chifre e orelha não batem no aro."""
    a = np.array(q)[..., 3] > 0
    base = np.nonzero(a.any(1))[0].max()
    xs = np.nonzero(a.any(0))[0]
    o = Image.new('RGBA', (LADO, LADO))
    o.paste(q, (int(round((LADO - 1 - xs.min() - xs.max()) / 2)), LADO - 1 - base))
    return o


if __name__ == '__main__':
    saida = Path(sys.argv[2])
    saida.mkdir(parents=True, exist_ok=True)
    g = folhas()
    for n in TODOS:
        moldura(pronto(g, n)).resize((LADO * VEZES,) * 2, Image.NEAREST).save(saida / f'{n}.png', optimize=True)
