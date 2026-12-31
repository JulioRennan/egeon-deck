"""Carrega os 24 rostos em 92x92 e acha olhos e boca das criaturas."""
import numpy as np
from PIL import Image
from pathlib import Path
R=Path(__file__).resolve().parents[4]
ORD=['dragao','hidra','unicornio','kitsune','grifo','kraken','fenix','pegaso','cerbero','minotauro','coruja-lunar','esfinge','yeti','gargula','cocatriz','jackalope']
BI=['caranguejo','slime','agua-viva','nuvem-maga','besouro','cogumelo','fantasminha','dragaozinho']
def criatura(n): return np.array(Image.open(R/'docs/duo/rostos-duo'/f'{n}.png').convert('RGBA').resize((92,92),Image.NEAREST))
def bichinho(n,lado=92):
    a=np.array(Image.open(R/'packages/egeon_ds/assets/avatars'/f'{n}.png').convert('RGBA')).astype('float32'); k=a[...,3]/255
    f=lambda c:np.array(Image.fromarray(c,'F').resize((lado,lado),Image.BOX)); t=f(k)
    rgb=np.stack([f(a[...,i]*k) for i in range(3)],-1)/np.maximum(t,1e-3)[...,None]
    o=np.zeros((lado,lado,4),'uint8'); o[...,:3]=np.clip(rgb,0,255).round(); o[...,3]=(t>.5)*255; o[t<=.5]=0; return o
def rosto(n): return criatura(n) if n in ORD else bichinho(n)
src=(R/'docs/duo/rostos-duo/receita/gerar.py').read_text()
g={}; 
for l in ('LARGO','ROSTOS','BOCAS'):
    i=src.index(l+'='); j=src.index('\n',src.index('}',i)) if l!='LARGO' else src.index('\n',i); exec(src[i:j],g)
def olhos(n):
    a=rosto(n).astype(int); br=(np.abs(a[...,:3]-np.array([232,236,242])).sum(-1)<14); es=a[...,:3].sum(-1)<70; out=[]
    for y,x in zip(*np.nonzero(br)):
        if es[y+1,x] and es[y-1,x] and es[y,x-1] and es[y,x+1]: out.append((x-1,y-1))
    return sorted(out)
