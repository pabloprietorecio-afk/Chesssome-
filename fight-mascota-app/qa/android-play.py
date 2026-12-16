"""Play the release build through Android accessibility, with no debugging bridge into JavaScript."""
import re
import subprocess
import time
import xml.etree.ElementTree as ET
def adb(*args):
 return subprocess.check_output(['adb',*args],text=True,stderr=subprocess.DEVNULL)
dimension=adb('shell','wm','size')
width,height=map(int,re.findall(r'(\d+)x(\d+)',dimension)[-1])
print('Pantalla de prueba',width,height,flush=True)
def scroll(up):
 a,b=(.83,.35) if up else (.30,.81)
 adb('shell','input','swipe',str(width//2),str(int(height*a)),str(width//2),str(int(height*b)),'330')
def find(pattern,wait=65):
 end=time.monotonic()+wait; tries=0
 while time.monotonic()<end:
  try:
   adb('shell','uiautomator','dump','/sdcard/fight-ui.xml')
   root=ET.fromstring(adb('shell','cat','/sdcard/fight-ui.xml'))
   for e in root.iter('node'):
    for value in [e.get('text','').strip(),e.get('content-desc','').strip()]:
     if re.fullmatch(pattern,value,re.S) and e.get('enabled')!='false':
      nums=list(map(int,re.findall(r'-?\d+',e.get('bounds',''))))
      if len(nums)==4:
       x,y,x2,y2=nums;x=max(0,x);y=max(0,y);x2=min(width,x2);y2=min(height,y2)
       if x2>x and y2>y:return value,[x,y,x2,y2]
  except (ET.ParseError,subprocess.CalledProcessError):pass
  tries+=1
  if tries%2==0:scroll(tries%12!=0 and tries%12!=10)
  time.sleep(.6)
 print(adb('shell','cat','/sdcard/fight-ui.xml')[:26000],flush=True)
 with open('/tmp/fight-device.png','wb') as f: subprocess.run(['adb','exec-out','screencap','-p'],stdout=f,check=True)
 raise RuntimeError('No aparece el control '+pattern)
def tap(pattern):
 _,(x,y,x2,y2)=find(pattern);print('Tocar',pattern,x,y,x2,y2,flush=True);adb('shell','input','tap',str((x+x2)//2),str((y+y2)//2))
tap('Jugar con Luma')
def hatch():
 moves={'Toca':(0,0),'Arriba':(0,-95),'Abajo':(0,95),'Izquierda':(-95,0),'Derecha':(95,0)}
 tap('Modo un dedo')
 for attempt in range(24):
  label,_=find('Sello Sol|Luma ha nacido')
  if label=='Luma ha nacido':break
  root=ET.fromstring(adb('shell','cat','/sdcard/fight-ui.xml'))
  centers={};seq=[]
  for node in root.iter('node'):
   val=(node.get('text') or node.get('content-desc') or '').strip()
   if val in ['Sello Luna','Sello Sol']:
    coords=list(map(int,re.findall(r'-?[0-9]+',node.get('bounds',''))))
    centers[val.split()[-1]]=((coords[0]+coords[2])//2,(coords[1]+coords[3])//2)
   match=re.fullmatch(r'(Toca|Arriba|Abajo|Izquierda|Derecha|Mantén|Juntos) · (Sol|Luna|Ambos)',val)
   if match:seq.append(match.groups())
  assert len(centers)==2 and len(seq)>=3,(centers,seq)
  commands=[]
  for action,zone in seq:
   if action=='Juntos':
    for k in ['Sol','Luna']:
     x,y=centers[k];commands.append(f'input tap {x} {y}')
    continue
   x,y=centers[zone]
   dx,dy=moves.get(action,(0,0))
   if action=='Mantén':commands.append(f'input swipe {x} {y} {x} {y} 610')
   elif dx or dy:commands.append(f'input swipe {x} {y} {x+dx} {y+dy} 120')
   else:commands.append(f'input tap {x} {y}')
  adb('shell','; sleep 0.13; '.join(commands))
  time.sleep(.6)
  print('Secuencia ejecutada',seq,flush=True)
 tap('Entrar en el refugio')
hatch()
tap('Mostrar la palma')
tap('Mostrar la palma')
tap('Animar')
tap('Entrar en mi primer duelo')
tap('Entrar en la arena')
for turn in range(6):
 tap('Defender' if turn%2==0 else 'Ataque rápido')
 tap('Resolver asalto')
 label,_=find('Siguiente asalto|Descubrir la evolución')
 if label=='Descubrir la evolución':break
 tap('Siguiente asalto')
tap('Descubrir la evolución')
tap('Espejismo.*')
tap('Aceptar evolución Espejismo')
find('Luma · Espejismo');adb('shell','am','force-stop','com.osostudiogames.fightmascota')
adb('shell','am','start','-W','-n','com.osostudiogames.fightmascota/.GameActivity')
find('Luma · Espejismo');print('Versión firmada en Android: crianza, duelo, evolución y restauración correctos.')
