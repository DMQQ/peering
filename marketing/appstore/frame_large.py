"""Frames the iPad and iPhone Duo captures in raw/large/ into out/large/<device>/en/.

Captured by ListingShotTests.testStorePad on a simulator that was never paired with a real Mac.
"""
import sys, os
HERE=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,HERE)
os.environ['THEME']='light'
from PIL import Image, ImageDraw
import devices, frame, frame_minimal as fm
frame.LANG='en'

OUT=f'{HERE}/out/large'

def body(path, screen_w):
    """A plain dark body: the Duo's outer screen has no cutout to draw."""
    shot=Image.open(path).convert('RGB'); h=round(shot.height*screen_w/shot.width); shot=shot.resize((screen_w,h),Image.LANCZOS)
    b=round(screen_w*0.03); r=round(screen_w*0.11); W,H=screen_w+2*b,h+2*b
    out=Image.new('RGBA',(W,H),(0,0,0,0))
    out.paste((0,0,0,255),(0,0),devices.rounded_mask((W,H),[r]*4))
    out.paste(shot,(b,b),devices.rounded_mask((screen_w,h),[r-b]*4))
    out.alpha_composite(devices.rim((W,H),[r]*4,max(2,screen_w//300)))
    return out

def slide(kind, title, shot, W, H, size):
    fm.W, fm.H = W, H
    c=fm.ground(); d=ImageDraw.Draw(c)
    top=int(H*0.05); gap=int(size*1.14)
    y=fm.centred(d,title,fm.serif(size),top,fm.THEME['ink'],gap) if True else 0
    y+=int(H*0.025)
    if kind=='ipad':
        dev=devices.tablet(shot, int(W*0.82))
        room=H-y-int(H*0.04)
        if dev.height>room: dev=devices.tablet(shot, int(W*0.82*room/dev.height))
    else:
        dev=body(shot, int(W*0.80))
    devices.drop(c,dev,((W-dev.width)/2,y),int(W*0.025),int(W*0.012),0.5)
    return c.convert('RGB')

IPAD=[('session','Remote desktop for your Mac.'),('chat','Approve agents from anywhere.'),('keyboard','Esc, arrows and every modifier.'),('shortcuts','Every shortcut, one tap away.')]
DUO=[('session','Remote desktop\nfor your Mac.'),('keyboard','Type as if\nyou were there.'),('shortcuts','Every shortcut,\none tap away.'),('chat','Approve agents\nfrom anywhere.')]
for kind,items,W,H,size in (('ipad',IPAD,2752,2064,150),('duo',DUO,1398,2034,128)):
    d=f'{OUT}/{kind}/en'; os.makedirs(d,exist_ok=True)

    for i,(n,t) in enumerate(items,1):
        im=slide(kind,t,f'{HERE}/raw/large/{kind}/{n}.png',W,H,size); im.save(f'{d}/0{i}.png')
