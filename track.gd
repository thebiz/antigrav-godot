# Strecke „Neon Night“ – dieselbe Mathematik wie in der HTML-Version (eine Runde = 700 Einheiten entlang z).
# Achsen: y oben, z vorwärts. „lat“ ist der seitliche Abstand zur Mitte, positiv = rechts auf dem Bildschirm.
extends RefCounted

static var LAP := 700.0   # Rundenlänge (eigene Strecke: so lang wie gebaut)
static var PN := 20       # Feld-Plätze je Runde (alle 35)
const ZST := 20.0
static var LAPS := 5   # eigene Strecke: so viele Runden, dass das Rennen etwa so lang dauert wie sonst
const TW := 2.4  # halbe Fahrbahnbreite
const W := 0.0089759790  # 2π / 700
# Neon Night wie im alten Spiel: wenige lange, runde Kurven, sanfte Hügel
const SEG := [[80.0, 120.0, 18.0], [240.0, 140.0, -26.0], [420.0, 110.0, 14.0], [560.0, 110.0, -6.0]]
const HILL := [[2.4, 2.0, 0.0], [0.8, 5.0, 1.0]]
const RINGS := [90, 96, 102, 108, 114, 290, 296, 302, 308, 314, 440, 446, 452, 458, 464, 625, 631, 637, 643, 649]
const TUN := [[160.0, 245.0], [510.0, 595.0]]
# Röhre (nur Extreme): die Fahrbahn wölbt sich zu einer geschlossenen Röhre – man kann rundherum fahren, auch an der Decke.
# An beiden Enden öffnet sie sich über PT Einheiten zur Halbröhre und flachen Bahn; wer oben fährt, wird sanft heruntergetragen.
const PIPE := [165.0, 395.0]
const PR := 2.7      # Radius der Röhre
const PT := 28.0     # Länge der Übergänge
# Wasser-Abschnitt (nur Extreme): die Fahrbahn endet, man gleitet über einen See
static var WAT := [436.0, 500.0]   # eigene Strecke: wird mit dem Wasserabschnitt aus dem Baukasten belegt
static var CWAT: Array = []   # eigene Strecke: Wasserabschnitt [von, bis] (leer = keiner)
# Dschungel: turbotauglich – weite, fließende Kurven (Summe weniger Sinuswellen, keine hektischen Wechsel),
# langer sanfter Anstieg (120–400), steile lange Abfahrt (440–520) und direkt danach die lange Steilkurve (500–690)
static var J := false
static var X := false   # Extreme-Strecke: Neon Night mit Korkenzieher-Röhre und Wasser-Abschnitt
static var S := false   # Lenk-Teststrecke: ganz gerade und flach
const SEG_J := []
const CRV_J := [[1.0, 22.0, -3.9225], [2.0, 10.0, -9.4158], [3.0, 4.5, -14.9091], [4.0, 2.0, -20.4024]]   # [Welle, Weite, Phase] – große Kurve um z 632
const DROP := [[80.0, 250.0, 38.0], [420.0, 160.0, -38.0]]   # Anstieg, dann die lange steile Abfahrt
const TUN_J := [[605.0, 655.0]]   # Erdtunnel mitten in der Steilkurve
# Mond (John): ruhige, lange Kurven wie in der Stadt (gleiche Krümmung), zwei ausgebaute Tunnel durch Felsrücken,
# Sprung über eine Spalte direkt nach Tunnel 1, eine lange gläserne Röhre mit langgezogener Kurve über einem Krater
# und eine Gabelung: links breit und sicher, rechts schmal mit Boost-Feldern und bremsendem Mondstaub am Rand.
static var M := false
# Eigene Strecke aus dem Baukasten: Rahmen-Tabelle statt Formeln (eine Runde = 700, alle 0,5 ein Eintrag)
static var C := false
static var TUBE := false
static var TUBE_ALL := false   # ganze Strecke als geschlossene Röhre (vorerst aus – John fährt seine Strecken so, wie er sie baut)   # tubeOut: die ganze eigene Strecke ist eine geschlossene Röhre (keine Außenwelt)
static var CC := PackedVector3Array()   # Mitte
static var CF := PackedVector3Array()   # vorwärts
static var CR := PackedVector3Array()   # rechts (wie frame().rr)
static var CU := PackedVector3Array()   # oben
static var CK := PackedFloat32Array()   # Krümmung (+ = nach links, wie d2px)
static var CB := PackedFloat32Array()   # Neigung
static var CW := PackedFloat32Array()   # Breite (1 = normal)
static var CTUN: Array = []
static var TUN_OVR := -1   # tubeOut-Tunneltest aus dem Pausenmenü: alle Tunnel der eigenen Strecke in diesem Stil (-1 = wie gebaut)
const CS := 0.5
const KCAP := 0.08
# Neu verlegt (John: „zu langweilig“): große Steilkurve um die Antenne, Beschleunigungstunnel, Sturz über die
# Kraterkante mit langem Flug, Glasröhre mit Kurve am Kraterboden, Aufstieg, schnurgerade Gabelung
const SEG_M := [[72.0, 125.0, -24.0], [207.0, 80.0, 8.0], [392.0, 78.0, 16.0]]
const HILL_M := [[1.2, 2.0, 0.0], [0.5, 5.0, 1.0]]
const DROP_M := [[172.0, 30.0, -3.0], [262.0, 26.0, 3.0], [300.0, 34.0, -13.0], [418.0, 50.0, 13.0]]   # Ausfahrt aus dem Krater früher: danach flach, man sieht die Gabelung
const TUN_M := [[205.0, 290.0]]
const PIPE_M := [390.0, 472.0]
const GAP_M := -999.0   # keine Spalte mehr – dafür der Kratersturz
const RINGS_M := []
const BANK_M := [70.0, 202.0]   # große Steilkurve
const ACC_M := [214.0, 283.0]   # Beschleunigungstunnel
const PL0 := 300.0              # Kraterkante: hier hebt man ab
const PL1 := 405.0              # spätestens hier ist man wieder unten (vor der geschlossenen Röhre)
const CRATER := [370.0, 72.0, 13.0]   # großer Krater: Mitte, Radius, Tiefe
# Gabelung (lang, beide Wege gleich schnell): links oben über die Mondoberfläche mit Blick auf die Erde,
# rechts durch eine beleuchtete Station unter dem Fels. Fahrbahn wird breiter (F0…F1, Übergang FT),
# in der Mitte wächst ein Felsrücken (D0…D1, Übergang DT).
const FORK := false   # John: Gabelung macht keinen Spaß – abgeschaltet (Code bleibt, falls sie zurückkommt)
const F0 := 548.0   # davor eine lange Gerade: man sieht früh, wohin es geht
const F1 := 702.0
const FT := 18.0
const D0 := 560.0
const D1 := 690.0
const DT := 16.0
const FXL := 3.3    # so viel breiter wird es links
const FXR := 3.3    # und rechts
const DVW := 2.0    # halbe Breite des Felsrückens
const ST0 := 584.0
const JR := [316.0, 0.7, 1.7]   # Sprungring über dem Krater: z, seitlich, Radius  # Station (rechter Weg): von hier …
const ST1 := 662.0  # … bis hier überdacht


