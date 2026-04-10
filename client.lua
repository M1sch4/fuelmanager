local ox_lib = exports.ox_lib
local QBCore = exports['qb-core']:GetCoreObject()
local engineStatus = {}
local shouldEngineRun = false
local stationInfo = {}
local currentStation = nil

-- Initialize station info when resource starts
CreateThread(function()
    Wait(1000) -- Wait for server to be ready
    TriggerServerEvent('fuelmanager:getStationInfo')
end)

-- Get station info from server
RegisterNetEvent('fuelmanager:setStationInfo', function(info)
    stationInfo = info
    print('Tankstellen-Informationen geladen:')
    for _, station in pairs(stationInfo) do
        print(('- %s (Privat: %s)'):format(station.name, station.is_private))
    end
end)

-- Hilfsfunktion: Überprüft, ob Spieler an einer Tankstelle steht
local function IsAtGasStation()
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    for _, station in pairs(stationInfo) do
        if #(vector3(station.x, station.y, station.z) - pos) < Config.PumpDistance then
            currentStation = station
            return true, vector3(station.x, station.y, station.z)
        end
    end
    currentStation = nil
    return false
end

-- Hilfsfunktion: Finde das nächste Fahrzeug in der Nähe
function GetClosestVehicleToPlayer(maxDistance)
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local vehicles = GetGamePool('CVehicle')
    local closestVeh = nil
    local closestDist = maxDistance or 4.0
    for i = 1, #vehicles do
        local veh = vehicles[i]
        local dist = #(GetEntityCoords(veh) - pos)
        if dist < closestDist then
            closestDist = dist
            closestVeh = veh
        end
    end
    return closestVeh, closestDist
end

-- Motorsteuerung: Y-Taste statt Chat-Befehl
CreateThread(function()
    while true do
        Wait(0)
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) == ped then
                if IsControlJustReleased(0, 246) then -- Y-Taste
                    local plate = GetVehicleNumberPlateText(veh)
                    QBCore.Functions.TriggerCallback('vehiclemanager:getVehicleIdByPlate', function(vehicle_id)
                        if not vehicle_id then
                            -- Kein Schlüssel, Motor bleibt aus
                            SetVehicleEngineOn(veh, false, true, true)
                            return
                        end
                        QBCore.Functions.TriggerCallback('vehiclemanager:hasKey', function(hasKey)
                            if hasKey then
                                local isEngineRunning = GetIsVehicleEngineRunning(veh)
                                TriggerServerEvent('fuelmanager:toggleEngine', VehToNet(veh))
                            else
                                TriggerEvent('ox_lib:notify', {title = 'Fahrzeug', description = 'Du hast keinen gültigen Fahrzeugschlüssel!', type = 'error'})
                            end
                        end, vehicle_id)
                    end, plate)
                end
            end
        else
            Wait(500)
        end
    end
end)

-- Motorstatus vom Server setzen
RegisterNetEvent('fuelmanager:setEngine', function(netId, state)
    local veh = NetToVeh(netId)
    if veh and veh ~= 0 then
        if state then
            -- Debug: Start-Sequenz beginnt
            print('[DEBUG] Starte Motor-Sequenz')
            
            -- Nur Fahrzeug fahrbar machen, ohne zu reparieren
            SetVehicleUndriveable(veh, false)
            ModifyVehicleTopSpeed(veh, 1.0)
            
            -- Debug: Status vor Start
            print('[DEBUG] Motor Status vor Start:', GetIsVehicleEngineRunning(veh))
            
            -- Motor direkt starten
            shouldEngineRun = true
            SetVehicleEngineOn(veh, true, true, false)
            
            -- Kurz warten und Status prüfen
            Wait(50)
            print('[DEBUG] Motor Status nach initialem Start:', GetIsVehicleEngineRunning(veh))
            
            -- Wenn der Motor nicht läuft, forcieren
            if not GetIsVehicleEngineRunning(veh) then
                print('[DEBUG] Forciere Motorstart')
                -- Verschiedene Natives probieren
                SetVehicleJetEngineOn(veh, true)
                SetVehicleHandbrake(veh, false)
                SetVehicleEngineOn(veh, true, false, false)
                Wait(50)
                
                -- Nochmal Status prüfen
                if GetIsVehicleEngineRunning(veh) then
                    print('[DEBUG] Motor läuft nach Forcierung!')
                else
                    print('[DEBUG] Motor konnte nicht gestartet werden')
                    shouldEngineRun = false
                    TriggerEvent('ox_lib:notify', {
                        title = 'Fahrzeug',
                        description = 'Motor springt nicht an!',
                        type = 'error'
                    })
                end
            end
        else
            shouldEngineRun = false
            SetVehicleEngineOn(veh, false, true, false)
        end
    end
end)

