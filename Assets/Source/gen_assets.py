# Procedural placeholder art generator for Packages/WorldAssets (not bundled; outside every SwiftPM target).
# Run: python3 -I Assets/Source/gen_assets.py <outdir> <workdir>
# Requires: Pillow==10.4.0 (pinned: ImageFont.load_default(size=...) then loads the bundled Aileron Regular,
#   CC0 1.0, Sora Sagano / Dot Colon; a different Pillow could switch fonts) and macOS `usdzip`.
# No network calls, no third-party input files.
import sys, os, json, random, subprocess, shutil, math
import PIL
from PIL import Image, ImageDraw, ImageFont, ImageChops
from PIL import features
assert features.check('freetype2'), 'Pillow needs FreeType (no silent bitmap-font fallback)'
assert PIL.__version__=='10.4.0', 'pin Pillow==10.4.0 so the sign font stays Aileron (see CREDITS)'
out = sys.argv[1]; work = sys.argv[2]
os.makedirs(out, exist_ok=True); os.makedirs(work, exist_ok=True)
tris = {}

def box(cx, cy, cz, sx, sy, sz):
    """cuboid centre + size -> points, counts, indices, normals(faceVarying), uvs"""
    x0,x1=cx-sx/2,cx+sx/2; y0,y1=cy-sy/2,cy+sy/2; z0,z1=cz-sz/2,cz+sz/2
    P=[(x0,y0,z0),(x1,y0,z0),(x1,y1,z0),(x0,y1,z0),(x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)]
    F=[(0,3,2,1),(4,5,6,7),(0,4,7,3),(1,2,6,5),(3,7,6,2),(0,1,5,4)]  # outward CCW (right-handed)
    return P,F

def mesh(name, boxes, mat, uv=False):
    pts=[];cnt=[];idx=[]
    for b in boxes:
        P,F=box(*b); o=len(pts); pts+=P
        for f in F: cnt.append(4); idx+=[o+i for i in f]
    n=len(cnt)*2
    s=f'''    def Mesh "{name}" (
        prepend apiSchemas = ["MaterialBindingAPI"]
    )
    {{
        int[] faceVertexCounts = {cnt}
        int[] faceVertexIndices = {idx}
        point3f[] points = {[tuple(round(v,4) for v in p) for p in pts]}
        uniform token subdivisionScheme = "none"
        rel material:binding = </Root/Materials/{mat}>
'''.replace("(","(").replace("[(","[(")
    if uv:
        s+='        texCoord2f[] primvars:st = [(0,0),(1,0),(1,1),(0,1)] (interpolation = "uniform")\n' if False else ''
    s+='    }\n'
    return s,n

def quad(name,mat,w,h,z=0.0,yc=0.0):
    x=w/2;y=h/2
    return f'''    def Mesh "{name}" (
        prepend apiSchemas = ["MaterialBindingAPI"]
    )
    {{
        int[] faceVertexCounts = [4]
        int[] faceVertexIndices = [0,1,2,3]
        point3f[] points = [({-x},{yc-y},{z}),({x},{yc-y},{z}),({x},{yc+y},{z}),({-x},{yc+y},{z})]
        normal3f[] normals = [(0,0,1),(0,0,1),(0,0,1),(0,0,1)] (interpolation = "faceVarying")
        texCoord2f[] primvars:st = [(0,0),(1,0),(1,1),(0,1)] (interpolation = "faceVarying")
        uniform token subdivisionScheme = "none"
        rel material:binding = </Root/Materials/{mat}>
    }}
''',2

def material(name,rgb=None,tex=None,rough=0.8,emis=None):
    if tex:
        col=f'''        color3f inputs:diffuseColor.connect = </Root/Materials/{name}/Tex.outputs:rgb>
        float inputs:roughness = {rough}
        token outputs:surface.connect = </Root/Materials/{name}/Surf.outputs:surface>
'''
        body=f'''        def Shader "Surf"
        {{
            uniform token info:id = "UsdPreviewSurface"
            color3f inputs:diffuseColor.connect = </Root/Materials/{name}/Tex.outputs:rgb>
            float inputs:roughness = {rough}
            token outputs:surface
        }}
        def Shader "ST"
        {{
            uniform token info:id = "UsdPrimvarReader_float2"
            string inputs:varname = "st"
            float2 outputs:result
        }}
        def Shader "Tex"
        {{
            uniform token info:id = "UsdUVTexture"
            asset inputs:file = @{tex}@
            float2 inputs:st.connect = </Root/Materials/{name}/ST.outputs:result>
            token inputs:wrapS = "repeat"
            token inputs:wrapT = "repeat"
            float3 outputs:rgb
        }}
'''
    else:
        e=f'            color3f inputs:emissiveColor = {emis}\n' if emis else ''
        body=f'''        def Shader "Surf"
        {{
            uniform token info:id = "UsdPreviewSurface"
            color3f inputs:diffuseColor = {rgb}
{e}            float inputs:roughness = {rough}
            token outputs:surface
        }}
'''
    return f'''        def Material "{name}"
        {{
            token outputs:surface.connect = </Root/Materials/{name}/Surf.outputs:surface>
{body}        }}
'''