static func fk(z: float) -> float:
	if not M or S or not FORK:
		return 0.0
	var l := lz(z)
	if l <= F0 or l >= F1:
		return 0.0
	return s5((l - F0) / FT) * s5((F1 - l) / FT)


static func dvk(z: float) -> float:
	if not M or S or not FORK:
		return 0.0
	var l := lz(z)
	if l <= D0 or l >= D1:
		return 0.0
	return s5((l - D0) / DT) * s5((D1 - l) / DT)


static func in_acc(z: float) -> bool:
	if not M or S:
		return false
	var l := lz(z)
	return l > ACC_M[0] and l < ACC_M[1]


static func in_fork(zl: float, m: float = 0.0) -> bool:
	return M and not S and FORK and zl >= F0 - m and zl <= F1 + m


static func edge_l(z: float) -> float:
	if C:
		return -TW * cwidth(z)
	return -(TW + FXL * fk(z))


static func edge_r(z: float) -> float:
	if C:
		return TW * cwidth(z)
	return TW + FXR * fk(z)


static func dv(z: float) -> float:
	return DVW * dvk(z)


static func lane_l(z: float) -> float:
	return (edge_l(z) - dv(z)) * 0.5


static func lane_r(z: float) -> float:
	return (edge_r(z) + dv(z)) * 0.5