-- Motor beim Einsteigen nicht automatisch starten
AddEventHandler('baseevents:enteredVehicle', function(veh, seat, displayName)
    if seat == -1 then
        -- Prüfe, ob das Fahrzeug gerade frisch ausgeparkt wurde
        if Entity(veh).state.just_unparked then
            SetVehicleEngineOn(veh, false, true, true)
            Entity(veh).state.just_unparked = false
            return
        end
        
        -- Motor initial ausschalten
        SetVehicleEngineOn(veh, false, true, true)
        shouldEngineRun = false
        
        -- Für ca. 3 Sekunden Motor immer wieder aus
        CreateThread(function()
            local start = GetGameTimer()
            while GetGameTimer() - start < 3000 do
                Wait(0)
                if GetPedInVehicleSeat(veh, -1) == PlayerPedId() then
                    if GetIsVehicleEngineRunning(veh) then
                        SetVehicleEngineOn(veh, false, true, true)
                    end
                else
                    break
                end
            end
        end)
    end
end)

-- Flag für Motorschaden durch falsches Tanken
local brokenEngines = {}

-- NUI-Callback für Tankstellen-UI
RegisterNUICallback('fuelmanager_submit', function(data, cb)
    SetNuiFocus(false, false)
    if data and data.fuelType and data.liters and data.paymethod then
        local ped = PlayerPedId()
        local veh, dist = GetClosestVehicleToPlayer(4.0)
        if veh and dist < 4.0 then
            local vehFuelType = GetFuelType(veh)
            -- Explosionschance prüfen, wenn Motor läuft (immer aktiv)
            if GetIsVehicleEngineRunning(veh) and math.random() < (Config.ExplodeChanceEngineOn or 0) then
                AddExplosion(GetEntityCoords(veh), 2, 10.0, true, false, 1.0)
                SendNUIMessage({action = 'close'})
                SetNuiFocus(false, false)
                return
            end
            -- Kraftstofftyp-Logik
            local isWrongFuel = false
            if vehFuelType == "elektro" then
                isWrongFuel = data.fuelType ~= "elektro"
            elseif vehFuelType == "diesel" then
                isWrongFuel = data.fuelType ~= "diesel"
            elseif vehFuelType == "benzin" then
                isWrongFuel = data.fuelType ~= "benzin"
            end
            if isWrongFuel then
                SetVehicleEngineOn(veh, false, true, true)
                SetVehicleEngineHealth(veh, 100.0)
                brokenEngines[VehToNet(veh)] = true
                TriggerEvent('chat:addMessage', {args = {'^1FEHLER', 'Falscher Kraftstoff getankt! Dein Motor ist beschädigt.'}})
                print(('Falsche Betankung: Plate=%s, Used=%s, Soll=%s'):format(GetVehicleNumberPlateText(veh), data.fuelType, vehFuelType))
                TriggerServerEvent('fuelmanager:logWrongFuel', VehToNet(veh), data.fuelType, vehFuelType)
                SendNUIMessage({action = 'close'})
                SetNuiFocus(false, false)
                return
            end
            -- Normales Tanken (nur bei ausgeschaltetem Motor oder Elektro)
            if GetIsVehicleEngineRunning(veh) and vehFuelType ~= "elektro" then
                ox_lib:notify({title = 'Tankstelle', description = 'Motor muss aus sein!', type = 'error'})
                SendNUIMessage({action = 'close'})
                SetNuiFocus(false, false)
                return
            end
            local toFill = math.min(tonumber(data.liters), 100 - GetVehicleFuelLevel(veh))
            local price = 0
            if data.fuelType == "benzin" then price = Config.FuelPriceBenzin end
            if data.fuelType == "diesel" then price = Config.FuelPriceDiesel end
            if data.fuelType == "elektro" then price = Config.FuelPriceElektro end
            local totalPrice = math.floor(toFill * price)
            TriggerServerEvent('fuelmanager:tryRefuel', VehToNet(veh), toFill, totalPrice, data.paymethod)
        end
    end
    cb('ok')
end)

