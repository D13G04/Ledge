import json,os,shutil,subprocess
from concurrent.futures import ThreadPoolExecutor
T="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
def rr(x,y,w,h,r): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}"/>'
def c(h): return "srgb:"+",".join(f"{int(h[i:i+2],16)/255:.5f}" for i in (0,2,4))+",1.00000"
def g(a,b): return {"linear-gradient":[c(a),c(b)],"orientation":{"start":{"x":0.5,"y":0},"stop":{"x":0.5,"y":1}}}
def layer(n,svg,f,verre=True): return dict(name=n,svg=svg,fill=f,glass=verre)
def grp(ls,tr=0.5,om=0.5): return dict(layers=ls,tr=tr,om=om)
# Premier groupe = devant
I={
"1-dock":[grp([layer("a",rr(158,336,264,264,74),g("4FB4FF","0A7BFF"))],0.4),grp([layer("b",rr(380,336,264,264,74),g("5BE584","22C24E"))],0.4),grp([layer("c",rr(602,336,264,264,74),g("FFB84D","FF8A00"))],0.4),
          grp([layer("barre",rr(112,500,800,190,95),g("C3CBD8","8E98A9"))],0.6)],
"2-lever":[grp([layer("barre",rr(152,520,720,216,108),g("5CC2FF","0F7BFF"))],0.5),
            grp([layer("app",'<circle cx="512" cy="468" r="222"/>',g("FFD04A","FF9500"))],0.2)],
"3-ecran":[grp([layer("barre",rr(312,584,400,104,52),g("FFFFFF","E6EEFF"))],0.3),
           grp([layer("ecran",rr(172,272,680,480,112),g("45B0FF","0A6CFF"))],0.3)],
"4-l":[grp([layer("pied",rr(268,604,508,180,90),g("6FDCFF","1AA7F5"))],0.55),
       grp([layer("mat",rr(268,240,180,544,90),g("7C83FF","4A48EA"))],0.4)],
}
def faire(n):
    d=f"{n}.icon"; shutil.rmtree(d,ignore_errors=True); os.makedirs(d+"/Assets"); gs=[]
    for G in I[n]:
        L=[]
        for l in G["layers"]:
            open(f"{d}/Assets/{l['name']}.svg","w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024" fill="#000">{l["svg"]}</svg>')
            L.append({"name":l["name"],"image-name":l["name"]+".svg","glass":l["glass"],"fill":l["fill"]})
        gs.append({"layers":L,"shadow":{"kind":"layer-color","opacity":G["om"]},"specular":True,"translucency":{"enabled":True,"value":G["tr"]}})
    json.dump({"fill-specializations":[{"value":g("FFFFFF","EDF0F5")},{"appearance":"dark","value":g("242424","0E0E0E")}],"groups":gs,"supported-platforms":{"squares":["macOS"]}},open(d+"/icon.json","w"),indent=1)
    for r in ("Default","Dark"):
        p=subprocess.run([T,d,"--export-image","--output-file",f"{n}-{r}.png","--platform","macOS","--rendition",r,"--width","512","--height","512","--scale","2"],capture_output=True,text=True)
        if p.returncode or not os.path.exists(f"{n}-{r}.png"): print(n,r,p.stdout[-300:],p.stderr[-300:])
with ThreadPoolExecutor(4) as e: list(e.map(faire,I))
