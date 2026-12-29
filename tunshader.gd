extends RefCounted
# tubeOut: Shader der Tunnelwände (und des Tunnelbodens) – je Stil ein eigenes, kleines Grafikprogramm.
#
# Vorher steckten alle 39 Stile in EINEM Shader, der bei jedem Pixel nachsah, welcher Stil dran ist. Das Handy musste
# das Riesending beim Start übersetzen und für jeden Pixel Platz für den aufwendigsten Stil freihalten. Jetzt baut
# code(k) nur den Teil zusammen, der wirklich gebraucht wird – das Muster selbst ist dasselbe.
#
# In der Ferne liegen viele Linien und LEDs auf einem einzigen Pixel; das flimmerte. lp()/ledr() kennen die Größe eines
# Pixels auf der Wand (fpz längs, fps quer) und gehen dort weich in den Mittelwert über. Dieselbe Rechnung macht auch
# die weiche Ferne („Distance blur“, sf) – die Tiefenunschärfe der Engine über das ganze Bild entfällt im Rennen.
#
# light(): eigenes, einfaches Licht. Das normale rechnet je Pixel und Lampe sehr aufwendig und brannte direkt neben einer
# Lampe weiß aus (weißer Klecks unter jedem Gegner, John konnte Schiff und Flammenfarbe nicht sehen).

# Leuchtfarbe der Bodenlinien je Stil
const AC = {3: "vec3(.1)", 5: "vec3(1.,.75,.1)", 6: "vec3(1.,.5,.12)", 7: "vec3(.85,.3,1.)", 13: "vec3(.85,.3,1.)", 8: "vec3(.7,.3,1.)",
	9: "vec3(.5,.7,1.)", 10: "vec3(.9)", 11: "vec3(.1,.9,1.)", 12: "vec3(1.,.15,.2)", 14: "vec3(1.,.75,.25)", 15: "vec3(.95)",
	16: "vec3(.6,.9,1.)", 17: "vec3(.3,1.,.6)", 18: "vec3(1.,.45,.15)", 19: "vec3(.35,.5,1.)",
	20: "mix(vec3(.2,1.,.5),vec3(1.,.15,.1),mood)", 21: "vec3(.1,.9,1.)", 22: "vec3(.6,.4,1.)", 23: "vec3(1.,.2,.35)", 24: "vec3(.2,.9,1.)",
	25: "mix(vec3(.2,1.,.5),vec3(1.,.15,.1),mood)", 26: "vec3(1.,.8,.2)", 27: "vec3(.7,.4,1.)",
	28: "mix(vec3(.2,1.,.5),vec3(1.,.15,.1),chase)", 29: "vec3(1.,.9,.55)", 30: "vec3(1.,.08,.02)",
	31: ".6+.4*cos(6.2832*(z*.01+vec3(0.,.33,.67)))", 32: "vec3(1.,.78,.35)", 33: "vec3(1.,.35,.06)", 34: "vec3(1.,.85,.1)",
	35: "vec3(1.,.2,.8)", 36: "vec3(1.,.05,.05)", 37: "vec3(.15,.85,1.)", 38: "vec3(1.,.1,.12)", 39: "vec3(1.,.55,.2)",
	40: "vec3(.3,.9,1.)", 41: "vec3(1.)"}

# Werte, die das Spiel jedes Bild setzt – nur die, die der Stil wirklich benutzt, kommen in den Shader (siehe params())
const DYN = ["spd", "flow", "boost", "kill", "pz", "mood", "beat", "plat", "place", "chase", "gapf"]

const HEAD = """
// Bebenwelle wie auf der Fahrbahn – nur der Tunnelboden (UV.y > 1.5) hebt sich und glüht
uniform float qz=-1000.;uniform float qs=0.;uniform float qz2=-1000.;uniform float qs2=0.;uniform vec3 qc=vec3(1.,.42,.08);uniform float qg=1.;uniform float cq=0.;
uniform float tl = 1.;   // Tunnel-Licht (Neon-Regler in den Einstellungen)
uniform float sf = 1.;   // weiche Ferne (Einstellung „Distance blur“)
global uniform float lk_haze;global uniform float lk_rays;global uniform vec3 lk_col;
varying float qh;
float qw(float d,float s){return s*(1.6*exp(-pow(abs(d/2.6),2.))-.5*exp(-pow(abs((d+6.)/2.6),2.))+.22*exp(-pow(abs((d+12.)/2.4),2.)));}
float quake(float z){return qw(z-qz,qs)+qw(qz2-z,qs2);}
void vertex(){
	qh=0.;
	if(UV.y>1.5){
		if(qs+qs2>0.){float wz=cq>.5?UV2.x:(MODEL_MATRIX*vec4(VERTEX,1.)).z;qh=quake(wz);VERTEX+=NORMAL*qh;}
	}@VERTEX@
}
// Linie mit Abstand d, halber Breite w, Pixelbreite f
float l1(float d,float w,float f){return 1.-smoothstep(w,w+f*1.5+.0005,abs(d));}
// Linien im Abstand p: nah scharf, fern (mehrere je Pixel) ein gleichmäßiger Ton, höchstens g
float lpg(float x,float p,float w,float f,float g){
	float a=l1((fract(x/p)-.5)*p,w,f);
	return mix(a,min(max(2.*w/p,g),(2.*w+f)/p),smoothstep(.2,.5,f/p));
}
float lp(float x,float p,float w,float f){return lpg(x,p,w,f,.34);}
// weiche Kante: 1 solange x < e, Übergang eine Pixelbreite f
float ed(float x,float e,float f){return clamp((e-x)/max(f,.0005)+.5,0.,1.);}
// runde LEDs (Radius a…b in Rastereinheiten): nah Punkte, weiter weg Streifen, ganz fern der Mittelwert
float ledr(vec2 p,float cell,float a,float b,vec2 f){
	vec2 g=fract(p/cell)-.5;float rm=(a+b)*.5;
	float n=1.-smoothstep(a,b,length(g));
	float l=2.*sqrt(max(0.,rm*rm-g.x*g.x));
	vec2 k=smoothstep(vec2(.3),vec2(.85),f/cell);
	return mix(mix(n,l,k.y),3.1416*rm*rm,k.x);
}
float led(vec2 p,float cell,vec2 f){return ledr(p,cell,.18,.27,f);}
float h2(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float glyph(vec2 c,vec2 f){vec2 g=floor(f*vec2(3.,4.));return step(.45,h2(c*7.31+g));}
float vn(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(h2(i),h2(i+vec2(1.,0.)),f.x),mix(h2(i+vec2(0.,1.)),h2(i+vec2(1.,1.)),f.x),f.y);}
float fbm(vec2 p){return vn(p)*.55+vn(p*2.1)*.28+vn(p*4.3)*.17;}
"""

