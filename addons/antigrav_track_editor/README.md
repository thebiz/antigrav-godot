# AntiGrav Streckeneditor (Godot 4.7)

Mit diesem Plugin baust du Strecken für AntiGrav 3D am PC direkt im Godot-Editor und fährst sie sofort.
Es funktioniert wie das Zeichenstift-Werkzeug in Illustrator, nur in 3D.

## Ordnerstruktur

```
res://
├─ addons/antigrav_track_editor/
│  ├─ plugin.cfg              Steckbrief des Plugins (Name, Skript)
│  ├─ plugin.gd               Editor-Plugin: Dock, Auswahl, Undo/Redo, Testfahrt
│  ├─ dock.gd                 Dock-Panel (Oberfläche wird im Code gebaut)
│  ├─ track_data.gd           AGTrackData – die Streckendatei (.tres)
│  ├─ track_object.gd         AGTrackObject – Boost-Streifen / Hindernis
│  ├─ ag_track.gd             AGTrack – baut Fahrbahn, Kollision, Objekte (Editor + Spiel)
│  ├─ glider.gd               AGGlider – schwebender Testgleiter
│  ├─ shaders/                Fahrbahn, Ziellinie, Boost, Hindernis
│  └─ testdrive/              Testfahrt-Szene (test_drive.tscn + .gd)
└─ tracks/                    deine Strecken (.tres), Beispiel: beispiel_rundkurs.tres
```

Nur `plugin.gd` und `dock.gd` sind reiner Editor-Code. Sie sind im Android-Export ausgeschlossen.
Alles andere läuft auch im Spiel.

## Aktivieren

1. Projekt in Godot 4.7 öffnen.
2. Menü **Projekt → Projekteinstellungen → Plugins** öffnen.
3. Bei **AntiGrav Streckeneditor** den Haken bei **Aktiviert** setzen. In diesem Repo ist er schon gesetzt.

Danach erscheint rechts das Dock **AntiGrav Strecke**.

## So baust du eine Strecke

1. Öffne eine 3D-Szene, z. B. eine leere, und klicke im Dock auf **Neu**. Ist keine Szene offen, legt das Plugin `res://tracks/streckenbau.tscn` an.
   Es entsteht ein `AGTrack`-Knoten mit dem Beispiel-Rundkurs.
2. **Punkte im Viewport bearbeiten** wählt den `Path`-Knoten der Strecke aus.
   Oben im 3D-Viewport erscheinen dann die Kurven-Werkzeuge von Godot:
   - Punkte ziehen
   - Punkt hinzufügen (Klick)
   - Punkt löschen
   - Bézier-Anfasser ziehen; mit Shift ziehst du beide Seiten gemeinsam
3. Der zuletzt bewegte Punkt wird im Dock automatisch ausgewählt und im Viewport orange markiert (P3 …).
   Mit ◀ ▶ blätterst du durch die Punkte.
4. Pro Punkt stellst du **Höhe (Y)**, **Querneigung** und **Fahrbahnbreite** ein.
   Zwischen den Punkten wird weich interpoliert.
   - Querneigung **plus** = rechte Seite tiefer (für Rechtskurven).
   - Querneigung **minus** = linke Seite tiefer (für Linkskurven).
   - **Neigung automatisch** schlägt die Neigung aller Punkte aus der Kurvenstärke vor.
5. **Anfasser glätten** richtet die Bézier-Anfasser weich aus (Catmull-Rom). Das ist nach dem groben Setzen praktisch.
6. **Strecke schließen** verbindet Ende und Anfang zu einem Rundkurs.
7. **Raster:** „Positionen einrasten“ rastet verschobene Punkte und die Werte im Dock ein. „Winkel einrasten“ macht dasselbe für die Neigung.

Fahrbahn-Mesh und Objekte aktualisieren sich live.
Alles aus dem Dock lässt sich mit **Strg+Z / Strg+Y** rückgängig machen.

## Objekte (Boost-Streifen, Hindernisse)

