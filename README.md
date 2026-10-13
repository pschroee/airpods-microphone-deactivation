# airpods-mic-guard

Die Mikrofone meiner AirPods Pro sind defekt. AirPods lassen sich aber nicht als „nur Kopfhörer“
konfigurieren – iPhone und Mac wählen sie beim Verbinden automatisch auch als Mikrofon.
Dann hört mich bei Anrufen niemand.

Dieses Projekt sorgt dafür, dass der Ton weiter über die AirPods läuft, als Mikrofon aber
ein anderes Gerät genutzt wird.

## Recherche-Ergebnis

- **An den AirPods selbst** lässt sich das Mikrofon nicht abschalten. Es gibt nur
  „Mikrofon: Automatisch / Immer links / Immer rechts“. Das hilft nur, wenn eine Seite noch
  funktioniert – bei mir sind beide defekt.
- **Custom-Firmware / Exploits:** Gibt es nicht. Die Firmware ist von Apple signiert.
- **iPhone (ab iOS 26):** Einstellungen → Töne & Haptik → Eingang → iPhone-Mikrofon.
  Funktioniert, auch bei Anrufen.
- **macOS:** Keine native Einstellung. macOS schaltet beim Verbinden immer auf das
  AirPods-Mikrofon um. Deshalb dieser Dienst.

## iPhone-Lösung (ohne Dienst)

Ab iOS 26 lässt sich der Eingang unabhängig vom Ausgabegerät wählen:

1. **Einstellungen → Töne & Haptik → Eingang**
2. **iPhone-Mikrofon** auswählen

Danach bleibt der Ton auf den AirPods, gesprochen wird über das iPhone-Mikrofon – auch bei
Anrufen. Getestet und funktioniert; die AirPods müssen nicht mehr ins Case gelegt werden.

Falls es doch einmal nicht greift: Während des Anrufs Kontrollzentrum öffnen →
Anrufsteuerung → **Eingang** → iPhone-Mikrofon.

## Mac-Lösung: Was der Dienst macht

`airpods-mic-guard` überwacht über CoreAudio das Standard-Eingabegerät. Sobald ein
Bluetooth-Gerät mit „AirPods“ im Namen zum Eingang wird, schaltet es zurück auf

1. das **zuletzt genutzte** andere Mikrofon (falls noch vorhanden), sonst
2. das **eingebaute MacBook-Mikrofon**.

Der Ton bleibt auf den AirPods. Ein anderes Namensfragment kann über die Umgebungsvariable
`BLOCKED_NAME` gesetzt werden.

Hinweis: Virtuelle Geräte wie „Microsoft Teams Audio“ können von macOS nicht als
Standard-Eingang gesetzt werden und werden daher nie als Rückfallziel gemerkt.

## Dateien

| Datei | Zweck |
|---|---|
| `airpods-mic-guard.swift` | Quellcode |
| `airpods-mic-guard` | kompiliertes Programm (wird vom Dienst gestartet) |
| `~/Library/LaunchAgents/com.philipp.airpods-mic-guard.plist` | LaunchAgent, startet das Programm beim Login und hält es am Laufen |
| `/tmp/airpods-mic-guard.log` | Log jeder Umschaltung |

## Bauen

```sh
swiftc -O airpods-mic-guard.swift -o airpods-mic-guard
```

Nach einer Code-Änderung den Dienst neu starten:

```sh
launchctl kickstart -k gui/$(id -u)/com.philipp.airpods-mic-guard
```

## Dienst installieren

```sh
cat > ~/Library/LaunchAgents/com.philipp.airpods-mic-guard.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.philipp.airpods-mic-guard</string>
  <key>ProgramArguments</key><array><string>$PWD/airpods-mic-guard</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>/tmp/airpods-mic-guard.log</string>
  <key>StandardErrorPath</key><string>/tmp/airpods-mic-guard.log</string>
</dict></plist>
EOF
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.philipp.airpods-mic-guard.plist
```

## Status prüfen

```sh
launchctl list | grep airpods-mic-guard   # läuft der Dienst? (PID in Spalte 1)
tail -f /tmp/airpods-mic-guard.log        # Umschaltungen live mitlesen
```

## Dienst vorübergehend stoppen / wieder starten

```sh
launchctl bootout gui/$(id -u)/com.philipp.airpods-mic-guard
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.philipp.airpods-mic-guard.plist
```

## Komplett entfernen

```sh
launchctl bootout gui/$(id -u)/com.philipp.airpods-mic-guard
rm ~/Library/LaunchAgents/com.philipp.airpods-mic-guard.plist
```

## Alternativen (Drittanbieter)

- [AirPods Sound Quality Fixer](https://github.com/david-ns/airpodssoundqualityfixer) – erzwingt das eingebaute Mikrofon
- SoundAnchor / AudioWrangler – Prioritätslisten für Ein- und Ausgabegeräte
- Hammerspoon + `SwitchAudioSource`