# Hilfsfunktionen, die nur einzelne Stile brauchen
const HELP = {
	6: """
vec4 hexc(vec2 uv){vec2 r=vec2(1.,1.732);vec2 h=r*.5;vec2 a=mod(uv,r)-h;vec2 b=mod(uv-h,r)-h;vec2 g=dot(a,a)<dot(b,b)?a:b;return vec4(g,uv-g);}
float hexd(vec2 p){p=abs(p);return max(dot(p,normalize(vec2(1.,1.732))),p.x);}
""",
	26: """
// 7-Segment-Ziffer (Platzanzeige an der Wand): p in 0..1 × 0..1
float seg7(int dg,vec2 p){
	int m=0;
	if(dg==0)m=119;else if(dg==1)m=36;else if(dg==2)m=93;else if(dg==3)m=109;else if(dg==4)m=46;
	else if(dg==5)m=107;else if(dg==6)m=123;else if(dg==7)m=37;else if(dg==8)m=127;else m=111;
	float r=0.;float w=.14;
	if((m&1)!=0)r=max(r,step(abs(p.y-.92),w*.5)*step(abs(p.x-.5),.32));
	if((m&2)!=0)r=max(r,step(abs(p.x-.12),w*.5)*step(abs(p.y-.72),.2));
	if((m&4)!=0)r=max(r,step(abs(p.x-.88),w*.5)*step(abs(p.y-.72),.2));
	if((m&8)!=0)r=max(r,step(abs(p.y-.5),w*.5)*step(abs(p.x-.5),.32));
	if((m&16)!=0)r=max(r,step(abs(p.x-.12),w*.5)*step(abs(p.y-.28),.2));
	if((m&32)!=0)r=max(r,step(abs(p.x-.88),w*.5)*step(abs(p.y-.28),.2));
	if((m&64)!=0)r=max(r,step(abs(p.y-.08),w*.5)*step(abs(p.x-.5),.32));
	return r;
}
""",
	40: """
float sdSeg(vec2 p,vec2 a,vec2 b){vec2 pa=p-a,ba=b-a;float h=clamp(dot(pa,ba)/dot(ba,ba),0.,1.);return length(pa-ba*h);}
// Daumenkino: Strichfigur/Ball als Einzelbild f (0..11); Abstand zur nächsten Linie
float flick(vec2 p,int an,float f){
	float ph=f/12.*6.2832;float d=1e3;
	if(an==0){
		float bob=.05*abs(sin(ph));
		vec2 hip=vec2(0.,-.1+bob);vec2 nk=hip+vec2(.1,.5);
		d=min(d,sdSeg(p,hip,nk));d=min(d,abs(length(p-(nk+vec2(.06,.17)))-.12));
		for(int i=0;i<2;i++){float sg=i==0?1.:-1.;float a=sg*.75*sin(ph);
			vec2 kn=hip+vec2(sin(a),-cos(a))*.32;float a2=a-.5-.5*sg*cos(ph);vec2 ft=kn+vec2(sin(a2),-cos(a2))*.3;
			d=min(d,sdSeg(p,hip,kn));d=min(d,sdSeg(p,kn,ft));
			float b=-sg*.85*sin(ph);vec2 el=nk+vec2(sin(b),-cos(b))*.25;vec2 hd=el+vec2(sin(b+1.2),-cos(b+1.2))*.2;
			d=min(d,sdSeg(p,nk,el));d=min(d,sdSeg(p,el,hd));}
	}else if(an==1){
		float hgt=abs(sin(ph*.5));float y=-.62+hgt*1.1;
		float sq=1.+.45*(1.-smoothstep(0.,.2,hgt));
		vec2 q=(p-vec2(0.,y))*vec2(1./sq,sq);d=abs(length(q)-.2);
		d=min(d,abs(p.y+.84));
	}else{
		float o=.5+.5*sin(ph);vec2 hip=vec2(0.,-.15);vec2 nk=vec2(0.,.35);
		d=min(d,sdSeg(p,hip,nk));d=min(d,abs(length(p-vec2(0.,.52))-.13));
		for(int i=0;i<2;i++){float sg=i==0?1.:-1.;
			d=min(d,sdSeg(p,hip,hip+vec2(sg*(.08+.3*o),-.6)));
			d=min(d,sdSeg(p,nk,nk+vec2(sg*(.25+.15*o),-.2+.75*o)));}
	}
	return d;
}
""",
}

# Wände, die sich wirklich bewegen/wölben (Teil der Vertex-Funktion)
const VERT = {
	22: "else{float zz=abs(UV.x);VERTEX+=NORMAL*(.35+.45*boost)*(.5+.5*sin(TIME*2.2-zz*.08))*smoothstep(.95,.6,UV.y);}",
	37: "else{float zz=abs(UV.x);float b=sin(3.14159*fract(zz/3.));VERTEX+=NORMAL*.34*pow(b,.6)*smoothstep(.97,.75,UV.y);}",
}

const FRAG = """
void fragment(){
	float z=abs(UV.x);float v=UV.y;float s=v*9.;
	mediump vec3 alb=vec3(.05);mediump vec3 em=vec3(0.);mediump float rg=.6;mediump float mt=0.;
	// Größe eines Pixels auf der Wand; in der Ferne größer gerechnet = weich
	float wd=length(VERTEX);
	float soft=1.+sf*2.5*smoothstep(36.,95.,wd);
	float fpz=fwidth(UV.x)*soft;float fps=fwidth(UV.y)*9.*soft;
	vec2 fp=vec2(fps,fpz);
	if(v>1.5){
		// Boden gehört zum Tunnel (John): Grundfläche in der Tunnelfarbe, feste Querfugen alle 4 m und Spurlinien
		// bleiben stur stehen – daran sieht man das Tempo, egal was die Wände machen
		float lt=v-2.;float fpl=fps/9.;
		mediump vec3 ac=@AC@;
@FLOOR@
@KILL@		em+=qc*qg*clamp(abs(qh)*1.6,0.,3.);   // Bebenkamm glüht
	}else{
@WALL@
		em*=tl;
@CRU@	}
	// Dunst und Lichtstrahlen (Regler „Look“): nur gerechnet – die Ferne versinkt in der Tunnelfarbe, Strahlen fächern aus der Tiefe auf
	if(lk_haze>0.){float hz=1.-exp(-max(wd-14.,0.)*.012*lk_haze);alb*=1.-hz;em=em*(1.-.6*hz)+lk_col*.09*hz;}
	if(lk_rays>0.){
		vec2 q=VERTEX.xy/max(-VERTEX.z,.1);float an=atan(q.y,q.x);
		float ry=(.5+.5*sin(an*7.+TIME*.21))*(.5+.5*sin(an*12.-TIME*.33+1.3));
		em+=lk_col*ry*ry*exp(-length(q)*1.7)*smoothstep(3.,26.,wd)*lk_rays*.3;
	}
	// Explosionslicht (FX Lab → Boom): solange nichts explodiert, kostet das nur diesen einen Vergleich
	if(ex_ac.a+ex_bc.a+ex_w.y+ex_w.w>0.&&(CAMERA_VISIBLE_LAYERS&65536u)!=0u)em+=exg((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz);
	ALBEDO=alb;ROUGHNESS=rg;METALLIC=mt;EMISSION=em;
}
@LIGHT@"""

# Explosionslicht der eigenen Explosion (tubeOut): gerechnet statt mit einer Lampe beleuchtet. Eine echte Lampe lässt die
# Engine für jeden Pixel in ihrer Reichweite das volle Licht rechnen (und brannte nah dran weiß aus); hier ist es eine
# Handvoll Rechenschritte – und solange nichts explodiert, nur ein einziger Vergleich.
# ex_a/ex_b = Ort der zwei stärksten Explosionen (w = 1/Reichweite²), ex_ac/ex_bc = Farbe und Stärke,
# ex_w = (Abstand der Lichtwelle, ihre Stärke) für beide. Das Spiel setzt sie jedes Bild (_bx_lights in main.gd).
# Die Raketenkamera (sieht Ebene PIP_NOT = 65536 nicht) lässt ihn weg: sie hat ihren eigenen Knall in Zeitlupe mit eigener Lampe.
# exg(): Schein + Lichtwelle für Wände und Bauteile · exs(): Schein für Schiffe (die dem Feuer zugewandte Seite leuchtet)
const EXL = """
global uniform vec4 ex_a;global uniform vec4 ex_ac;global uniform vec4 ex_b;global uniform vec4 ex_bc;global uniform vec4 ex_w;
vec3 exl(vec3 ex_d,vec4 ex_p,vec4 ex_c,vec2 ex_v){
	float ex_q=dot(ex_d,ex_d);float ex_g=1./(1.+ex_q*ex_p.w);ex_g*=ex_g*ex_c.a;ex_g=ex_g/(1.+ex_g*1.6);   // nah dran begrenzt: die Wand wird nie weiß
	float ex_r=sqrt(ex_q)-ex_v.x;float ex_n=max(0.,1.-ex_r*ex_r*3.);
	return ex_c.rgb*ex_g+(ex_c.rgb+.3)*(ex_v.y*ex_n*ex_n);
}
vec3 exg(vec3 ex_x){
	vec3 ex_s=vec3(0.);
	if(ex_ac.a+ex_w.y>0.)ex_s+=exl(ex_x-ex_a.xyz,ex_a,ex_ac,ex_w.xy);
	if(ex_bc.a+ex_w.w>0.)ex_s+=exl(ex_x-ex_b.xyz,ex_b,ex_bc,ex_w.zw);
	return ex_s;
}
vec3 exs(vec3 ex_x,vec3 ex_m,vec4 ex_p,vec4 ex_c){
	vec3 ex_d=ex_p.xyz-ex_x;float ex_q=dot(ex_d,ex_d);
	float ex_g=1./(1.+ex_q*ex_p.w);ex_g*=ex_g*ex_c.a;
	return ex_c.rgb*(ex_g*max(dot(ex_m,ex_d)*inversesqrt(ex_q+.01)*.6+.4,0.));
}
"""
# Zeile für fragment(): Schein und Lichtwelle auf die Fläche
const EXF = "	if(ex_ac.a+ex_bc.a+ex_w.y+ex_w.w>0.&&(CAMERA_VISIBLE_LAYERS&65536u)!=0u)EMISSION+=exg((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz);\n"

