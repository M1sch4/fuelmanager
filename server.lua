local QBCore = exports['qb-core']:GetCoreObject()
local engineStates = {}
local shouldEngineRun = false
local allowEngineStart = {} -- [src][netId] = true/false

-- Initialize gas stations in database
CreateThread(function()
    exports.oxmysql:execute('SELECT * FROM gas_stations', {}, function(result)
        if not result or #result == 0 then
            for _, station in pairs(Config.GasStations) do
                exports.oxmysql:execute('INSERT INTO gas_stations (name, x, y, z, is_private) VALUES (?, ?, ?, ?, ?)', {
                    station.name, station.x, station.y, station.z, station.is_private
                })
            end
        end
    end)
end)

-- Get station info
RegisterNetEvent('fuelmanager:getStationInfo', function()
    local src = source
    exports.oxmysql:execute('SELECT * FROM gas_stations', {}, function(result)
        TriggerClientEvent('fuelmanager:setStationInfo', src, result)
    end)
end)

-- Buy station
RegisterNetEvent('fuelmanager:buyStation', function(stationId)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    exports.oxmysql:execute('SELECT * FROM gas_stations WHERE id = ?', {stationId}, function(result)
        if result and result[1] then
            local station = result[1]
            if station.owner_citizenid then
                TriggerClientEvent('ox_lib:notify', src, {type = 'error', description = 'Diese Tankstelle gehört bereits jemandem!'})
                return
            end
            if not station.is_private then
                TriggerClientEvent('ox_lib:notify', src, {type = 'error', description = 'Diese Tankstelle kann nicht gekauft werden!'})
                return
            end
            -- Set owner
            exports.oxmysql:execute('UPDATE gas_stations SET owner_citizenid = ? WHERE id = ?', {
                Player.PlayerData.citizenid, stationId
            })
            TriggerClientEvent('ox_lib:notify', src, {type = 'success', description = 'Du hast die Tankstelle gekauft!'})
            -- Refresh station info for all players
            TriggerClientEvent('fuelmanager:getStationInfo', -1)
        end
    end)
end)

-- Update station prices
RegisterNetEvent('fuelmanager:updatePrices', function(stationId, prices)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    exports.oxmysql:execute('SELECT * FROM gas_stations WHERE id = ?', {stationId}, function(result)
        if result and result[1] then
            local station = result[1]
            if station.owner_citizenid ~= Player.PlayerData.citizenid then
                TriggerClientEvent('ox_lib:notify', src, {type = 'error', description = 'Diese Tankstelle gehört dir nicht!'})
                return
            end
            -- Update prices
            exports.oxmysql:execute('UPDATE gas_stations SET price_benzin = ?, price_diesel = ?, price_elektro = ? WHERE id = ?', {
                prices.benzin, prices.diesel, prices.elektro, stationId
            })
            TriggerClientEvent('ox_lib:notify', src, {type = 'success', description = 'Preise aktualisiert!'})
            -- Refresh station info for all players
            TriggerClientEvent('fuelmanager:getStationInfo', -1)
        end
    end)
end)

-- Get fuel price for a station
RegisterNetEvent('fuelmanager:getFuelPrice', function(stationId, fuelType)
    local src = source
    exports.oxmysql:execute('SELECT * FROM gas_stations WHERE id = ?', {stationId}, function(result)
        if result and result[1] then
            local station = result[1]
            local price = Config['FuelPrice'..fuelType:gsub("^%l", string.upper)]
            if station.owner_citizenid and station['price_'..fuelType] then
                price = station['price_'..fuelType]
            end
            TriggerClientEvent('fuelmanager:setFuelPrice', src, price)
        end
    end)
end)

-- Motorstatus toggeln
RegisterNetEvent('fuelmanager:toggleEngine', function(netId)
    local src = source
    local veh = NetworkGetEntityFromNetworkId(netId)
    if veh and veh ~= 0 then
        engineStates[netId] = not engineStates[netId]
        -- Erlaube Motorstart für diesen Spieler und dieses Fahrzeug
        allowEngineStart[src] = allowEngineStart[src] or {}
        allowEngineStart[src][netId] = engineStates[netId]
        TriggerClientEvent('fuelmanager:setEngine', -1, netId, engineStates[netId])
    end
end)

-- Tanken: Zahlungsabwicklung und Fortschritt
RegisterNetEvent('fuelmanager:tryRefuel', function(netId, liters, price, paymethod)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    paymethod = paymethod or 'bank'
    if paymethod == 'cash' then
        if Player.PlayerData.money.cash < price then
            TriggerClientEvent('ox_lib:notify', src, {type = 'error', description = 'Nicht genug Bargeld!'})
            return
        end
        Player.Functions.RemoveMoney('cash', price)
    else
        if Player.PlayerData.money.bank < price then
            TriggerClientEvent('ox_lib:notify', src, {type = 'error', description = 'Nicht genug Geld auf der Bank!'})
            return
        end
        Player.Functions.RemoveMoney('bank', price)
    end
    -- Optional: Tankbeleg
    -- exports["tgiann-inventory"].AddItem(src, "receipt_fuel", 1)
    -- Fortschritt anzeigen
    TriggerClientEvent('fuelmanager:refuelProgress', src, netId, liters)
    -- Optional: SQL Logging
    local plate = GetVehicleNumberPlateText(NetworkGetEntityFromNetworkId(netId))
    local citizenid = Player.PlayerData.citizenid
    local timestamp = os.time()
    exports.oxmysql:execute('INSERT INTO fuel_history (citizenid, plate, liters, price, timestamp) VALUES (?, ?, ?, ?, ?)', {
        citizenid, plate, liters, price, timestamp
    })
end)

RegisterNetEvent('fuelmanager:engineStatusSync', function(netId, running)
    local src = source
    if not running then
        if not (allowEngineStart[src] and allowEngineStart[src][netId]) then
            TriggerClientEvent('fuelmanager:forceStall', src, netId)
        end
    end
end)

RegisterNetEvent('fuelmanager:setEngine', function(netId, state)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if veh and veh ~= 0 then
        -- Motorstatus setzen (optional, falls du serverseitig Motorstatus tracken willst)
        if state == true then
            -- Erlaubnis zurücksetzen
            if allowEngineStart[source] then
                allowEngineStart[source][netId] = nil
            end
        end
    end
end)

-- Fuel Sync & Persistenz
RegisterNetEvent('fuelmanager:getFuel', function(plate, netId)
    local src = source
    exports.oxmysql:execute('SELECT fuel FROM vehicle_fuel WHERE plate = ?', {plate}, function(result)
        local fuel = 100.0
        if result and result[1] then fuel = result[1].fuel end
        TriggerClientEvent('fuelmanager:setFuel', src, netId, fuel)
    end)
end)

RegisterNetEvent('fuelmanager:setFuel', function(plate, fuel)
    exports.oxmysql:execute('INSERT INTO vehicle_fuel (plate, fuel) VALUES (?, ?) ON DUPLICATE KEY UPDATE fuel = ?', {plate, fuel, fuel})
end) 