def write_usdz(name, meshes, mats, textures=()):
    d=os.path.join(work,name); shutil.rmtree(d,ignore_errors=True); os.makedirs(d)
    t=0; body=''
    for s,n in meshes: body+=s; t+=n
    usda=f'''#usda 1.0
(
    defaultPrim = "Root"
    metersPerUnit = 1
    upAxis = "Y"
)
def Xform "Root"
{{
{body}    def Scope "Materials"
    {{
{''.join(mats)}    }}
}}
'''
    open(os.path.join(d,name+'.usda'),'w').write(usda)
    for tx in textures: shutil.copy(tx, d)
    dst=os.path.join(out,name+'.usdz')
    if os.path.exists(dst): os.remove(dst)
    subprocess.run(['usdzip','-r',dst,os.path.join(d,name+'.usda')] if False else ['usdzip',dst,name+'.usda']+[os.path.basename(t) for t in textures],check=True,cwd=d,capture_output=True)
    tris[name]=t*1  # quads counted below
    return dst

def tri_count(boxes): return len(boxes)*12

# Vehicles: forward is -Z, pivot at ground centre of footprint, y up. boxes in (cx,cy,cz,sx,sy,sz)
def vehicle(name, L, W, H, cabin, body_rgb, cabin_rgb=(0.15,0.2,0.25), wheelr=0.32):
    wy=wheelr; wh=wheelr*2
    wx=W/2-0.14  # outer wheel face 0.02 m inside the body side (no shared plane)
    wz=[-L*0.32, L*0.32]
    body_h=H*cabin['bodyFrac']
    bodyb=[(0,wy+body_h/2-0.05+0.0,0,W,body_h,L)]
    # cabin: (z offset, length frac, height)
    cz,cl,ch=cabin['z'],cabin['lenFrac'],H-(wy+body_h-0.05)
    cabb=[(0,wy+body_h-0.05+ch/2,cz*L,W*0.92,ch,L*cl)]
    wheels=[(sx*wx,wy,z,0.24,wh,wh) for sx in(-1,1) for z in wz]
    lights=[(sx*(W/2-0.28),wy+body_h*0.6,-L/2,0.3,0.12,0.04) for sx in (-1,1)]
    tails=[(sx*(W/2-0.28),wy+body_h*0.6,L/2,0.3,0.12,0.04) for sx in (-1,1)]
    ms=[mesh('Body',bodyb,'BodyMat'),mesh('Cabin',cabb,'GlassMat'),mesh('Wheels',wheels,'TyreMat'),
        mesh('Headlamps',lights,'LampMat'),mesh('Taillamps',tails,'TailMat')]
    n=tri_count(bodyb+cabb+wheels+lights+tails)
    mats=[material('BodyMat',body_rgb),material('GlassMat',cabin_rgb,rough=0.2),material('TyreMat',(0.05,0.05,0.05)),
          material('LampMat',(0.95,0.95,0.8),emis=(0.5,0.5,0.4)),material('TailMat',(0.7,0.05,0.05))]
    write_usdz(name,ms,mats); tris[name]=n
    return dict(file=name+'.usdz',size=[W,H,L],tris=n)

models={}
models['car_nippy']=vehicle('car_nippy',3.9,1.75,1.5,dict(bodyFrac=0.42,z=0.08,lenFrac=0.6),(0.95,0.55,0.1))
models['traffic_hatchback']=vehicle('traffic_hatchback',4.0,1.76,1.47,dict(bodyFrac=0.42,z=0.08,lenFrac=0.6),(0.2,0.45,0.75))
models['traffic_saloon']=vehicle('traffic_saloon',4.7,1.82,1.45,dict(bodyFrac=0.45,z=0.02,lenFrac=0.5),(0.6,0.6,0.62))
models['traffic_van']=vehicle('traffic_van',4.4,1.8,1.85,dict(bodyFrac=0.5,z=0.2,lenFrac=0.6),(0.92,0.92,0.9),wheelr=0.34)
models['traffic_lorry']=vehicle('traffic_lorry',9.0,2.5,3.6,dict(bodyFrac=0.78,z=-0.38,lenFrac=0.2),(0.8,0.8,0.82),wheelr=0.5)
models['traffic_bus']=vehicle('traffic_bus',10.8,2.55,4.4,dict(bodyFrac=0.68,z=0.0,lenFrac=0.98),(0.7,0.12,0.12),wheelr=0.5)