RegisterNUICallback('fuelmanager_cancel', function(_, cb)
    SetNuiFocus(false, false)
    cb('ok')
end)

-- Tanken an Tankstellen (nur durch Interaktion!)
CreateThread(function()
    while true do
        Wait(0)
        local atStation, pumpPos = IsAtGasStation()
        if atStation then
            local ped = PlayerPedId()
            if not IsPedInAnyVehicle(ped, false) then
                local veh, dist = GetClosestVehicleToPlayer(4.0)
                if veh and dist < 4.0 then
                    ox_lib:showTextUI('[E] Tanken öffnen', {
                        position = "right-center",
                        icon = 'gas-pump',
                        style = {
                            borderRadius = 0,
                            backgroundColor = '#141517',
                            color = 'white'
                        }
                    })
                    if IsControlJustReleased(0, 38) then -- E-Taste
                        print('[fuelmanager] E-Taste gedrückt, öffne Tankmenü!')
                        OpenFuelStationUI(veh)
                    end
                else
                    ox_lib:showTextUI('Kein Fahrzeug in der Nähe!', {
                        position = "right-center",
                        icon = 'gas-pump',
                        style = {
                            borderRadius = 0,
                            backgroundColor = '#141517',
                            color = 'white'
                        }
                    })
                end
            end
        else
            ox_lib:hideTextUI()
            Wait(500)
        end
    end
end)

-- Blockiere Motorstart bei Motorschaden durch falsches Tanken
CreateThread(function()
    while true do
        Wait(0)
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if brokenEngines[VehToNet(veh)] then
                SetVehicleEngineOn(veh, false, true, true)
            end
        else
            Wait(500)
        end
    end
end)

-- Fuel Sync & Persistenz
local lastFuelSync = 0
local lastPlate = nil

-- Server gibt Tankstand zurück
RegisterNetEvent('fuelmanager:setFuel', function(netId, fuel)
    local veh = NetToVeh(netId)
    if veh and veh ~= 0 then
        SetVehicleFuelLevel(veh, fuel)
    end
end)

-- Beim Tanken oder regelmäßig: Tankstand an Server senden
function SyncFuelToServer(veh)
    if not veh or veh == 0 then return end
    local plate = GetVehicleNumberPlateText(veh)
    local fuel = GetVehicleFuelLevel(veh)
    TriggerServerEvent('fuelmanager:setFuel', plate, fuel)
end