static func rings() -> Array:
	if C:
		return []
	return RINGS_M if M else RINGS


static func pipe_r() -> Array:
	if C:
		return [20.0, 20.0 + LAP] if TUBE_ALL else [0.0, 0.0]
	return PIPE_M if M else PIPE


static func has_pipe() -> bool:
	if C:
		return TUBE_ALL
	return not C and X and not J and not S and not M   # Mond: keine geschlossene Röhre mehr – nach dem Krater Ruhe zum Durchatmen


static func tuns() -> Array:
	if C:
		return [] if TUBE_ALL else CTUN
	if S:
		return []
	if M:
		return TUN_M
	if X and not J:
		return [TUN[1]]   # Extreme: die Röhre ersetzt den ersten Tunnel
	return TUN_J if J else TUN


static func seg() -> Array:
	return SEG_M if M else (SEG_J if J else SEG)


static func lz(z: float) -> float:
	return fposmod(z - 20.0, LAP) + 20.0


static func s5(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)


static func s1(u: float) -> float:
	if u < 0.0 or u > 1.0:
		return 0.0
	return 30.0 * u * u * (u - 1.0) * (u - 1.0)


static func s2(u: float) -> float:
	if u < 0.0 or u > 1.0:
		return 0.0
	return 60.0 * u * (u - 1.0) * (2.0 * u - 1.0)


static func px(z: float) -> float:
	if C:
		return cframe(z).c.x
	if S:
		return 0.0
	var l := lz(z)
	var r := 0.0
	if J:
		for c in CRV_J:
			r += c[1] * sin(c[0] * W * (l - 20.0) + c[2])
	for s in seg():
		r += s[2] * s5((l - s[0]) / s[1])
	return r


static func dpx(z: float) -> float:
	if C:
		return 0.0
	if S:
		return 0.0
	var l := lz(z)
	var r := 0.0
	if J:
		for c in CRV_J:
			r += c[1] * c[0] * W * cos(c[0] * W * (l - 20.0) + c[2])
	for s in seg():
		r += s[2] / s[1] * s1((l - s[0]) / s[1])
	return r


static func d2px(z: float) -> float:
	if C:
		return _cv(CK, z)
	if S:
		return 0.0
	var l := lz(z)
	var r := 0.0
	if J:
		for c in CRV_J:
			r -= c[1] * c[0] * c[0] * W * W * sin(c[0] * W * (l - 20.0) + c[2])
	for s in seg():
		r += s[2] / (s[1] * s[1]) * s2((l - s[0]) / s[1])
	return r


static func py(z: float) -> float:
	if C:
		return cframe(z).c.y
	if S:
		return 0.0
	var l := z - 20.0
	var r := 0.0
	for h in (HILL_M if M else HILL):
		r += h[0] * sin(l * h[1] * W + h[2])
	if M:
		var lm := lz(z)
		for d in DROP_M:
			r += d[2] * s5((lm - d[0]) / d[1])
	if J:
		var lj := lz(z)
		for d in DROP:
			r += d[2] * s5((lj - d[0]) / d[1])
	return r


static func dpy(z: float) -> float:
	if C:
		return 0.0
	if S:
		return 0.0
	var l := z - 20.0
	var r := 0.0
	for h in (HILL_M if M else HILL):
		r += h[0] * h[1] * W * cos(l * h[1] * W + h[2])
	if M:
		var lm := lz(z)
		for d in DROP_M:
			r += d[2] / d[1] * s1((lm - d[0]) / d[1])
	if J:
		var lj := lz(z)
		for d in DROP:
			r += d[2] / d[1] * s1((lj - d[0]) / d[1])
	return r


# Sprungschanze vor der Lücke bei 410–417
static func rmp(z: float) -> float:
	if S or C:
		return 0.0
	z = lz(z)
	if M:
		return 0.0
	var jn := ceilf((z - 60.0) / 350.0) * 350.0 + 60.0
	if jn < 300.0 or jn > 700.0:
		return 0.0
	var u := clampf((z - (jn - 10.0)) / 10.0, 0.0, 1.0)
	return 0.45 * u * u