- **+ Boost** / **+ Hindernis** legt ein Objekt an. Es landet beim ausgewählten Punkt oder 25 m hinter dem ausgewählten Objekt.
- Jedes Objekt platzierst du über zwei Werte:
  - **Position entlang**: in Metern ab Punkt 0 oder in Prozent der Runde.
  - **Seitlich**: −1 = ganz links, 0 = Mitte, 1 = ganz rechts.
- Objekte folgen automatisch Höhe, Neigung und Breite und wandern mit, wenn du die Strecke änderst.
- Ein Doppelklick in der Liste oder **Inspector** öffnet das Objekt im Inspector.

## Testfahrt

**▶ Testfahrt** startet die Strecke sofort. Speichern ist nicht nötig, und die offene Szene bleibt, wie sie ist.

- **Ab ausgewähltem Punkt starten**: Du beginnst direkt an der markierten Kurve.
- **Gleiter**: Wähle eines der Schiffe aus `res://ships` aus.
- **Steuerung**:
  - W/S oder ↑/↓: Gas und Bremse
  - A/D oder ←/→: lenken
  - Q/E oder Shift: Luftbremse
  - R: zurück auf die Strecke
  - **Esc: zurück in den Editor**
  - Gamepad: linker Stick, RT/LT, LB/RB
- Rundenzeiten werden an der Start-/Ziellinie gemessen (Schachbrett bei Punkt 0).

## Speichern und Laden

- **Speichern unter…** legt eine eigene Streckendatei an, z. B. `res://tracks/mondring.tres`.
  Sie enthält alle Punkte, Anfasser, Neigungen, Breiten und Objekte.
- **Speichern** schreibt in die zuletzt gewählte Datei.
- **Laden…** setzt eine Streckendatei in den ausgewählten `AGTrack`.
- Solange du nicht „Speichern unter…“ wählst, steckt die Strecke in der Szene und wird mit ihr gespeichert.

## Strecke im Spiel laden

```gdscript
# irgendwo im Spiel, z. B. beim Rennstart
var track := AGTrack.new()
track.data = load("res://tracks/mondring.tres")
add_child(track)        # baut Fahrbahn, Kollision, Ziellinie, Boost-Streifen, Hindernisse sofort

var glider := AGGlider.new()
glider.model_scene = load("res://ships/r37.glb")
add_child(glider)
glider.place(track.global_frame_at(0.0))   # an die Startlinie setzen
```

Nützliche Abfragen für Rennlogik, KI und Kamera:

| Aufruf | Ergebnis |
|---|---|
| `track.get_length()` | Rundenlänge in Metern |
| `track.frame_at(m)` | Rahmen an Meter m (lokal): `origin` = Fahrbahnmitte, `basis.x` = rechts, `basis.y` = oben (inkl. Neigung), `-basis.z` = Fahrtrichtung |
| `track.global_frame_at(m)` | dasselbe in Weltkoordinaten |
| `track.width_at(m)` | Fahrbahnbreite an Meter m |
| `track.point_on_track(m, seitlich, höhe)` | Punkt auf der Fahrbahn (seitlich −1 … 1) |
| `track.closest_offset(track.to_local(pos))` | wo auf der Strecke eine Position liegt (für Platzierung und Runden) |

Boost-Streifen rufen bei jedem Körper, der hineinfährt, `apply_boost(sekunden)` auf, falls er diese Funktion hat.
Hindernisse und Fahrbahn sind normale `StaticBody3D` auf Physik-Ebene 1.
Über den Banden steht zusätzlich eine unsichtbare Wand (`fence_height`, Standard 4 m).

**Hinweis zur bestehenden Rennlogik:** Die aktuellen Strecken in `main.gd` rechnen mit eigenen Streckenformeln (`track.gd`, `T.frame(z)`).
`AGTrack.frame_at()` liefert dieselbe Art Rahmen: Mitte, rechts, oben, vorwärts.
So lässt sich die Renn-KI später auf Editor-Strecken umstellen, ohne die Physik neu zu schreiben.