# Mobile speed camera van (D-P08): plain white van, unbranded, with a yellow rear camera housing and yellow stripe
def camvan():
    L,W,H=5.2,2.0,2.54; wr=0.34  # H = top of cab box (wr+1.4+0.8)
    body=[(0,wr+0.7,0,W,1.4,L)]; cab=[(0,wr+1.4+0.4,-L*0.28,W*0.92,0.8,L*0.3)]
    wheels=[(sx*(W/2-0.14),wr,z,0.24,wr*2,wr*2) for sx in(-1,1) for z in(-L*0.32,L*0.32)]
    housing=[(0,1.9,L/2-0.3,0.9,0.55,0.4)]
    stripe=[(0,wr+0.7,0,W+0.02,0.18,L*0.98)]  # 0.01 m proud of each body side
    ms=[mesh('Body',body,'VanMat'),mesh('Cabin',cab,'GlassMat'),mesh('Wheels',wheels,'TyreMat'),
        mesh('CameraHousing',housing,'CamMat'),mesh('Stripe',stripe,'StripeMat')]
    mats=[material('VanMat',(0.92,0.92,0.9)),material('GlassMat',(0.15,0.2,0.25),rough=0.2),material('TyreMat',(0.05,0.05,0.05)),
          material('CamMat',(1.0,0.82,0.0)),material('StripeMat',(1.0,0.82,0.0))]
    write_usdz('van_speedcamera',ms,mats); tris['van_speedcamera']=tri_count(body+cab+wheels+housing+stripe)
    return dict(file='van_speedcamera.usdz',size=[W,H,L],tris=tris['van_speedcamera'])
models['van_speedcamera']=camvan()

# Fixed yellow speed camera on a pole. Camera lens faces -Z... mounted facing +Z (oncoming = looks at approaching traffic)
def fixedcam():
    pole=[(0,2.25,0,0.12,4.5,0.12)]
    arm=[(0,4.3,0.3,0.08,0.08,0.6)]
    housing=[(0,4.1,0.7,0.45,0.9,0.5)]
    lens=[(0,4.2,0.96,0.3,0.3,0.03)]
    ms=[mesh('Pole',pole+arm,'PoleMat'),mesh('Housing',housing,'CamMat'),mesh('Lens',lens,'LensMat')]
    mats=[material('PoleMat',(0.5,0.5,0.52)),material('CamMat',(1.0,0.82,0.0)),material('LensMat',(0.05,0.05,0.08),rough=0.1)]
    write_usdz('camera_fixed_yellow',ms,mats); tris['camera_fixed_yellow']=tri_count(pole+arm+housing+lens)
    return dict(file='camera_fixed_yellow.usdz',size=[0.5,4.7,1.0],tris=tris['camera_fixed_yellow'])
models['camera_fixed_yellow']=fixedcam()

# Textures
random.seed(30)
def noise_png(path, size, base, var):
    im=Image.new('RGB',(size,size)); px=im.load()
    for y in range(size):
        for x in range(size):
            v=random.randint(-var,var); px[x,y]=tuple(max(0,min(255,b+v)) for b in base)
    im.save(path,optimize=True)
tex=os.path.join(work,'tex'); os.makedirs(tex,exist_ok=True)
try: font=ImageFont.load_default(size=150)
except Exception: font=ImageFont.load_default()
def small(size):
    return ImageFont.load_default(size=size)