-- Nach jedem Tanken syncen
RegisterNetEvent('fuelmanager:refuelProgress', function(netId, liters)
    local veh = NetToVeh(netId)
    if veh and veh ~= 0 then
        local seconds = math.ceil(liters * Config.SecondsPerLiter * (GetFuelType(veh) == "elektro" and 2 or 1))
        local label = (GetFuelType(veh) == "elektro") and 'Ladevorgang...' or 'Tanken...'
        ox_lib:progressBar({
            duration = seconds * 1000,
            label = label,
            useWhileDead = false,
            canCancel = true,
            disable = {
                car = true,
                move = true,
                combat = true
            },
            anim = {
                dict = 'timetable@gardener@filling_can',
                clip = 'gar_ig_5_filling_can'
            }
        })
        SetVehicleFuelLevel(veh, GetVehicleFuelLevel(veh) + liters)
        SyncFuelToServer(veh)
        local notifyLabel = (GetFuelType(veh) == "elektro") and 'Geladen' or 'Getankt'
        local fuelType = GetFuelType(veh)
        local price = 0
        if fuelType == "benzin" then price = Config.FuelPriceBenzin end
        if fuelType == "diesel" then price = Config.FuelPriceDiesel end
        if fuelType == "elektro" then price = Config.FuelPriceElektro end
        ox_lib:notify({
            title = 'Tankstelle',
            description = notifyLabel..': '..liters..'L für $'..(math.floor(liters * price)),
            type = 'success'
        })
    end
end)

-- Regelmäßiges Sync beim Fahren
CreateThread(function()
    while true do
        Wait(10000) -- alle 10 Sekunden
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) == ped and GetIsVehicleEngineRunning(veh) then
                SyncFuelToServer(veh)
            end
        end
    end
end)

-- Hilfsfunktion: 3D Text
function DrawText3D(x, y, z, text)
    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 215)
    SetTextEntry("STRING")
    SetTextCentre(true)
    AddTextComponentString(text)
    SetDrawOrigin(x, y, z, 0)
    DrawText(0.0, 0.0)
    ClearDrawOrigin()
end

-- Blips für Tankstellen
local function CreateGasStationBlips()
    for _,v in pairs(Config.GasStations) do
        local blip = AddBlipForCoord(v.x, v.y, v.z)
        SetBlipSprite(blip, 361)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, 0.7)
        SetBlipAsShortRange(blip, true)
        
        -- Set different colors for state and private stations
        if v.is_private then
            SetBlipColour(blip, 5) -- Yellow for private stations
            BeginTextCommandSetBlipName("STRING")
            AddTextComponentString("Private Tankstelle")
        else
            SetBlipColour(blip, 2) -- Green for state stations
            BeginTextCommandSetBlipName("STRING")
            AddTextComponentString("Tankstelle")
        end
        EndTextCommandSetBlipName(blip)
        
        -- Debug output
        print(('Blip erstellt für Tankstelle: %s (Privat: %s)'):format(v.name, v.is_private))
    end
end

-- Create blips when player loads
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    CreateGasStationBlips()
end)

-- Also create blips on resource start
CreateThread(function()
    Wait(1000) -- Warte kurz, bis die Karte geladen ist
    CreateGasStationBlips()
end)

-- Motor-Start durch Gasgeben dauerhaft verhindern
CreateThread(function()
    local lastAttempt = 0
    while true do
        Wait(0)
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) == ped then
                if not GetIsVehicleEngineRunning(veh) then
                    -- Alle Gas/Motor bezogenen Kontrollen blockieren
                    DisableControlAction(0, 71, true)   -- W
                    DisableControlAction(0, 77, true)   -- -
                    DisableControlAction(0, 87, true)   -- R
                    DisableControlAction(0, 132, true)  -- K
                    DisableControlAction(0, 127, true)  -- NUMPAD 8
                    DisableControlAction(0, 129, true)  -- NUMPAD 9
                    
                    -- Verhindern dass das Spiel den Motor startet
                    if not IsControlEnabled(0, 71) then
                        SetVehicleEngineOn(veh, false, true, true)
                        SetVehicleJetEngineOn(veh, false)
                    end
                    
                    -- Wenn der Spieler versucht Gas zu geben
                    if IsControlPressed(0, 71) then
                        local currentTime = GetGameTimer()
                        if currentTime - lastAttempt > 2000 then  -- 2 Sekunden Cooldown
                            lastAttempt = currentTime
                            TriggerEvent('ox_lib:notify', {
                                title = 'Fahrzeug',
                                description = 'Motor ist aus!',
                                type = 'error'
                            })
                        end
                    end
                end
            end
        else
            Wait(500)
        end
    end
end)

