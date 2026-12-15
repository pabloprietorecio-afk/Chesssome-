"""Play the release build through Android accessibility, with no debugging bridge into JavaScript."""
import re
import subprocess
import time
import xml.etree.ElementTree as ET
def adb(*args):
 return subprocess.check_output(['adb',*args],text=True,stderr=subprocess.DEVNULL)
def find(pattern,wait=45):
 end=time.monotonic()+wait; tries=0
 while time.monotonic()<end:
  try:
   adb('shell','uiautomator','dump','/sdcard/fight-ui.xml')
   root=ET.fromstring(adb('shell','cat','/sdcard/fight-ui.xml'))
   for e in root.iter('node'):
    value=e.get('text') or e.get('content-desc') or ''
    if re.fullmatch(pattern,value,re.S) and e.get('enabled')!='false':
     nums=list(map(int,re.findall(r'\d+',e.get('bounds',''))))
     if len(nums)==4 and nums[2]>nums[0] and nums[3]>nums[1]:return value,nums
  except (ET.ParseError,subprocess.CalledProcessError):pass
  tries+=1
  if tries%4==0:
   a,b=(1150,480) if tries%8 else (520,1170)
   adb('shell','input','swipe','450',str(a),'450',str(b),'300')
  time.sleep(.6)
 raise RuntimeError('No aparece el control '+pattern)
def tap(pattern):
 _,(x,y,x2,y2)=find(pattern);adb('shell','input','tap',str((x+x2)//2),str((y+y2)//2))
tap('Jugar con Luma')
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
