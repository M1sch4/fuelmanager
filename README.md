# fuelmanager

Fuel- und Tankstellen-Management fuer Qbox/QBCore mit NUI, Motorlogik und MySQL-Persistenz.

## Was das Script macht

- Fuegt Tankstellen (staatlich + privat) aus `config.lua` hinzu.
- Zeigt Tankstellen-Blips auf der Karte.
- Oeffnet per `E` an der Tankstelle ein Tank-NUI (Benzin/Diesel/Elektro).
- Tanken mit Zahlungsart:
  - `cash`
  - `bank`
- Speichert Tankstand pro Fahrzeug in DB (`vehicle_fuel`).
- Fuehrt Verbrauchssystem waehrend der Fahrt aus (abhaengig von Kraftstofftyp + Geschwindigkeit).
- Eigene Motorlogik:
  - Motor manuell per `Y` toggeln
  - Motor startet nicht automatisch beim Einsteigen
  - Schluesselpruefung ueber Vehiclemanager-Callbacks
- Fehler-/Sonderlogik:
  - falscher Kraftstoff -> Motorschaden/Abwuergen
  - Explosionschance bei laufendem Motor waehrend Tankvorgang (`Config.ExplodeChanceEngineOn`)
- Private Tankstellen:
  - Kauf per `/buystation <Name>`
  - Preise an eigener privater Tankstelle setzen per `/setprices`

## Voraussetzungen

- `qb-core`
- `oxmysql`
- `ox_lib`
- Vehicle-Key/Vehiclemanager-Resource (vom Script erwartet), u. a.:
  - `vehiclemanager:getVehicleIdByPlate`
  - `vehiclemanager:hasKey`

Empfohlene Reihenfolge in `server.cfg`:

```cfg
ensure oxmysql
ensure qb-core
ensure ox_lib
ensure vehiclemanager
ensure fuelmanager
```

## Datenbank / SQL

Fuehre aus:

- `sql.sql`

Enthaelt:
- `fuel_history` (Tankvorgaenge)
- `vehicle_fuel` (aktueller Tankstand pro Kennzeichen)
- `gas_stations` (Tankstellen + Besitzer + private Preise)

## Konfiguration

Datei: `config.lua`

Wichtige Werte:
- `Config.FuelPriceBenzin`
- `Config.FuelPriceDiesel`
- `Config.FuelPriceElektro`
- `Config.GasStations` (Koordinaten, Name, privat/staatlich)
- `Config.PumpDistance`
- `Config.SecondsPerLiter`
- `Config.ExplodeChanceEngineOn`
- `Config.FuelTypes` (Vehicle-Model -> benzin/diesel/elektro)

## Bedienung (Spieler)

- An Tankstelle laufen (in Pump-Distanz, zu Fuss).
- `E` druecken -> Tankmenu.
- Kraftstofftyp, Liter und Zahlungsart waehlen.
- Motor fuer normale Fahrzeuge beim Tanken ausschalten.
- Motor manuell per `Y` starten/stoppen (bei gueltigem Schluessel).

## Commands

- `/buystation <Tankstellenname>`
  - Kauft private Tankstelle, wenn frei und in Reichweite.
- `/setprices`
  - Oeffnet Preisdialog fuer eigene private Tankstelle in Reichweite.

## Wichtige Events (Auszug)

Client -> Server:
- `fuelmanager:getStationInfo`
- `fuelmanager:tryRefuel`
- `fuelmanager:toggleEngine`
- `fuelmanager:setFuel`
- `fuelmanager:buyStation`
- `fuelmanager:updatePrices`
- `fuelmanager:engineStatusSync`

Server -> Client:
- `fuelmanager:setStationInfo`
- `fuelmanager:refuelProgress`
- `fuelmanager:setEngine`
- `fuelmanager:setFuel`
- `fuelmanager:forceStall`
- `fuelmanager:setFuelPrice`

## Hinweise

- Das Script nutzt mehrere Debug-Ausgaben (`print`) im Client/Server.
- In `fxmanifest.lua` ist `html/index.html` als `ui_page` gesetzt.
  Im Ordner liegt auch `html/ui.html` (aktuell nicht als `ui_page` eingetragen).
- Bei privatem Tankstellenkauf/Preisupdate wird die Stationsliste fuer Spieler aktualisiert.
- Bei fehlender Vehiclemanager-Anbindung funktionieren Schluessel-/Motorchecks nicht korrekt.