-- Motorstatus regelmäßig an den Server melden
CreateThread(function()
    while true do
        Wait(200)
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) == ped then
                local running = GetIsVehicleEngineRunning(veh)
                TriggerServerEvent('fuelmanager:engineStatusSync', VehToNet(veh), running)
            end
        end
    end
end)

RegisterNetEvent('fuelmanager:forceStall', function(netId)
    local veh = NetToVeh(netId)
    if veh and veh ~= 0 then
        SetVehicleEngineOn(veh, false, true, true)
    end
end)

-- Gibt den Kraftstofftyp für ein Fahrzeug zurück
function GetFuelType(vehicle)
    local model = GetEntityModel(vehicle)
    local name = string.lower(GetDisplayNameFromVehicleModel(model))
    return Config.FuelTypes[name] or Config.FuelTypes["default"]
end

-- Fuel Consumption System
CreateThread(function()
    while true do
        Wait(1000) -- alle 1 Sekunde prüfen
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) == ped and GetIsVehicleEngineRunning(veh) then
                local speed = GetEntitySpeed(veh) * 3.6 -- km/h
                local fuel = GetVehicleFuelLevel(veh)
                local fuelType = GetFuelType(veh)
                -- Basisverbrauch pro Sekunde
                local base = 0.05
                if fuelType == "diesel" then base = 0.04 end
                if fuelType == "elektro" then base = 0.02 end
                -- Verbrauch steigt mit Geschwindigkeit
                local consumption = base + (speed / 2000)
                -- Ziehe Verbrauch ab
                local newFuel = math.max(0, fuel - consumption)
                SetVehicleFuelLevel(veh, newFuel)
            end
        else
            Wait(1500)
        end
    end
end)

-- Get fuel price from server
RegisterNetEvent('fuelmanager:setFuelPrice', function(price)
    if currentStation then
        currentStation.price = price
    end
end)

-- Buy station command
RegisterCommand('buystation', function(source, args)
    if not args[1] then
        TriggerEvent('ox_lib:notify', {type = 'error', description = 'Bitte gib den Namen der Tankstelle an!'})
        return
    end
    
    local stationName = table.concat(args, " ")
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    
    -- Debug output
    print('Suche nach Tankstelle:', stationName)
    print('Aktuelle Position:', pos)
    
    for _, station in pairs(stationInfo) do
        local stationPos = vector3(station.x, station.y, station.z)
        local distance = #(pos - stationPos)
        print(('Prüfe Tankstelle: %s (Entfernung: %s)'):format(station.name, distance))
        
        if distance < Config.PumpDistance then
            if station.name:lower() == stationName:lower() then
                if station.is_private and not station.owner_citizenid then
                    TriggerServerEvent('fuelmanager:buyStation', station.id)
                else
                    if not station.is_private then
                        TriggerEvent('ox_lib:notify', {type = 'error', description = 'Diese Tankstelle kann nicht gekauft werden!'})
                    else
                        TriggerEvent('ox_lib:notify', {type = 'error', description = 'Diese Tankstelle gehört bereits jemandem!'})
                    end
                end
                return
            end
        end
    end
    TriggerEvent('ox_lib:notify', {type = 'error', description = 'Keine Tankstelle mit diesem Namen gefunden!'})
end, false)

-- Beim Resource-Start: NUI-Focus und Preis-Modal schließen
CreateThread(function()
    Wait(500)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closePriceModal' })
end)

-- Update prices command (öffnet eigenes NUI nur für private Tankstellen)
RegisterCommand('setprices', function()
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local Player = QBCore.Functions.GetPlayerData()
    for _, station in pairs(stationInfo) do
        if #(vector3(station.x, station.y, station.z) - pos) < Config.PumpDistance then
            if station.is_private and station.owner_citizenid == Player.citizenid then
                SetNuiFocus(true, true)
                SendNUIMessage({
                    action = 'openPriceModal',
                    priceBenzin = station.price_benzin or Config.FuelPriceBenzin,
                    priceDiesel = station.price_diesel or Config.FuelPriceDiesel,
                    priceElektro = station.price_elektro or Config.FuelPriceElektro
                })
                currentStation = station
                return
            else
                TriggerEvent('ox_lib:notify', {type = 'error', description = 'Du kannst nur private Tankstellen, die dir gehören, bearbeiten!'})
                return
            end
        end
    end
    TriggerEvent('ox_lib:notify', {type = 'error', description = 'Du bist nicht in der Nähe deiner privaten Tankstelle!'})
end, false)

