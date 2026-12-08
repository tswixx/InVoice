"""Rebuild the bundled illustrations and Foley. Needs Pillow, numpy and imageio-ffmpeg."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np
import imageio_ffmpeg, subprocess, math, wave, shutil, os
root = Path(__file__).resolve().parents[1]
ios = root / "ios/App/Media"
android = root / "android/app/src/main/res/raw"
for folder in (ios, android): folder.mkdir(parents=True, exist_ok=True)
paper, ink, orange, rule = "#F5F2E9", "#22302D", "#F1B344", "#CFCBC0"
def font(size, mono=False):
    names = (["consolab.ttf","DejaVuSansMono-Bold.ttf"] if mono else ["segoeuib.ttf","DejaVuSans-Bold.ttf"])
    for name in names:
        try: return ImageFont.truetype(name,size)
        except OSError: pass
    return ImageFont.load_default(size=size)
def bars(d,cx,cy,gap,heights,width,color):
    for i,h in enumerate(heights):
        x=cx+(i-(len(heights)-1)/2)*gap
        d.rounded_rectangle((x-width/2,cy-h/2,x+width/2,cy+h/2),radius=width/2,fill=color)
def brand(n):
    im=Image.new("RGB",(n,n),orange)
    bars(ImageDraw.Draw(im),n/2,n/2,n*.122,[n*x for x in (.17,.41,.64,.34,.17)],n*.068,ink)
    return im
asset=root/"ios/App/Assets.xcassets/AppIcon.appiconset"
asset.mkdir(parents=True,exist_ok=True); brand(1024).save(asset/"InVoice.png")
(asset/"Contents.json").write_text('{"images":[{"filename":"InVoice.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"InVoice","version":1}}\n')
f1,f2,f3=font(16,True),font(24,True),font(35)
for step,slug in enumerate(["capture","review","dispatch"]):
    target=ios/(slug+".mp4")
    proc=subprocess.Popen([imageio_ffmpeg.get_ffmpeg_exe(),"-hide_banner","-loglevel","error","-y","-f","rawvideo","-pix_fmt","rgb24","-s","640x360","-r","24","-i","-","-an","-c:v","libx264","-preset","veryfast","-crf","22","-pix_fmt","yuv420p","-movflags","+faststart",str(target)],stdin=subprocess.PIPE)
    for i in range(144):
        t=i/24; phase=(1-math.cos(t*math.pi/3))/2
        im=Image.new("RGB",(640,360),paper); d=ImageDraw.Draw(im)
        for x in range(20,640,20):
            for y in range(16,360,20): d.point((x,y),fill=rule)
        d.text((30,23),"INVOICE   /   FIELD GUIDE",font=f1,fill=ink)
        d.text((550,23),f"0{step+1}/03",font=f1,fill=ink)
        d.line((30,55,610,55),fill=rule,width=2)
        if step==0:
            r=45+round(phase*7); d.ellipse((320-r,170-r,320+r,170+r),fill=orange,outline=ink,width=2)
            bars(d,320,169,9,[11,25,40,20,11],5,ink)
            bars(d,320,254,8,[5+36*phase*(.2+.8*abs(math.sin(k*.62+t*3))) for k in range(32)],4,ink)
        if step==1:
            d.text((95,84),"Marcus Vance",font=f3,fill=ink)
            for j,(label,value) in enumerate([("Panel repair","480.00"),("Parts","95.00")]):
                y=152+j*62
                d.rounded_rectangle((92,y,548,y+49),radius=7,fill="#FFFDF7",outline=rule)
                d.text((107,y+9),label,font=f2,fill=ink)
                if phase>.18+j*.28: d.text((523,y+9),value,anchor="ra",font=f2,fill=ink)
        if step==2:
            dx=round(40*phase); d.rounded_rectangle((196+dx,80,394+dx,256),radius=5,fill="white",outline=ink,width=2)
            d.text((214+dx,98),"INVOICE",font=f2,fill=ink)
            for j in range(3): d.line((214+dx,151+j*17,370+dx,151+j*17),fill=rule,width=3)
            d.text((214+dx,211),"575.00",font=f2,fill=ink)
            d.ellipse((374+dx,166,432+dx,224),fill=orange); d.line((387+dx,196,417+dx,196,405+dx,184),fill=ink,width=4)
        d.line((30,295,610,295),fill=rule,width=2)
        d.text((30,310),["01   HOLD TO RECORD","02   REVIEW YOUR ITEMS","03   SHARE THE PDF"][step],font=f1,fill=ink)
        proc.stdin.write(im.tobytes())
    proc.stdin.close()
    if proc.wait(): raise RuntimeError("Encoding failed")
    shutil.copy2(target,android/target.name)
rng=np.random.default_rng(763)
for name,duration in [("relay",.065),("paper",.19),("chime",.35)]:
    sr=22050;t=np.arange(int(duration*sr))/sr
    noise=rng.normal(size=t.size)
    if name=="relay": a=(np.sin(2*np.pi*610*t)+.55*noise)*np.exp(-85*t)
    elif name=="paper": a=np.diff(noise,prepend=0)*np.sin(np.pi*t/duration)**2*.22
    else: a=(np.sin(2*np.pi*540*t)*np.exp(-13*t)+np.where(t>.09,np.sin(2*np.pi*810*(t-.09))*np.exp(-12*np.maximum(0,t-.09)),0))*.6
    a*=np.minimum(t/.004,1)*np.minimum((duration-t)/.012,1)
    with wave.open(str(ios/(name+".wav")),"wb") as wav:
        wav.setparams((1,2,sr,0,"NONE","not compressed"));wav.writeframes(np.int16(np.clip(a*.18,-1,1)*32767).tobytes())
    shutil.copy2(ios/(name+".wav"),android/(name+".wav"))
