"""Separa os 24 rostos do Duo em partes e grava o que o app usa.

uso: python3 exportar.py
Grava packages/egeon_ds/assets/duos/<id>.png (92x368: corpo, objeto, olhos e boca, um embaixo do outro) e a tabela
duo_rigs.dart. Depois: cd packages/egeon_ds && fvm dart format lib/commons/utils/pixel_motion/duo
"""
from cega import *
DS=R/'packages/egeon_ds'
# pescoço, cor da pata, cor da manga, ombro, subida, alto da cabeça
X={
'dragao':(58,(42,83),(22,80),19,0,None),'hidra':(60,(40,85),None,21,0,None),'unicornio':(61,(47,85),(24,80),18,4,24),'kitsune':(57,(63,64),(22,80),19,0,None),
'grifo':(53,(42,83),(24,80),20,0,None),'kraken':(52,(69,84),(20,82),20,0,None),'fenix':(56,(57,86),(24,82),18,3,26),'pegaso':(60,(33,86),(15,80),19,0,None),
'cerbero':(55,(36,74),(20,76),20,0,None),'minotauro':(62,(59,80),(22,84),20,0,None),'coruja-lunar':(61,(54,87),(20,74),19,4,24),'esfinge':(60,(60,88),None,20,0,None),
'yeti':(54,(35,78),(16,76),23,0,None),'gargula':(55,(37,73),(20,82),20,0,None),'cocatriz':(56,(51,85),(17,76),19,0,None),'jackalope':(63,(55,87),(27,80),16,7,34),
'caranguejo':(70,(47,68),None,19,13,None),'slime':(72,(45,70),None,20,13,None),'agua-viva':(50,(45,46),None,17,0,None),'nuvem-maga':(72,(42,70),None,20,12,None),
'besouro':(57,(44,64),None,17,0,None),'cogumelo':(62,(41,64),None,13,9,None),'fantasminha':(58,(40,46),None,14,0,None),'dragaozinho':(52,(42,30),None,16,0,None)}
def camadas(n):
    co,ob=parte(n); ce,_=cega(n); es,bs,ms=ficha(n); dif=(co!=ce).any(-1)&(co[...,3]>0); E=np.zeros_like(co); M=np.zeros_like(co)
    mb=np.zeros((92,92),bool); me=np.zeros((92,92),bool)
    for x,y,w,h in bs: mb[y-1:y+h+1,x-1:x+w+1]=True
    for x,y,w,h in es: me[y-1:y+h+1,x-1:x+w+1]=True
    E[dif&me]=co[dif&me]; M[dif&mb&~me]=co[dif&mb&~me]; return [ce,ob,E,M]
def tabela():
    l=["import 'duo_face.dart';\n\n/// A marcação de cada rosto do Duo. Os números saem da receita em\n/// `docs/duo/animacoes/`; as cores são lidas do próprio retrato.\nconst duoRigs = <String, DuoRig>{"]
    for n in ORD+BI:
        es,bs,ms=ficha(n); nk,pw,sl,sh,li,cr=X[n]
        l.append(f"  '{n}': DuoRig(eyes: ["+", ".join(f"({x}, {y}, {w}, {h})" for x,y,w,h in es)+"], mouths: ["+", ".join(f"({x}, {y})" for x,y in ms)+f"], neck: {nk}, paw: {pw}"+(f", sleeve: {sl}" if sl else "")+(f", crown: {cr}" if cr else "")+f", shoulder: {sh}"+(f", lift: {li}" if li else "")+",),")
    return "\n".join(l+["};\n"])
if __name__=='__main__':
    (DS/'assets/duos').mkdir(exist_ok=True)
    for n in ORD+BI: Image.fromarray(np.concatenate(camadas(n))).save(DS/'assets/duos'/f'{n}.png',optimize=True)
    (DS/'lib/commons/utils/pixel_motion/duo/duo_rigs.dart').write_text(tabela())