# eigenes Licht (auch für die 3D-Teile in den Tunneln): Farbe bleibt Farbe – nah an der Lampe begrenzt statt weiß ausgebrannt
const LIGHT = """
void light(){
	if(ATTENUATION>.001){   // außer Reichweite: gar nicht erst rechnen (die Wandstücke sind lang, die Triebwerkslichter reichen nur 8 m)
		float nl=dot(NORMAL,LIGHT);
		float a=ATTENUATION/(1.+ATTENUATION*.55);
		vec3 c=LIGHT_COLOR*.3183*a;
		c=c/(1.+max(c.r,max(c.g,c.b))*.22);
		DIFFUSE_LIGHT+=c/(1.+max(c.r,max(c.g,c.b))*.6)*max(nl,0.);
		float nh=max(dot(NORMAL,normalize(LIGHT+VIEW)),0.);
		float n2=nh*nh;float n8=n2*n2;n8*=n8;
		SPECULAR_LIGHT+=c*(n8*.045+n8*n8*n8*n8*.16+.03)*smoothstep(-.1,.3,nl);
	}
}
"""

const CRU = """		if(cru>.001){
			// Neon Cruise: Wand als LED-Leinwand an beiden Seiten, wandert mit dir mit (48 m pro Bild), von innen lesbar
			float uu=UV.x-sign(UV.x)*(pz-16.);
			float lu=fract(uu/48.);
			float ly=(v-.1)/.8;
			vec2 lg=vec2(192.,72.);
			vec2 cell=floor(vec2(lu,ly)*lg);
			vec2 fr=fract(vec2(lu,ly)*lg)-.5;
			float dotm=1.-smoothstep(.28,.45,length(fr));
			vec3 lc=texture(led_t,(cell+.5)/lg).rgb;
			float ins=step(0.,ly)*step(ly,1.);
			float fr2=max(l1(lu*48.,.08,fpz),l1((lu-1.)*48.,.08,fpz));
			vec3 ledc=lc*dotm*1.9*ins+vec3(.02,.02,.03)*dotm*ins+vec3(.6,.2,1.)*fr2*.4*ins;
			em=mix(em,ledc,cru);alb=mix(alb,vec3(.01),cru);mt=mix(mt,.2,cru);rg=mix(rg,.5,cru);
		}
"""


# Boden je Stil
static func floor_code(k: int) -> String:
	var t = ""
	if k == 41:
		# Noir (John): Boden schwarz, nur alle 16 m ein weißer Punkt in der Mitte und versetzt zwei an den Seiten
		return """		float bz=(fract(z/16.)-.5)*16.;float bz2=(fract((z+8.)/16.)-.5)*16.;
		float fl=max(fpz,fpl*2.4);
		float kk=max(l1(length(vec2(bz,lt*2.4)),.42,fl),l1(length(vec2(bz2,(abs(lt)-.72)*2.4)),.3,fl));
		kk*=min(1.,.6/max(fpz,.01));   // fern: wird ein Punkt über mehrere Meter verwischt, darf er nicht so hell bleiben wie nah
		alb=vec3(.004);rg=.25;mt=.4;em=vec3(1.)*kk*(1.6+boost*1.2);"""
	var bo = "+boost*1.5" if k >= 8 else ""   # Labor bis Raster: Boden ohne Boost-Aufhellung (war nie anders zu sehen)
	t += "		alb=%s;rg=.35;mt=.4;\n" % ("vec3(.8,.81,.83)" if k == 3 else "vec3(.025,.027,.035)")
	t += "		float kk=max(lpg(z,4.,.06,fpz,.15),max(l1(abs(lt)-.5,.012,fpl),l1(abs(lt)-.97,.02,fpl)));\n"
	if k in [8, 9, 12]:
		t += "		float cz=fract(z/8.)*8.;kk=max(kk,l1(cz-4.-abs(lt)*3.,.12,fpz)*step(abs(lt),.35));\n"
	t += "		kk*=1.-.75*smoothstep(30.,85.,wd);\n"   # fern: Boden tritt zurück, sonst liegt dort ein greller Farbfleck
	if k == 3:
		t += "		alb=mix(alb,vec3(.02),kk);em=vec3(.12)*(1.-kk);\n"
	else:
		t += "		em=ac*kk*(1.1%s)+ac*.04;\n" % bo
	if k == 13:
		t += "		float g=max(lp(z,2.,.03,fpz),lp(lt,.25,.006,fpl));em=max(em,vec3(1.,.2,.8)*g*1.4);\n"
	if k == 14:
		t += "		float tr=lp(lt+.1667,.3333,.008,fpl)*step(.6,h2(vec2(floor(lt*3.+.5),floor(z/6.))));\n"
		t += "		float pl=exp(-pow(fract((z-TIME*40.)/30.)*30.,2.)/8.);em=max(em,ac*tr*(.4+3.*pl));\n"
	return t


# vollständiger Shader für Stil k; cru = zusätzlich die LED-Leinwand für den Neon Cruise
static func code(k: int, cru := false) -> String:
	var fr = FRAG.replace("@AC@", AC.get(k, "vec3(.2,1.,.9)")).replace("@FLOOR@", floor_code(k)).replace("@WALL@", WALL[k])
	fr = fr.replace("@KILL@", "		em+=vec3(1.,.1,.1)*kill*.6;\n" if k >= 8 else "").replace("@CRU@", CRU if cru else "").replace("@LIGHT@", LIGHT)
	var hd = HEAD.replace("@VERTEX@", VERT.get(k, "")) + str(HELP.get(k, ""))
	var t = "shader_type spatial;\nrender_mode cull_disabled;\n"
	for p in params(hd + fr):
		t += "uniform float %s = %s;" % [p, "1." if p in ["place", "gapf"] else "0."]
	if cru:
		t += "uniform float cru = 0.;uniform sampler2D led_t : filter_nearest;"
	return t + hd + EXL + fr


# Bauteile im Tunnel (Säulen, Spanten, Platten, Metall, Fahrbahn): Tunnel-Licht (LIGHT) und dasselbe gerechnete
# Explosionslicht wie die Wand. c = Shader, dessen letzte Funktion fragment() ist
static func lit(c: String) -> String:
	var i = c.find("void fragment()")
	var j = c.rfind("}")
	if i < 0 or j < i:
		return c + LIGHT
	return c.substr(0, i) + EXL + c.substr(i, j - i) + EXF + "}\n" + LIGHT


# welche der ständig wechselnden Werte kommen im Text vor?
static func params(t: String) -> Array:
	var o = []
	for p in DYN:
		var re = RegEx.new()
		re.compile("(?<![A-Za-z0-9_.])%s(?![A-Za-z0-9_])" % p)
		if re.search(t) != null:
			o.append(p)
	return o