-- NUI Callback für Preis-Submit
RegisterNUICallback('setprices_submit', function(data, cb)
    SetNuiFocus(false, false)
    SendNUIMessage({action = 'closePriceModal'})
    if currentStation and data and data.benzin and data.diesel and data.elektro then
        -- Preise im Server setzen
        TriggerServerEvent('fuelmanager:updatePrices', currentStation.id, {
            benzin = tonumber(data.benzin),
            diesel = tonumber(data.diesel),
            elektro = tonumber(data.elektro)
        })
        -- Preise lokal sofort aktualisieren
        currentStation.price_benzin = tonumber(data.benzin)
        currentStation.price_diesel = tonumber(data.diesel)
        currentStation.price_elektro = tonumber(data.elektro)
    end
    cb('ok')
end)

-- NUI Callback für Preis-Abbruch
RegisterNUICallback('setprices_cancel', function(_, cb)
    SetNuiFocus(false, false)
    SendNUIMessage({action = 'closePriceModal'})
    cb('ok')
end)

function OpenFuelStationUI(veh)
    if not veh or veh == 0 then return end
    -- Spieler muss außerhalb des Fahrzeugs sein
    if IsPedInAnyVehicle(PlayerPedId(), false) then return end
    print('[fuelmanager] OpenFuelStationUI aufgerufen!')
    local vehFuelType = GetFuelType(veh)
    local fuel = GetVehicleFuelLevel(veh)
    local maxFuel = 100.0
    local missing = maxFuel - fuel
    -- Get current station prices
    local priceBenzin = currentStation and currentStation.price_benzin or Config.FuelPriceBenzin
    local priceDiesel = currentStation and currentStation.price_diesel or Config.FuelPriceDiesel
    local priceElektro = currentStation and currentStation.price_elektro or Config.FuelPriceElektro
    SendNUIMessage({
        action = 'open',
        fuelType = vehFuelType,
        fuel = fuel,
        maxFuel = maxFuel,
        priceBenzin = priceBenzin,
        priceDiesel = priceDiesel,
        priceElektro = priceElektro,
        missing = missing,
        stationName = currentStation and currentStation.name or "Staatliche Tankstelle",
        isPrivate = currentStation and currentStation.is_private or false,
        isOwner = currentStation and currentStation.owner_citizenid == QBCore.Functions.GetPlayerData().citizenid or false
    })
    SetNuiFocus(true, true)
end

-- Beispiel für Motorstart-Check
function TryStartEngine(veh)
    local plate = GetVehicleNumberPlateText(veh)
    QBCore.Functions.TriggerCallback('vehiclemanager:getVehicleIdByPlate', function(vehicle_id)
        if not vehicle_id then
            -- Kein Schlüssel, Motor bleibt aus
            SetVehicleEngineOn(veh, false, true, true)
            return
        end
        QBCore.Functions.TriggerCallback('vehiclemanager:hasKey', function(hasKey)
            if hasKey then
                SetVehicleEngineOn(veh, true, false, false)
            else
                SetVehicleEngineOn(veh, false, true, true)
            end
        end, vehicle_id)
    end, plate)
end

-- Neuer Thread für Motorstatus-Überwachung
CreateThread(function()
    while true do
        Wait(100)
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if veh and veh ~= 0 then
                -- Wenn Motor aus sein soll, aus halten
                if not shouldEngineRun then
                    SetVehicleEngineOn(veh, false, false, false)
                end
            end
        end
    end
end) 