static func gap(z: float) -> bool:
	if S or C:
		return false
	z = lz(z)
	if M:
		return false
	var j := floorf((z - 60.0) / 350.0) * 350.0 + 60.0
	if j < 300.0:
		return false
	return z > j and z < j + 7.0


static func in_tun(zl: float, m: float = 0.0) -> bool:
	for t in tuns():
		if zl >= t[0] - m and zl <= t[1] + m:
			return true
	return false


# Steilkurve: die Außenseite hebt sich
static func bank(z: float) -> float:
	if C:
		return _cv(CB, z)
	if J:
		# Dschungel: normale Kurven mäßig geneigt, die große Kurve bis etwa 60° – man hängt an der Wand
		var d := d2px(z)
		var b := d * 70.0 + signf(d) * 0.65 * clampf((absf(d) - 0.006) / 0.0035, 0.0, 1.0)
		return clampf(b, -1.05, 1.05)
	if M:
		var l := lz(z)
		if l > BANK_M[0] and l < BANK_M[1]:
			# Mond: in der großen Kurve bis etwa 55° – man klebt an der Wand
			var d := d2px(z)
			var kb := s5((l - BANK_M[0]) / 12.0) * s5((BANK_M[1] - l) / 12.0)
			return clampf(d * 95.0, -0.95, 0.95) * kb + clampf(d * 45.0, -0.42, 0.42) * (1.0 - kb)
	return clampf(d2px(z) * 45.0, -0.42, 0.42) * (1.0 - pipe_k(z)) * (1.0 - fk(z))   # in der Röhre (und an der Gabelung) keine Steilkurve


# Wie weit die Fahrbahn zur Röhre gewölbt ist: 0 = flach, 1 = geschlossene Röhre
static func pipe_k(z: float) -> float:
	if not has_pipe():
		return 0.0
	if C:
		return 1.0   # tubeOut: überall geschlossen
	var l := lz(z)
	var P := pipe_r()
	if l <= P[0] or l >= P[1]:
		return 0.0
	return minf(s5(clampf((l - P[0]) / PT, 0.0, 1.0)), s5(clampf((P[1] - l) / PT, 0.0, 1.0)))


static func in_pipe(zl: float, m: float = 0.0) -> bool:
	var P := pipe_r()
	return has_pipe() and zl >= P[0] - m and zl <= P[1] + m


# geschlossen: rundherum fahrbar (seitlich läuft man über ±π·PR hinaus wieder herein)
static func pipe_full(z: float) -> bool:
	return pipe_k(z) > 0.999


# seitliche Grenze (statt der Bande): flach TW, in der Röhre bis zur Decke
static func lim(z: float) -> float:
	if C:
		return PI * PR if TUBE_ALL else TW * cwidth(z)
	if M and fk(z) > 0.0:
		return maxf(-edge_l(z), edge_r(z))
	var k := pipe_k(z)
	return TW + (PI * PR - TW) * k


# Rahmen an einer Stelle der Fahrbahn: c = Punkt auf der Oberfläche, uu = Oberflächen-Normale, rr = quer, fw = längs.
# Außerhalb der Röhre dasselbe wie frame(z) mit c + rr·lat.
static func sframe(z: float, lat: float) -> Dictionary:
	var f := frame(z)
	var k := pipe_k(z)
	if k < 0.0005:
		return {"c": f.c + f.rr * lat, "fw": f.fw, "rr": f.rr, "uu": f.uu}
	var rk := PR / k
	var a := lat / rk
	var n: Vector3 = f.rr * sin(a) - f.uu * cos(a)
	return {"c": f.c + f.uu * rk + n * rk, "fw": f.fw, "rr": f.rr * cos(a) + f.uu * sin(a), "uu": -n}


# eigene Strecke: liegt die Stelle in einem Flachtunnel? (0…1, an den Portalen weich)
static func flat_k(zl: float) -> float:
	if not C:
		return 0.0
	var k := 0.0
	for t in CTUN:
		if t.size() > 2 and int(t[2]) == 1:
			k = maxf(k, clampf(minf(zl - float(t[0]) + 3.0, float(t[1]) - zl + 1.0) / 4.0, 0.0, 1.0))
	return k