def sign_png(path, kind):
    S=256; im=Image.new('RGBA',(S,S),(255,255,255,0)); d=ImageDraw.Draw(im)
    if kind.startswith('speed_'):
        n=kind.split('_')[1]
        d.ellipse((4,4,S-4,S-4),fill=(255,255,255,255)); d.ellipse((4,4,S-4,S-4),outline=(200,16,46,255),width=28)
        f=small(120); d.text((S/2,S/2),n,font=f,fill=(0,0,0,255),anchor='mm')
    elif kind=='camera_ahead':  # TSRGD 2016 diagram 878: white rectangle, black camera symbol, no text
        d.rectangle((0,0,S-1,S-1),fill=(255,255,255,255))
        k=(0,0,0,255)
        d.rounded_rectangle((34,92,S-34,184),radius=8,fill=k)      # camera body
        d.polygon([(70,92),(88,66),(140,66),(158,92)],fill=k)        # viewfinder hump
        d.rectangle((34,76,62,92),fill=k)                            # flash/side block
        d.ellipse((S/2-38,100,S/2+38,176),fill=(255,255,255,255))   # lens ring
        d.ellipse((S/2-24,114,S/2+24,162),fill=k)    # lens
    elif kind=='national_limit':  # TSRGD diagram 671: white disc, no outer ring, broad black diagonal band top-right to bottom-left
        disc=Image.new('L',(S,S),0); ImageDraw.Draw(disc).ellipse((4,4,S-4,S-4),fill=255)
        band=Image.new('L',(S,S),0)
        h=(S-8)/5/(2**0.5)   # horizontal offset so the perpendicular band width is 1/5 of the disc diameter
        ImageDraw.Draw(band).polygon([(S-h,0),(S+h,0),(h,S),(-h,S)],fill=255)
        im.paste((255,255,255,255),(0,0),disc)
        black=Image.new('RGBA',(S,S),(0,0,0,255))
        im.paste(black,(0,0),ImageChops.multiply(disc,band))
    im.save(path,optimize=True)

def sign(name, kind):
    p=os.path.join(tex,f'{name}_face.png'); sign_png(p,kind)
    pole=[(0,1.1,-0.08,0.07,2.2,0.07)]
    q,qn=quad('Face','FaceMat',0.75 if kind!='camera_ahead' else 0.9,0.75 if kind!='camera_ahead' else 0.9,z=0.0,yc=2.0 if kind!='camera_ahead' else 1.95)
    ms=[mesh('Pole',pole,'PoleMat'),(q,qn)]
    mats=[material('PoleMat',(0.5,0.5,0.52)),material('FaceMat',tex=f'{name}_face.png',rough=0.6)]
    write_usdz(name,ms,mats,[p]); tris[name]=tri_count(pole)+qn
    return dict(file=name+'.usdz',size=[0.9 if kind=='camera_ahead' else 0.75,2.4 if kind=='camera_ahead' else 2.375,0.1],tris=tris[name])
for k in ('speed_20','speed_30','speed_40','speed_50','speed_60','camera_ahead','national_limit'):
    models['sign_'+k]=sign('sign_'+k,k)

# Fascias: unbranded coloured slab with a plain pale name panel (no text)
def fascia(name,rgb,panel):
    slab=[(0,0.5,0,10.0,1.0,0.3)]; pan=[(0,0.5,0.16,6.0,0.6,0.02)]
    ms=[mesh('Slab',slab,'SlabMat'),mesh('Panel',pan,'PanelMat')]
    mats=[material('SlabMat',rgb),material('PanelMat',panel,rough=0.5)]
    write_usdz(name,ms,mats); tris[name]=tri_count(slab+pan)
    return dict(file=name+'.usdz',size=[10.0,1.0,0.32],tris=tris[name])
for n,c in {'supermarket':(0.1,0.55,0.35),'petrol':(0.85,0.85,0.2),'takeaway':(0.8,0.25,0.2),'food':(0.9,0.5,0.15),'generic':(0.55,0.55,0.6)}.items():
    models['fascia_'+n]=fascia('fascia_'+n,c,(0.96,0.96,0.94))

# Road textures (tileable-ish noise, 256px)
noise_png(os.path.join(out,'road_asphalt.png'),256,(70,70,74),12)
noise_png(os.path.join(out,'kerb_concrete.png'),128,(165,163,158),10)
def markings(path):
    im=Image.new('RGBA',(128,128),(0,0,0,0)); d=ImageDraw.Draw(im); d.rectangle((54,0,74,70),fill=(240,240,240,255)); im.save(path,optimize=True)
markings(os.path.join(out,'road_marking_dash.png'))
im=Image.new('RGBA',(128,128),(0,0,0,0)); d=ImageDraw.Draw(im); d.rectangle((54,0,74,127),fill=(240,240,240,255)); im.save(os.path.join(out,'road_marking_solid.png'),optimize=True)
json.dump(models,open(os.path.join(work,'models.json'),'w'),indent=1)
print(sum(m['tris'] for m in models.values()))