# Wandmuster je Stil. Verfügbar: z (m längs), s (0 Decke … 9 Fahrbahnrand), v (0…1), fpz/fps (Pixelgröße längs/quer), fp = (fps, fpz)
const WALL = {
	3: """		// Labor: klinisch weiß, schwarze Fugen und Pfeile
		float y=s-4.4;float cz=(fract(z/2.)-.5)*2.;float fc=fpz+1.4*fps;
		float ch=mix(l1(cz+abs(y)*1.4-.35,.09,fc),min(.42,(.18+fc)/2.),smoothstep(.2,.5,fc/2.))*step(abs(y),.55)*step(fract(z/24.),.34);
		float k=max(max(lp(z,6.,.04,fpz),ch),max(l1(s-3.1,.025,fps),l1(s-5.7,.025,fps)));
		alb=mix(vec3(.86,.87,.89),vec3(.02),k);rg=.35;em=vec3(.16)*(1.-k);""",
	4: """		// Puls: Leuchtringe mit Lauflicht nach vorn
		alb=vec3(.02,.03,.04);rg=.35;mt=.5;
		float d=fract((z-TIME*75.)/120.)*120.;float dw=min(d,120.-d);
		float pl=exp(-dw*dw/70.);
		em=vec3(.2,1.,.9)*lp(z,5.,.12,fpz)*(.35+3.2*pl);""",
	5: """		// Industrie: Blech, Warnstreifen, orange Rundumleuchten
		alb=vec3(.33,.32,.3);mt=.6;rg=.45;
		alb*=1.-.6*lp(z,4.,.03,fpz);
		float inb=step(6.7,s)*step(s,7.7);
		float stp=mix(step(.5,fract((z+s)*.5)),.5,smoothstep(.5,1.4,fpz));
		alb=mix(alb,mix(vec3(.02),vec3(1.,.78,.05),stp),inb);
		vec2 p=vec2((fract(z/20.)-.5)*20.,s-2.2);float r=length(p);
		float a=TIME*6.+floor(z/20.)*1.7;
		float sw=pow(max(0.,cos(atan(p.y,p.x)-a)),10.)*(1.-smoothstep(.3,3.,r));
		em=vec3(1.,.45,.05)*(l1(r,.28,max(fps,fpz))*2.6+sw*1.1);""",
	6: """		// Waben: Sechsecke glimmen in deiner Nähe auf
		vec4 hc=hexc(vec2(z,s)*.9);
		float e=mix(smoothstep(.38,.47,hexd(hc.xy)),.28,smoothstep(.3,.9,max(fps,fpz)*.9));
		float nr=exp(-max(0.,wd-3.)/12.);
		alb=vec3(.08,.06,.05);rg=.5;
		em=vec3(1.,.5,.12)*(e*(.08+2.2*nr)+(1.-e)*nr*.12);""",
	7: """		// Raster: schwarzes Neongitter
		float g=max(lp(z,2.,.03,fpz),lp(s,1.5,.03,fps));
		alb=vec3(.01);rg=.3;
		em=mix(vec3(.75,.3,1.),vec3(.1,.9,1.),step(.5,fract(z/40.)))*g*1.8;""",
	8: """		// Datenstrom: Zeichenkolonnen in Lila (John: Grün gefiel nicht); das Muster liegt auf zz = z - flow (das Spiel lässt es mal stehen, mal mitfahren)
		float zz=z-flow;
		vec2 cs=vec2(.42,.55);vec2 c=floor(vec2(s,zz)/cs);vec2 f=fract(vec2(s,zz)/cs);
		float col=h2(vec2(c.x,7.));
		float head=fract(col*3.7-zz*(.02+col*.03)-TIME*(.25+col*.5));
		float tr=pow(head,6.);
		float gl=glyph(c+floor(TIME*(2.+col*6.)*step(.85,h2(c))),f)*step(.08,f.x)*step(.08,f.y)*step(f.x,.92)*step(f.y,.92);
		gl=mix(gl,.388,smoothstep(.08,.3,max(fps,fpz)));   // fern: gleichmäßig statt Pixelgeriesel
		alb=vec3(.015,.008,.02);rg=.4;
		em=vec3(.7,.25,1.)*gl*(.12+1.6*tr)*(1.+1.5*boost)+vec3(.95,.85,1.)*gl*step(.985,head)*2.;
		em+=vec3(.45,.15,.7)*lp(z,8.,.03,fpz)*.8;   // feste Fugen fürs Tempo
		em=mix(em,vec3(1.,.15,.1)*max(gl,.2)*1.8,kill*.7);""",
	9: """		// Hyperraum: Lichtstreifen, die mit dem Tempo länger werden
		float lnI=floor(s/.22);float r=h2(vec2(lnI,3.));
		float L=2.+spd*.12+boost*25.;float per=18.+r*30.;
		float zz=fract((z+r*100.)/per)*per;
		float st=step(zz,L)*smoothstep(0.,L,zz);
		float w=lp(s,.22,.018,fps);
		// John: normal ruhig (wenige, farbige Streifen), erst bei Turbo/Boost das volle weiße Feuerwerk
		float on=mix(step(.72,r),1.,smoothstep(.15,.7,boost));
		vec3 calm=mix(vec3(.35,.45,1.),vec3(.7,.35,1.),r);
		alb=vec3(.005,.006,.012);rg=.3;
		em=mix(calm*.75,mix(vec3(.5,.7,1.),vec3(1.),r)*2.,smoothstep(.1,.8,boost))*st*w*on*(1.+boost)+vec3(.05,.08,.2)*.15;
		em+=vec3(.3,.45,1.)*lp(z,10.,.02,fpz)*.5;""",
	10: """		// Zeichen: dunkel mit aufblitzenden Zeichen
		vec2 cs=vec2(.5,.7);vec2 c=floor(vec2(s,z)/cs);vec2 f=fract(vec2(s,z)/cs);
		float t=floor(TIME*7.+h2(c)*13.);
		float on=step(.988,h2(c+t*.37));
		float gl=glyph(c+t,f)*step(.1,f.x)*step(.1,f.y)*step(f.x,.9)*step(f.y,.9);
		alb=vec3(.008);rg=.8;
		em=vec3(1.)*gl*on*2.5+vec3(.06)*lp(z,6.,.02,fpz);""",
	11: """		// LED 1: Punktraster, über das Lichtwellen und Streifen wandern
		float dot0=ledr(vec2(s,z),.25,.18,.26,fp);
		vec2 c=floor(vec2(s,z)/.25);
		float w1=exp(-pow(fract((z-TIME*55.)/70.)*70.-6.,2.)/10.);
		float w2=exp(-pow(fract((s*6.+z*.4+TIME*9.)/40.)*40.-3.,2.)/3.);
		float top=step(v,.18)*exp(-pow(fract((z+TIME*30.)/25.)*25.-2.,2.)/6.);
		float lv=.05+1.6*w1+1.1*w2+2.*top+.6*step(.993,h2(c+floor(TIME*5.)))*step(fpz,.2);
		alb=vec3(.01);rg=.5;
		em=mix(vec3(.1,.9,1.),vec3(1.,.25,.8),step(.5,fract(z/90.)))*dot0*lv*(1.+boost);""",
	12: """		// Scanner: ein roter Laserring läuft vor dir durch die Röhre und macht das Gitter kurz sichtbar
		float zr=pz+45.-fract(TIME*.7)*70.;
		float d=abs(z-zr);
		float ringL=exp(-d*d*3.);
		float reveal=exp(-d/6.);
		float g=max(lp(z,1.5,.025,fpz),lp(s,1.,.025,fps));
		alb=vec3(.012);rg=.4;mt=.6;
		em=vec3(1.,.1,.15)*ringL*4.+vec3(.2,.9,1.)*g*reveal*1.4+vec3(.08,.3,.4)*g*.06;""",
	13: """		// Synthwave-Röhre: Farbverlauf Magenta → Violett, feines Neon-Raster, Sonnenstreifen an der Decke
		vec3 a=mix(vec3(.5,.05,.4),vec3(.05,.02,.15),v);
		float g=max(lp(z,3.,.03,fpz),lp(s,1.2,.02,fps));
		float sun=step(v,.25)*step(.5,fract(v*24.))*(1.-v*3.);
		alb=a*.25;rg=.3;
		em=a*.35+vec3(.1,.9,1.)*g*.9+vec3(1.,.55,.2)*sun*.8;""",
	14: """		// Platine: Leiterbahnen längs und quer, Lichtimpulse rasen nach vorn
		float tx=floor(s/.6);float r=h2(vec2(tx,1.));float sx=fract(s/.6)-.5;
		float tr=lp(s,.6,.03,fps)*step(.35,r);
		float pj=6.+r*10.;
		// Querbahnen: eine je Teilung, sitzt kurz hinter deren Anfang
		float jog=step(.7,h2(vec2(tx,floor(z/pj))))*lp(z+.48*pj,pj,.03,fpz);
		float pad=(1.-smoothstep(.06,.1+fps,length(vec2(sx*.6,(fract(z/3.)-.5)*3.))))*smoothstep(.3,.08,fpz);
		float pl=exp(-pow(fract((z-TIME*(50.+r*40.)+r*200.)/(40.+r*30.))*(40.+r*30.),2.)/12.);
		alb=vec3(.01,.03,.04);rg=.5;mt=.3;
		em=vec3(1.,.72,.25)*(tr+jog)*(.18+3.*pl)*(1.+boost)+vec3(.2,.9,.8)*pad*step(.5,r)*.5;""",
	15: """		// Glitch: schwarz, weiße Strichcode-Balken quer zur Röhre, die immer wieder springen, mit Farbversatz
		float t=floor(TIME*9.);float band=floor(z/2.5);
		float gl=step(.82,h2(vec2(band,t)));
		float bw=h2(vec2(floor(z*6.+gl*t*13.),band));
		float bar=step(.55,bw)*step(abs(fract(z/2.5)-.5),.42);
		float sh=gl*.08;
		float r=step(.55,h2(vec2(floor((z+sh)*6.+gl*t*13.),band)))*step(abs(fract(z/2.5)-.5),.42);
		float kf=smoothstep(.08,.3,fpz);bar=mix(bar,.38,kf);r=mix(r,.38,kf);
		alb=vec3(.005);rg=.6;
		em=vec3(r,bar,bar)*(.25+gl*1.6)+vec3(.15)*lp(z,10.,.02,fpz);""",
	16: """		// Hologramm: schillernde Folie, deren Farbe mit dem Blickwinkel wandert, feine Scanlinien laufen durch
		float fr=1.-abs(dot(normalize(NORMAL),normalize(VIEW)));
		vec3 ir=.5+.5*cos(6.2832*(fr*1.6+z*.02+vec3(0.,.33,.67)));
		float scan=.7+.3*step(.5,fract(s*14.-TIME*2.));
		float rib=lp(z,5.,.03,fpz);
		alb=vec3(.02);rg=.15;mt=.8;
		em=ir*(.18+fr*1.1)*scan+vec3(.7,.9,1.)*rib*.9;""",
	17: """		// Equalizer: Balken wachsen an beiden Wänden von unten nach oben, wie eine Musikanzeige
		float bx=floor(z/1.2);float f=fract(z/1.2);
		float hgt=.15+.75*abs(sin(TIME*(2.+h2(vec2(bx,1.))*5.)+bx*.7))*(.6+.4*boost+.3*kill);
		float on=step(1.-v,hgt)*mix(step(.12,f)*step(f,.88),.76,smoothstep(.3,.9,fpz));
		float seg=step(.25,fract((1.-v)*14.));
		vec3 col=mix(vec3(.2,1.,.5),vec3(1.,.2,.3),smoothstep(.3,.9,1.-v));
		alb=vec3(.01);rg=.5;
		em=col*on*seg*1.6+vec3(.1,.4,.25)*lp(z,6.,.02,fpz);""",
	18: """		// LED 2: große runde LEDs in Bernstein bis Pink; von Punkten vor dir laufen Kreiswellen über die Röhre,
		// die Farbe wandert mit; dazu ein heller Lauf-Schriftbalken oben
		vec2 cell=vec2(.32,.32);vec2 c=floor(vec2(s,z)/cell);
		float d0=ledr(vec2(s,z),.32,.22,.34,fp);
		vec2 cp=(c+.5)*cell;
		float e=0.;
		for(int i=0;i<3;i++){
			float fi=float(i);
			float per=2.2+fi*.7;float tt=TIME/per+fi*.37;float ph=fract(tt);
			vec2 o=vec2(4.5+sin(floor(tt)*3.1+fi)*3.,pz+25.+fi*18.+h2(vec2(floor(tt),fi))*20.);
			float r=length((cp-o)*vec2(1.,.5));
			e+=exp(-pow(r-ph*26.,2.)/2.)*(1.-ph);
		}
		float top=step(v,.16)*step(.5,fract((z-TIME*24.)/3.));
		vec3 col=.5+.5*cos(6.2832*(z*.01+TIME*.08+vec3(0.,.15,.35)));
		col=mix(vec3(1.,.45,.1),vec3(1.,.15,.6),col.x);
		alb=vec3(.008);rg=.5;
		em=col*d0*(.05+2.4*e+1.2*top)*(1.+boost);""",
	19: """		// LED 3: eckige Pixel; Plasma-Farbfeld wie in alten Demos, dazu große Pfeile, die schnell nach vorn rasen
		vec2 cell=vec2(.28,.28);vec2 c=floor(vec2(s,z)/cell);vec2 g=abs(fract(vec2(s,z)/cell)-.5);
		vec2 kf=smoothstep(vec2(.3),vec2(.85),fp/.28);
		float sq=mix(step(g.x,.38),.76,kf.x)*mix(step(g.y,.38),.76,kf.y);
		vec2 q=c*.35;
		float pl=sin(q.x+TIME*1.3)+sin(q.y*.5+TIME*.9)+sin((q.x+q.y)*.4+TIME*1.7)+sin(length(q-vec2(8.,pz*.17))*.6-TIME*2.);
		vec3 col=.5+.5*cos(pl*1.4+vec3(0.,2.1,4.2));
		col=mix(vec3(.1,.2,1.),vec3(.2,1.,.9),col.y)*mix(1.,1.6,col.z);
		float zz=z-TIME*90.;float az=fract(zz/14.)*14.;float y=abs(s-4.5);
		float arr=step(abs(az-7.+y*1.1),.6)*step(y,2.4);
		alb=vec3(.006);rg=.45;
		em=sq*(col*(.12+.35*step(.6,fract(pl)))+vec3(1.,.95,.8)*arr*1.8)*(1.+boost*1.5);""",
	20: """		// Lebendiger Tunnel: LED-Haut, die auf das Rennen reagiert – ruhig grün, wenn du vorn bist, unruhig rot,
		// wenn es eng wird; ein Auge an der Decke folgt dir mit dem Blick; bei Abschuss zuckt alles
		float d=led(vec2(s,z),.25,fp);
		float jit=kill*sin(TIME*60.)*.5;
		float calm=.5+.5*sin(TIME*(1.2+mood*5.)-z*.05+jit);
		float flick=step(.97-mood*.12,h2(floor(vec2(s,z)/.25)+floor(TIME*(4.+mood*14.))));
		flick=mix(flick,.03+mood*.12,smoothstep(.08,.22,fpz));   // fern: ruhiger Mittelwert
		vec3 col=mix(vec3(.15,1.,.45),vec3(1.,.12,.08),mood);
		float ez=floor((z+30.)/60.)*60.;   // alle 60 m ein Auge
		vec2 ep=vec2(s-4.5,(z-ez)*.18);
		float er=length(ep);
		vec2 pp=vec2(plat*.9,clamp((pz-ez)*.04,-1.,1.));
		float pupil=1.-smoothstep(.55,.7,length(ep-pp));
		float iris=(1.-smoothstep(1.3,1.45,length(ep-pp*.6)))*(1.-pupil);
		float eyem=step(er,2.35)*step(.5,1.-step(.93,fract(TIME*.3)));
		alb=vec3(.006);rg=.5;
		em=col*d*(.08+.9*calm*.4+flick*1.4)*(1.+kill*3.);
		em=mix(em,d*(vec3(1.)*.9*(1.-iris-pupil)+col*2.2*iris),eyem*step(abs(s-4.5),2.5));""",
	21: """		// Fake-3D: LED-Würfel scheinen aus der Wand zu ragen (Seitenflächen je nach Blickrichtung, wie 3D-Leinwände)
		vec2 c=floor(vec2(s,z)/1.6);vec2 f=fract(vec2(s,z)/1.6);
		float on=step(.55,h2(c));
		float hgt=.25+.55*h2(c+3.1);
		float dz=(c.y*1.6+.8)-pz;float ds=(c.x*1.6+.8)-6.5;
		vec2 o=vec2(-clamp(ds*.06,-.4,.4),-clamp(dz*.025,-.45,.45))*hgt;
		vec2 fr=f-.5;float fe=max(fps,fpz)/1.6;
		float front=ed(max(abs(fr.x-o.x),abs(fr.y-o.y)),.3,fe);
		float sidev=0.;
		for(int i=1;i<6;i++){float t=float(i)/6.;sidev=max(sidev,ed(max(abs(fr.x-o.x*t),abs(fr.y-o.y*t)),.3,fe));}
		float side=sidev*(1.-front);
		float d=led(vec2(s,z),.2,fp);
		vec3 ca=mix(vec3(.1,.9,1.),vec3(1.,.25,.8),step(.5,h2(c+7.)));
		alb=vec3(.006);rg=.5;
		em=on*(ca*front*1.5+ca*side*.35)*d+(1.-on)*vec3(.04,.12,.16)*d+ca*on*front*boost;""",
	22: """		// Atmender Tunnel: die Röhre zieht sich zusammen und weitet sich wieder (Wände bewegen sich wirklich),
		// LEDs leuchten im Atemrhythmus; auf Boost wird sie enger
		float br=.5+.5*sin(TIME*2.2-z*.08);
		float d=led(vec2(s,z),.24,fp);
		float rings=lp(z-TIME*6.,4.,.08,fpz);
		alb=vec3(.008);rg=.45;
		em=mix(vec3(.4,.3,1.),vec3(.1,.9,1.),br)*d*(.12+1.2*br*br)+vec3(.6,.5,1.)*rings*d*.8;""",
	23: """		// Herzschlag: im Takt der Musik schießt ein Lichtpuls von vorne nach hinten über alle LEDs
		float d=led(vec2(s,z),.25,fp);
		float zp=pz+70.-beat*110.;
		float hp=exp(-pow((z-zp)/3.,2.))+.5*exp(-pow((z-zp-14.)/2.5,2.));
		float base=.06+.05*sin(z*.3);
		alb=vec3(.006);rg=.5;
		em=vec3(1.,.18,.32)*d*(base+2.6*hp)*(1.+boost)+vec3(1.,.6,.7)*d*hp*.6;""",
	24: """		// Spiegeltunnel: schwarze LED-Wände, auf denen dein Gleiter als Pixelbild neben dir mitfliegt
		vec3 pcol=vec3(.2,.9,1.);
		vec2 c=floor(vec2(s,z)/.22);
		float d=led(vec2(s,z),.22,fp);
		vec2 q=vec2((c.x*.22-5.6)/1.6,(c.y*.22-(pz+5.))/3.2);   // Gleiter-Raum: x quer, y längs (vorn = +)
		q.x-=plat*.15;
		float body=step(abs(q.x),.5*(1.-clamp(q.y,0.,1.)))*step(-.9,q.y)*step(q.y,1.);
		float wing=step(abs(q.x),.95)*step(abs(q.y+.45),.18);
		float glow=step(abs(q.x),.25)*step(abs(q.y+1.15),.25);
		float shp=max(body,wing);
		float bg=step(.992,h2(c+floor(TIME*3.)))*step(fpz,.2);
		alb=vec3(.005);rg=.5;
		em=d*(pcol*shp*1.6+vec3(1.,.7,.3)*glow*(1.2+boost*2.)+vec3(.08)*bg+vec3(.02,.04,.05));""",
	25: """		// Wächter: LED-Haut voller kleiner Augen, die sich öffnen, wenn du kommst, und dir alle nachschauen
		float d=led(vec2(s,z),.22,fp);
		vec2 c=floor(vec2(s,z)/vec2(1.5,3.));vec2 f=fract(vec2(s,z)/vec2(1.5,3.))-.5;
		float has=step(.45,h2(c));
		float dz=(c.y*3.+1.5)-pz;
		float open=smoothstep(30.,8.,dz)*smoothstep(-25.,-5.,dz);   // öffnen sich vor dir, schließen sich hinter dir
		float blink=step(.97,fract(TIME*.4+h2(c+2.)));
		vec2 ef=f*vec2(1.5,3.)/vec2(.65,.38*max(.05,open*(1.-blink)));
		float lidm=step(length(ef),1.);
		vec2 look=vec2(plat*.25,clamp(-dz*.02,-.5,.5));
		float pup=1.-smoothstep(.13,.19,length(f*vec2(1.5,3.)-look*vec2(.65,.38)));
		vec3 col=mix(vec3(.15,1.,.45),vec3(1.,.12,.08),mood);
		alb=vec3(.006);rg=.5;
		em=d*(col*.06+has*lidm*(vec3(.85)*(1.-pup)+col*pup*2.4)*open);
		em*=1.+kill*2.;""",
	26: """		// Stadion: die LED-Wand ist das Publikum – eine La-Ola-Welle läuft mit dir, deine Platzierung steht groß
		// an den Wänden, bei Abschüssen und im Boost tobt die Menge (Lichtgewitter)
		float d=led(vec2(s,z),.2,fp);
		vec2 c=floor(vec2(s,z)/.2);
		float wave=exp(-pow((z-pz-6.)/7.,2.));
		float crowd=mix(step(.6,h2(c))*(.15+.35*h2(c+floor(TIME*2.))),.13,smoothstep(.07,.2,fpz));
		float storm=step(.9-.4*max(kill,boost),h2(c+floor(TIME*12.)))*max(kill,boost*.7);
		vec3 cc=mix(vec3(1.,.75,.2),vec3(1.,1.,1.),h2(c+5.));
		float pl=0.;
		float dz=fract((z+18.)/50.)*50.;
		vec2 dp=vec2(dz-5.,s-2.);
		int pv=int(clamp(place,1.,99.));
		if(dp.x>0.&&dp.x<6.&&dp.y>0.&&dp.y<3.5){pl=seg7(pv>9?pv/10:pv,vec2(dp.x/3.,dp.y/3.5)*vec2(1.,1.));}
		if(pv>9&&dp.x>3.2&&dp.x<6.2&&dp.y>0.&&dp.y<3.5){pl=max(pl,seg7(pv-(pv/10)*10,vec2((dp.x-3.2)/3.,dp.y/3.5)));}
		alb=vec3(.006);rg=.5;
		em=d*(cc*crowd*(.4+2.2*wave)+vec3(1.)*storm*2.+mix(vec3(.2,1.,.5),vec3(1.,.3,.2),clamp((place-1.)/5.,0.,1.))*pl*2.5);""",
	27: """		// Neuronen: dunkles Netz aus Leitungen, über das Impulse auf dich zufeuern – je enger das Rennen, desto mehr
		float d=led(vec2(s,z),.2,fp);
		vec2 g=vec2(s*1.3,z*.25);
		float n1=abs(sin(g.x+sin(g.y*1.7)*1.4+h2(floor(g/4.))*6.));
		float n2=abs(sin(g.x*.7-g.y*1.3+sin(g.x*.5)*2.));
		float line=max(1.-smoothstep(.0,.12,n1),1.-smoothstep(.0,.1,n2));
		float rate=1.+mood*3.+boost*2.;
		float fire=exp(-pow(fract((z-pz)*.02+TIME*.35*rate+h2(floor(g/3.)))*8.-4.,2.));
		alb=vec3(.006);rg=.5;
		em=d*(vec3(.25,.15,.5)*line*.35+mix(vec3(.7,.4,1.),vec3(1.,.9,1.),fire)*line*fire*2.5)+vec3(1.,.2,.3)*d*kill*.8;""",
	28: """		// Verfolger: die Wand zeigt das Rennen um dich – hinter dir glüht sie rot, je dichter einer dran ist,
		// vor dir grün, je mehr Luft du nach vorn hast; dazwischen läuft ein Lichtband mit dir
		float d=led(vec2(s,z),.22,fp);
		float dz=z-pz;
		float back=smoothstep(2.,-30.,dz)*step(dz,2.)*chase;
		float fwd=smoothstep(-2.,40.,dz)*step(-2.,dz)*smoothstep(80.,40.,dz)*(.25+.75*gapf);
		float scan=exp(-pow(fract((dz+TIME*30.)/12.)*12.-6.,2.)/1.5);
		float me=exp(-dz*dz/6.);
		alb=vec3(.006);rg=.5;
		em=d*(vec3(1.,.12,.08)*back*(1.2+.8*sin(TIME*10.*chase))+vec3(.2,1.,.45)*fwd*(.3+scan)+vec3(.5,.8,1.)*me*.8+vec3(.03));""",
	29: """		// Himmel: nachtblauer Himmel (dunkel, damit Säulen und Gegner gut sichtbar bleiben), darin goldene Lichtstrahlen,
		// die längs der Röhre auf dich zuschießen, Heiligenschein-Ringe, die vorbeiziehen, und funkelnde Sterne
		vec3 sky=mix(vec3(.015,.03,.10),vec3(.06,.10,.28),smoothstep(.0,.9,v));
		float cl=fbm(vec2(s*.3,z*.05+TIME*.05));
		sky+=vec3(.10,.14,.30)*smoothstep(.45,.8,cl)*.6;
		// Strahlen: feste Bahnen rundherum (längs, also auch bei Tempo klar), Lichtpakete rasen darin entlang
		float lane=pow(max(0.,sin(s*1.25+sin(z*.015)*.6)),28.);
		float pk=fract((z+TIME*55.)/22.);
		float pulse=smoothstep(.0,.08,pk)*exp(-pk*4.);
		float rays=lane*(.12+1.6*pulse);
		// Heiligenschein-Ringe: kommen dir entgegen, glühen golden
		float rz=fract((z+TIME*18.)/28.);
		float ring=lp(z+TIME*18.,28.,.18,fpz)+.4*exp(-pow((rz-.5)*28./1.2,2.));
		float star=pow(h2(floor(vec2(s,z)*3.)),60.)*(.5+.5*sin(TIME*6.+h2(floor(vec2(s,z)*3.)+3.)*30.))*smoothstep(.4,.12,fpz);
		alb=sky*.5;rg=.5;
		em=sky+vec3(1.,.85,.45)*rays+vec3(1.,.8,.4)*ring*(.7+.3*sin(TIME*3.))+vec3(.9,.95,1.)*star*2.+vec3(1.,.9,.6)*boost*lane*.6;""",
	30: """		// Dämonisch: fast schwarz, glühende Risse wie Adern, die im Herzschlag pulsieren, rote Augen in der
		// Dunkelheit, die dich anstarren und blinzeln; Bild liegt fast still, damit man es erkennt
		float zz=z-pz*.9;
		float n=fbm(vec2(s*.5,zz*.12));
		float crack=1.-smoothstep(.0,.035,abs(n-.5));
		float puls=.55+.45*pow(abs(sin(TIME*2.6)),6.);
		vec2 ec=floor(vec2(s,zz)/vec2(2.2,7.));vec2 ef=(fract(vec2(s,zz)/vec2(2.2,7.))-.5)*vec2(2.2,7.);
		float eh=step(.7,h2(ec));
		float bl=step(.9,fract(TIME*.25+h2(ec+1.)));
		float eye=0.;
		for(int i=-1;i<2;i+=2){vec2 q=ef-vec2(float(i)*.35,0.);eye=max(eye,1.-smoothstep(.1,.16,length(q*vec2(1.,2.6+bl*20.))));}
		float smoke=fbm(vec2(s*.8,zz*.2-TIME*.4))*.12;
		alb=vec3(.02,.005,.005);rg=.9;
		em=vec3(1.,.12,.02)*crack*puls*1.8+vec3(1.,.05,.0)*eye*eh*3.+vec3(.25,.02,.02)*smoke+vec3(1.,.1,.05)*kill*.8;""",
	31: """		// Happy: kräftige, harmonische Regenbogenbänder, dazu große Punkte und Herzchen, alles fröhlich bunt;
		// liegt fast still, die Farben wandern sanft
		float zz=z-pz*.9;
		vec3 band=.55+.45*cos(6.2832*(s*.09+zz*.004+TIME*.05+vec3(0.,.33,.67)));
		vec2 c=floor(vec2(s,zz)/vec2(1.5,2.2));vec2 f=(fract(vec2(s,zz)/vec2(1.5,2.2))-.5);
		vec3 dc=.6+.4*cos(6.2832*(h2(c)+vec3(0.,.33,.67)));
		float hh=h2(c+3.);
		vec2 hp=f*vec2(1.5,2.2)*2.2;hp.y=-hp.y+.25;
		float heart=step(pow(hp.x*hp.x+hp.y*hp.y-.5,3.)-hp.x*hp.x*hp.y*hp.y*hp.y,0.);
		float dotm=1.-smoothstep(.28,.32+fps,length(f*vec2(1.5,2.2)));
		float shape=mix(hh>.75?heart:(hh>.4?dotm:0.),.12,smoothstep(.5,1.6,fpz));
		alb=band*.5;rg=.4;
		em=band*.55+dc*shape*1.1*(1.+.3*sin(TIME*3.+hh*6.));""",
	32: """		// Edel: schwarzer Samt, goldenes Rauten-Gitter (Art déco), in jeder Raute ein geschliffener Diamant.
		// Ein Glanzlicht wandert über das Gold, die Diamanten blitzen mit Sternfunkeln und Regenbogen-Feuer
		float zz=z-pz*.55;
		vec2 q=vec2(s,zz)/vec2(2.2,4.4);
		vec2 qr=vec2(q.x+q.y,q.x-q.y);                  // um 45° gedreht: Rauten
		vec2 c=floor(qr);vec2 f=fract(qr)-.5;
		float fq=fps/2.2+fpz/4.4;float kf=smoothstep(.2,.5,fq);
		float lat=mix(max(l1(.5-abs(f.x),.035,fq),l1(.5-abs(f.y),.035,fq)),min(.5,.14+1.6*fq),kf);
		float lat2=max(l1(abs(.5-abs(f.x))-.09,.012,fq),l1(abs(.5-abs(f.y))-.09,.012,fq))*(1.-kf);
		float dm=abs(f.x)+abs(f.y);
		float dia=(1.-smoothstep(.27,.29+fq,dm))*(1.-kf);
		float facet=dia*(.55+.45*sin(atan(f.y,f.x)*4.+TIME*1.5+h2(c)*6.));
		vec3 fire=.6+.4*cos(6.2832*(h2(c)+TIME*.15+atan(f.y,f.x)*.16+vec3(0.,.33,.67)));
		float tw=step(.82,h2(c+floor(TIME*2.5+h2(c+4.)*3.)))*(1.-kf);
		float sp=tw*(l1(f.x,.008,fq)*smoothstep(.45,.0,abs(f.y))+l1(f.y,.008,fq)*smoothstep(.45,.0,abs(f.x))+exp(-dm*dm*90.)*2.);
		float sweep=exp(-pow((fract((z-TIME*22.)/36.)-.5)*36./3.,2.));
		float gold=max(lat,lat2*.8);
		vec3 gc=vec3(1.,.74,.28);
		alb=mix(vec3(.008,.006,.01),gc,gold);mt=mix(.1,1.,gold);rg=mix(.7,.22,gold);
		em=gc*gold*(.35+1.2*sweep)+mix(vec3(.75,.85,1.),fire,.5)*facet*(.25+.5*sweep)+vec3(1.)*sp*2.2+vec3(.03,.02,.04);""",
	33: """		// Basalt: hinter den echten 3D-Säulen (eigene Körper) – dunkler Stein, in den Fugen glüht Lava
		float n=fbm(vec2(s*1.3,z*.5));
		float crack=mix(1.-smoothstep(.0,.05,abs(n-.5)),.2,smoothstep(.3,1.2,fpz));
		float puls=.6+.4*sin(TIME*1.7+z*.05);
		alb=vec3(.02,.018,.02);rg=.8;
		em=vec3(1.,.3,.04)*(crack*puls*.9+.12)+vec3(1.,.4,.1)*kill*.5;""",
	34: """		// Hypnose: „rotierende Schlangen“ (Kitaoka) – Ringe aus Elementen in der Helligkeitsfolge
		// Schwarz → Blau → Weiß → Gelb. Das Bild steht fast still, trotzdem scheinen die Ringe sich zu drehen,
		// abwechselnd links- und rechtsherum (das Auge erzeugt die Bewegung selbst)
		float zz=z-pz*.93;
		float rh=1.25;
		float row=floor(zz/rh);
		float fy=fract(zz/rh)-.5;
		float u=s/2.6+row*.37;
		float dir=mod(row,2.)<1.?1.:-1.;
		float el=u*4.;
		float idx=mod(floor(el),4.);
		if(dir<0.)idx=3.-idx;
		vec3 c0=vec3(0.);
		if(idx<.5)c0=vec3(.0,.0,.0);else if(idx<1.5)c0=vec3(.05,.15,.95);else if(idx<2.5)c0=vec3(1.);else c0=vec3(1.,.85,.05);
		// jedes Element ein abgerundeter Baustein, dazwischen grünliche Fuge
		float ex=abs(fract(el)-.5);
		float shp=1.-smoothstep(.40,.46,length(vec2(ex,fy*.9)));
		vec3 bgc=vec3(.05,.45,.15);
		vec3 col=mix(mix(bgc*.5,c0,shp),vec3(.32,.39,.33),smoothstep(.3,.9,fpz));
		alb=col*.4;rg=.6;
		em=col*(.85+.25*boost);""",
	35: """		// Spirale: leuchtende Schraubenbänder winden sich um dich und drehen sich – die Röhre scheint zu rotieren
		// und zieht dich hinein; bei Boost dreht sie schneller
		float rot=TIME*(2.2+3.*boost);
		float ph=s*1.1+z*.22-rot;
		float b1=.5+.5*sin(ph);
		float fb=fps*.55+fpz*.11;float kf=smoothstep(.12,.45,fb);   // fern: Mittelwert statt weißer Fleck
		float band=mix(smoothstep(.72,.97,b1),.27,kf);
		float edge=mix(l1(b1-.75,.04,fb),.1,kf);
		float ph2=s*1.1-z*.11+rot*.6;
		float b2=mix(smoothstep(.85,.98,.5+.5*sin(ph2*2.)),.2,kf);
		vec3 ca=vec3(1.,.15,.75);vec3 cb=vec3(.1,.9,1.);
		alb=vec3(.01);rg=.5;
		em=(ca*band*.6+vec3(1.,.7,.95)*edge*1.1+cb*b2*.55)*(1.-.35*kf);""",
	36: """		// Tiefe: reines Rot und Blau auf Schwarz – das Auge sieht sie auf verschiedenen Ebenen schweben
		// (Rot springt nach vorn, Blau liegt dahinter); große rote Ringe und blaue Punkte, die sanft pulsieren
		float zz=z-pz*.6;
		vec2 c=floor(vec2(s,zz)/vec2(1.6,2.4));vec2 f=(fract(vec2(s,zz)/vec2(1.6,2.4))-.5)*vec2(1.6,2.4);
		float chk=mod(c.x+c.y,2.);
		float r=length(f);float fr=max(fps,fpz*abs(f.y)/max(r,.05));   // Unschärfe wirkt längs der Röhre
		float pul=.5+.5*sin(TIME*2.+h2(c)*6.2832);
		float red=chk<1.?(l1(r-.52,.07,fr)+(1.-smoothstep(.16,.2+fr,r))*.9):0.;
		float blu=chk>=1.?(1.-smoothstep(.3+.08*pul,.34+.08*pul+fr,r)):0.;
		float bl2=l1(r-.62,.02,fr)*step(1.,chk);
		float kf=smoothstep(.6,1.9,fpz);red=mix(red,.16,kf);blu=mix(blu,.14,kf);bl2*=1.-kf;
		alb=vec3(0.);rg=.6;
		em=vec3(1.,.0,.0)*red*(.8+.4*pul)+vec3(.0,.12,1.)*(blu*.9+bl2*.6);""",
	37: """		// Rippen: hinter den 3D-Spanten dunkle Metallpaneele mit feinen Fugen, die Lichtwelle spiegelt sich mit
		float g=max(lp(z,1.5,.015,fpz),lp(s,1.,.015,fps));
		float wz=pz+mod(TIME*55.,110.);
		float wave=exp(-pow((z-wz)/5.,2.));
		// Michelin-Polster: zwischen den Spanten wölbt sich die Wand nach innen (Vertex), hier die Schattierung dazu
		float pb=mix(sin(3.14159*fract(z/3.)),.637,smoothstep(.8,2.2,fpz));
		alb=vec3(.03,.034,.04)*mix(.35,1.4,pb);mt=.7;rg=.35;
		em=vec3(.15,.85,1.)*(g*(.05+.6*wave)*pb+wave*.08*pb+.03*pow(pb,6.));""",
	38: """		// Laser: fast schwarze Röhre, feines Raster, rote Glut wo die Strahlen die Wand treffen würden (oben)
		float g=max(lp(z,2.,.012,fpz),lp(s,.9,.012,fps));
		float top=smoothstep(.55,.0,v);
		float pul=.5+.5*sin(TIME*3.+z*.3);
		alb=vec3(.012);rg=.3;mt=.5;
		em=vec3(1.,.1,.12)*(g*.18+top*.05*pul)+vec3(.1,1.,.3)*g*.04;""",
	39: """		// Monolith: hinter den Platten warmes Licht, das aus den Fugen dringt
		float pul=.7+.3*sin(TIME*1.3+z*.08);
		float low=smoothstep(.62,.8,v);
		alb=vec3(.02);rg=.6;
		em=vec3(1.,.55,.2)*(.28*pul*(1.-low)+.03);""",
	40: """		// Daumenkino (John): an der Wand hängt alle 4 m ein Einzelbild – durch die Fahrt laufen sie wie ein Film ab
		// (Läufer, springender Ball, Hampelmann). Nahe Bilder leuchten hell, ferne nur schwach; jedes Bild hängt zweimal
		float sp=4.;float fi=floor(z/sp);
		float fx=(fract(z/sp)-.5)*sp;
		float py=5.-s;
		vec2 p=vec2(fx/1.75,py/2.4);
		int an=int(mod(floor(z/240.),3.));
		float frm=mod(floor(fi/2.),12.);
		float inside=step(abs(p.x),1.)*step(abs(p.y),1.);
		float d=flick(p*1.05,an,frm);
		float ln0=1.-smoothstep(.03,.055,d);
		float glow=exp(-d*18.)*.35;
		float frame=max(l1((abs(p.x)-1.)*1.75,.03,fpz),l1((abs(p.y)-1.)*2.4,.03,fps))*step(abs(p.x),1.02)*step(abs(p.y),1.02);
		float near=.35+.65*exp(-abs(z-pz-6.)/14.);
		alb=vec3(.012);rg=.6;
		em=(vec3(.3,.9,1.)*(ln0+glow)*1.6*inside+vec3(.25,.35,.5)*frame*.6)*near+vec3(.02,.03,.05)*inside;
		em+=vec3(.2,.5,.8)*lp(z,4.,.015,fpz)*.25*(1.-inside);""",
	41: """		// Noir (John): ganz schwarz, nur große weiße Lichtpunkte in weiten Abständen – auch bei Höchsttempo bleiben es
		// Punkte, die vorbeihuschen, keine Striche. Gerade weil so wenig da ist, spürt man die Geschwindigkeit
		float sp=14.;
		float bz=(fract(z/sp)-.5)*sp;
		float row=floor(z/sp);
		float so=mod(row,2.)*1.125;   // jede zweite Reihe um eine halbe Teilung versetzt
		float bs=(fract((s+so)/2.25)-.5)*2.25;
		float d=length(vec2(bz*.9,bs));
		float dot0=l1(d,.36,max(fps,fpz*.9*abs(bz*.9)/max(d,.05)));
		float halo=exp(-d*3.)*.18;
		dot0*=min(1.,.7/max(fpz,.01));   // fern bleiben es Punkte – sonst lief das Tunnelende zu einem weißen Fleck zusammen
		alb=vec3(.004);rg=.3;mt=.2;
		em=vec3(1.)*(dot0*(1.8+boost*1.4)+halo);""",
}
