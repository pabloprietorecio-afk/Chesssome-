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
 for step in range(5):
  _,(a,b,c,d)=find('Huevo de Luma')
  x,y=(a+c)//2,(b+d)//2
  root=ET.fromstring(adb('shell','cat','/sdcard/fight-ui.xml'))
  seq=[val for node in root.iter('node') for val in [(node.get('text') or node.get('content-desc') or '').strip()] if val in moves]
  assert seq, 'No hay indicadores de gesto en Android'
  commands=[]
  for val in seq:
   dx,dy=moves[val]
   commands.append(f'input swipe {x} {y} {x+dx} {y+dy} 120' if dx or dy else f'input tap {x} {y}')
  adb('shell','; '.join(commands))
  print('Patrón completado:',seq,flush=True)
 tap('Entrar en el refugio')
hatch()
tap('Mostrar la palma')
tap('Mostrar la palma')
tap('Animar')
tap('Entrar en mi primer duelo')
tap('Entrar en la arena')
for turn in range(6):
 text,_=find('Ámbar (prepara un salto|toma aliento|levanta una onda)|¡Victoria de Luma!|Empate en el valle|Victoria de Ámbar')
 if not text.startswith('Ámbar '):break
 tap('Esquivar' if 'salto' in text else 'Atacar' if 'aliento' in text else 'Proteger')
tap('Descubrir la evolución')
tap('Espejismo.*')
tap('Aceptar evolución Espejismo')
find('Luma · Espejismo');adb('shell','am','force-stop','com.osostudiogames.fightmascota')
adb('shell','am','start','-W','-n','com.osostudiogames.fightmascota/.GameActivity')
find('Luma · Espejismo');print('Versión firmada en Android: crianza, duelo, evolución y restauración correctos.')
