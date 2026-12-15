---------- Canal del dron (afinidad de ruta) ----------
-- Cada dron puede tener un canal señal + valor, igual que las amarras (p. ej. [virtual-signal=signal-A] 3).
-- Un dron con canal sólo atiende pedidos cuyo proveedor y solicitante están en ese mismo canal.
-- Un dron sin canal atiende cualquier pedido, como siempre, así que las partidas existentes no cambian
-- y no hace falta migración. El canal vive en las propiedades del dron (entity_property).

local ep = require("entity_property")
local mh = require("mooring_helper")

local property_signal = "channel_signal"
local property_value  = "channel_value"

local drone_channel = {}

local function is_managed(drone)
    return drone and drone.valid and drone.unit_number ~= nil and ep.is_managed(drone.unit_number)
end

function drone_channel.get_signal_id(drone)
    if not is_managed(drone) then
        return nil
    end

    return ep.get_entity_property(drone, property_signal)
end
function drone_channel.get_value(drone)
    if not is_managed(drone) then
        return 0
    end

    return ep.get_entity_property(drone, property_value) or 0
end
-- signal_id nil = quitar el canal
function drone_channel.set(drone, signal_id, value)
    if not is_managed(drone) then
        return false
    end

    if signal_id and signal_id.name then
        ep.set_entity_property(drone, property_signal, {
            type = signal_id.type or "item",
            name = signal_id.name,
            quality = signal_id.quality or "normal",
        })
        ep.set_entity_property(drone, property_value, math.floor(tonumber(value) or 0))
    else
        ep.set_entity_property(drone, property_signal, nil)
        ep.set_entity_property(drone, property_value, nil)
    end

    return true
end
-- Ruta de sprite de la señal del canal, para el botón compacto de la ventana; nil = sin canal
local sprite_prefix = {
    ["item"] = "item",
    ["fluid"] = "fluid",
    ["virtual"] = "virtual-signal",
    ["entity"] = "entity",
    ["recipe"] = "recipe",
    ["space-location"] = "space-location",
    ["asteroid-chunk"] = "asteroid-chunk",
    ["quality"] = "quality",
}
function drone_channel.sprite_path(signal_id)
    if not signal_id or not signal_id.name then
        return nil
    end

    local prefix = sprite_prefix[signal_id.type or "item"]

    if not prefix then
        return nil
    end

    return prefix .. "/" .. signal_id.name
end
-- Llave comparable, la misma que la de las amarras; "" = sin canal
function drone_channel.get_key(drone)
    return mh.make_channel_key(drone_channel.get_signal_id(drone), drone_channel.get_value(drone))
end
-- ¿Puede un dron con esta llave atender un pedido en request_key?
function drone_channel.serves_key(drone_key, request_key)
    if drone_key == nil or drone_key == "" then
        return true
    end

    return mh.channels_match(drone_key, request_key)
end
function drone_channel.serves(drone, request_key)
    return drone_channel.serves_key(drone_channel.get_key(drone), request_key)
end
-- ¿Hay en la lista algún dron válido que pueda atender el canal?
function drone_channel.any_serves(drones, request_key)
    if not drones then
        return true
    end

    for _, drone in pairs(drones) do
        if drone.valid and drone_channel.serves(drone, request_key) then
            return true
        end
    end

    return false
end
function drone_channel.describe(drone)
    return mh.describe_channel(drone_channel.get_signal_id(drone), drone_channel.get_value(drone))
end

return drone_channel