static func in_water(zl: float, m: float = 0.0) -> bool:
	if C:
		return not TUBE_ALL and CWAT.size() >= 2 and zl >= float(CWAT[0]) - m and zl <= float(CWAT[1]) + m
	return X and not J and not S and not M and zl >= WAT[0] - m and zl <= WAT[1] + m


# Abschnitte von a bis b ohne den Wasser-Abschnitt (für Fahrbahn, Bande und alles, was über dem See fehlt)
static func dry(a: float, b: float) -> Array:
	if C and TUBE_ALL:
		return []   # ganze Strecke als Röhre: keine Bande
	if C and CWAT.size() < 2:
		return [[a, b]]
	if not C and not has_pipe():
		return [[a, b]]
	var r = [[a, b]]
	for cut in ([CWAT] if C else ([PIPE_M] if M else [WAT, PIPE])):
		var r2 = []
		for q in r:
			if q[1] <= cut[0] or q[0] >= cut[1]:
				r2.append(q)
				continue
			if q[0] < cut[0]:
				r2.append([q[0], cut[0]])
			if q[1] > cut[1]:
				r2.append([cut[1], q[1]])
		r = r2
	return r


# Krümmung für die Fahrphysik (Kurve läuft dem Gleiter davon, wenn man nicht lenkt)
static func kap(z: float) -> float:
	if C:
		# eigene Strecke: Kurven ziehen wie auf den festen Strecken (man muss selbst lenken); nur ganz extreme Haarnadeln
		# werden sanft gedeckelt, damit man mit vollem Lenkeinschlag noch dagegen ankommt
		var kr := _cv(CK, z)
		return signf(kr) * KCAP * tanh(absf(kr) / KCAP)
	var d := dpx(z)
	return d2px(z) / pow(1.0 + d * d, 1.5)


# Rahmen an der Stelle z: Mitte, vorwärts, rechts, oben (mit Steilkurve)
static func frame(z: float) -> Dictionary:
	if C:
		return cframe(z)
	var c := Vector3(px(z), py(z) + rmp(z), z)
	var fw := Vector3(dpx(z), dpy(z), 1.0).normalized()
	var r0 := fw.cross(Vector3.UP).normalized()
	var u0 := r0.cross(fw)
	var b := bank(z)
	var rr := r0 * cos(b) + u0 * sin(b)
	var uu := u0 * cos(b) - r0 * sin(b)
	return {"c": c, "fw": fw, "rr": rr, "uu": uu}


static func world(z: float, lat: float, h: float) -> Vector3:
	var f := sframe(z, lat)
	return f.c + f.uu * h


# Boost-Feld k: liegt auf der Kurvenaußenseite
static func bpx(k: int) -> float:
	return signf(d2px(k * 35.0 + 6.0)) * 0.5 * TW / 1.6


# ---------------------------------------------------------------- Eigene Strecke (Baukasten)
static func _ci(z: float) -> Array:
	var u := (lz(z) - 20.0) / CS
	var n := CC.size()
	var i0 := clampi(int(floor(u)), 0, n - 1)
	var i1 := (i0 + 1) % n
	return [i0, i1, clampf(u - floor(u), 0.0, 1.0)]


static func cframe(z: float) -> Dictionary:
	var q := _ci(z)
	var a: int = q[0]
	var b: int = q[1]
	var t: float = q[2]
	var fw := CF[a].lerp(CF[b], t).normalized()
	var rr := CR[a].lerp(CR[b], t)
	rr = (rr - fw * rr.dot(fw)).normalized()
	return {"c": CC[a].lerp(CC[b], t), "fw": fw, "rr": rr, "uu": rr.cross(fw).normalized()}


static func _cv(arr: PackedFloat32Array, z: float) -> float:
	var q := _ci(z)
	return lerpf(arr[q[0]], arr[q[1]], q[2])


static func cwidth(z: float) -> float:
	return _cv(CW, z) if C and CW.size() > 0 else 1.0
