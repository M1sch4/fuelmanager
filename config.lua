Config = {}

-- Default fuel prices (for state-owned stations)
Config.FuelPriceBenzin = 1.5
Config.FuelPriceDiesel = 1.3
Config.FuelPriceElektro = 0.8

-- Gas Stations Configuration
Config.GasStations = {
    -- State-owned stations
    {x = 49.4187, y = 2778.793, z = 58.043, name = "Sandy Shores", is_private = false},
    {x = 264.048, y = 2606.463, z = 44.983, name = "Grapeseed", is_private = false},
    {x = 1039.958, y = 2671.134, z = 39.550, name = "Route 68", is_private = false},
    {x = 1207.260, y = 2660.175, z = 37.899, name = "Senora Freeway", is_private = false},
    {x = 2539.685, y = 2594.192, z = 37.944, name = "Paleto Bay", is_private = false},
    
    -- Private stations (available for purchase)
    {x = 2581.321, y = 362.039, z = 108.468, name = "Paleto", is_private = true},
    {x = 1785.363, y = 3330.372, z = 41.253, name = "Sandy", is_private = true},
    {x = -2554.996, y = 2334.40, z = 33.078, name = "Chiliad", is_private = true},
    {x = -1800.375, y = 803.661, z = 138.651, name = "Vinewood", is_private = true},
    {x = -1437.622, y = -276.747, z = 46.207, name = "Del Perro", is_private = true}
}

-- Other configurations
Config.PumpDistance = 5.0
Config.SecondsPerLiter = 0.5
Config.ExplodeChanceEngineOn = 0.1

-- Vehicle fuel types mapping
Config.FuelTypes = {
    ["default"] = "benzin",
    ["adder"] = "benzin",
    ["zentorno"] = "benzin",
    ["t20"] = "benzin",
    ["dilettante"] = "elektro",
    ["voltic"] = "elektro",
    ["surge"] = "elektro",
    ["guardian"] = "diesel",
    ["sandking"] = "diesel",
    ["dubsta"] = "diesel"
} 